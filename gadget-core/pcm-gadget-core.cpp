// SPDX-License-Identifier: BSD-3-Clause
// PCM Power Gadget - macOS Telemetry Core Engine
// Uses latest Intel PCM APIs over PcmMsrDriver.kext

#include "cpucounters.h"
#include "msr.h"
#include "MacMSRDriver/MSRAccessor.h"

#include <algorithm>
#include <arpa/inet.h>
#include <chrono>
#include <cmath>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <errno.h>
#include <fcntl.h>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <memory>
#include <netinet/in.h>
#include <poll.h>
#include <sstream>
#include <string>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/un.h>
#include <thread>
#include <unistd.h>
#include <vector>

using namespace pcm;

namespace {

volatile sig_atomic_t g_running = 1;

void signalHandler(int)
{
    g_running = 0;
}

double sanitizeDouble(double v, double fallback = 0.0)
{
    if (!std::isfinite(v)) return fallback;
    return v;
}

double clampDouble(double v, double lo, double hi)
{
    if (!std::isfinite(v)) return lo;
    return std::max(lo, std::min(hi, v));
}

std::string trimTrailingNewlines(std::string s)
{
    while (!s.empty() && (s.back() == '\n' || s.back() == '\r')) {
        s.pop_back();
    }
    return s;
}

std::string jsonEscape(const std::string& s)
{
    std::string out;
    out.reserve(s.size() + 8);
    for (unsigned char c : s) {
        switch (c) {
            case '"':  out += "\\\""; break;
            case '\\': out += "\\\\"; break;
            case '\b': out += "\\b"; break;
            case '\f': out += "\\f"; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[8];
                    snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out += static_cast<char>(c);
                }
        }
    }
    return out;
}

std::string trimString(std::string s)
{
    while (!s.empty() && (s.back() == ' ' || s.back() == '\0' || s.back() == '\n' || s.back() == '\r')) {
        s.pop_back();
    }
    size_t start = 0;
    while (start < s.size() && s[start] == ' ') ++start;
    return s.substr(start);
}

std::string formatHex32(uint64_t val)
{
    char buf[24];
    snprintf(buf, sizeof(buf), "0x%08llX", static_cast<unsigned long long>(val & 0xFFFFFFFFULL));
    return std::string(buf);
}

std::string formatHex64(uint64_t val)
{
    char buf[24];
    snprintf(buf, sizeof(buf), "0x%016llX", static_cast<unsigned long long>(val));
    return std::string(buf);
}

std::string formatHexAddr(uint64_t val)
{
    char buf[24];
    snprintf(buf, sizeof(buf), "0x%llX", static_cast<unsigned long long>(val));
    return std::string(buf);
}

double parseRaplTauSeconds(uint64_t bits, double time_unit)
{
    // Intel SDM: Time window = (1 + Z/4) * 2^Y * Time_Unit; bits [4:0] = Y, [6:5] = Z
    uint64_t y = bits & 0x1FULL;
    uint64_t z = (bits >> 5) & 0x3ULL;
    if (y > 24 || time_unit <= 0.0) return -1.0;
    double tau = (1.0 + static_cast<double>(z) * 0.25) * static_cast<double>(1ULL << y) * time_unit;
    return std::isfinite(tau) ? tau : -1.0;
}

std::string getCPUBrandFromCPUID()
{
    PCM_CPUID_INFO info{};
    pcm_cpuid(0x80000000U, info);
    if (static_cast<uint32>(info.array[0]) >= 0x80000004U) {
        char brand[49]{};
        for (unsigned i = 0; i < 3; ++i) {
            pcm_cpuid(0x80000002U + i, info);
            std::memcpy(brand + i * 16, info.array, 16);
        }
        brand[48] = '\0';
        std::string b = trimString(brand);
        if (!b.empty()) return b;
    }

    char sysBrand[256]{};
    size_t len = sizeof(sysBrand);
    if (sysctlbyname("machdep.cpu.brand_string", sysBrand, &len, nullptr, 0) == 0) {
        return trimString(sysBrand);
    }
    return "Intel Processor";
}

bool isValidPmuPreset(const std::string& p)
{
    return p == "default" || p == "branch" || p == "cache_tlb" || p == "memory_retired";
}

std::vector<std::string> getPresetEventNames(const std::string& preset)
{
    if (preset == "branch") {
        return {
            "BR_INST_RETIRED.ALL_BRANCHES",
            "BR_MISP_RETIRED.ALL_BRANCHES",
            "BR_INST_RETIRED.COND",
            "BR_MISP_RETIRED.COND"
        };
    }
    if (preset == "cache_tlb") {
        return {
            "MEM_LOAD_RETIRED.L1_HIT",
            "MEM_LOAD_RETIRED.L1_MISS",
            "DTLB_LOAD_MISSES.WALK",
            "ITLB_MISSES.WALK"
        };
    }
    if (preset == "memory_retired") {
        return {
            "MEM_LOAD_RETIRED.L1_HIT",
            "MEM_LOAD_RETIRED.L2_HIT",
            "MEM_LOAD_RETIRED.L3_HIT",
            "MEM_LOAD_RETIRED.L3_MISS"
        };
    }
    return {};
}

struct HardwareInfo {
    std::string cpu_brand;
    int cpu_family = 6;
    int cpu_model = 0;
    bool is_hybrid = false;
    int num_logical_cores = 0;
    int num_p_cores = 0;
    int num_e_cores = 0;
    double nominal_ghz = 0.0;
    int tj_max_c = 100;
    double pl1_watts = -1.0;
    double pl2_watts = -1.0;
    double pl1_tau_s = -1.0;
    double pl2_tau_s = -1.0;
    bool pl_locked = false;
    double tdp_watts = -1.0;
    double min_power_watts = -1.0;
    double max_power_watts = -1.0;
    bool has_pkg_power = false;
    bool has_pp0_power = false;
    bool has_pp1_power = false;
    bool has_dram_power = false;
    bool has_psys = false;
    bool has_mem_bw = false;
    bool has_tma_l1 = false;
    bool has_tma_l2 = false;
    bool has_voltage = false;
    bool hwp_enabled = false;
    int hwp_highest = -1;
    int hwp_guaranteed = -1;
    int hwp_efficient = -1;
    int hwp_lowest = -1;
    std::vector<int> turbo_ratios;
    std::string pmu_preset = "default";
    std::vector<std::string> custom_event_names;
    int interval_ms = 1000;
    int http_port = 0;
};

struct SocketSnap {
    int id = 0;
    double pkg_w = -1.0;
    double pkg_temp_c = -1.0;
    double freq_ghz = -1.0;
    double mem_read_gbs = -1.0;
    double mem_write_gbs = -1.0;
};

struct CoreSample {
    int id = 0;
    int core_id = 0;
    int socket = 0;
    std::string type = "C";
    double freq_ghz = 0.0;
    double util_pct = 0.0;
    double temp_c = 0.0;
    double ipc = 0.0;
    double gips = 0.0;
    double vcore_v = -1.0;
    double l2_hit_pct = -1.0;
    double l3_hit_pct = -1.0;
    double cc1_pct = -1.0;
    double cc3_pct = -1.0;
    double cc6_pct = -1.0;
    double cc7_pct = -1.0;
    double tma_retiring_pct = -1.0;
    double tma_frontend_pct = -1.0;
    double tma_backend_pct = -1.0;
    double tma_bad_spec_pct = -1.0;
};

struct TelemetrySample {
    int64_t ts_ms = 0;
    double elapsed_s = 0.0;
    double dt_s = 0.0;

    double pkg_w = -1.0;
    double ia_w = -1.0;
    double gt_w = -1.0;
    double dram_w = -1.0;
    double psys_w = -1.0;
    double cum_pkg_j = 0.0;

    double freq_all_ghz = 0.0;
    double freq_eff_ghz = 0.0;
    double freq_p_avg_ghz = -1.0;
    double freq_p_max_ghz = -1.0;
    double freq_e_avg_ghz = -1.0;
    double freq_e_max_ghz = -1.0;
    double freq_max_ghz = 0.0;
    double uncore_ghz = -1.0;
    double uncore_v = -1.0;
    double uncore_throttle_ms = -1.0;

    double vcore_v = -1.0;
    double perf_ratio = -1.0;

    int hwp_req_min = -1;
    int hwp_req_max = -1;
    int hwp_req_desired = -1;
    int hwp_epp = -1;

    double pkg_temp_c = 0.0;
    double max_core_temp_c = 0.0;
    int pkg_thermal_headroom_c = 0;

    double util_pct = 0.0;
    double ipc = 0.0;
    double core_ipc = -1.0;
    double gips = 0.0;
    double c0_res_pct = 0.0;
    double cc1_pct = -1.0;
    double cc3_pct = -1.0;
    double cc6_pct = -1.0;
    double cc7_pct = -1.0;
    double pc2_pct = -1.0;
    double pc3_pct = -1.0;
    double pc6_pct = -1.0;
    double pc7_pct = -1.0;
    double pc8_pct = -1.0;
    double pc10_pct = -1.0;

    double l2_hit_pct = -1.0;
    double l3_hit_pct = -1.0;
    double l2_misses_k = -1.0;
    double l3_misses_k = -1.0;

    double tma_retiring_pct = -1.0;
    double tma_frontend_pct = -1.0;
    double tma_backend_pct = -1.0;
    double tma_bad_spec_pct = -1.0;
    double tma_mem_bound_pct = -1.0;
    double tma_core_bound_pct = -1.0;
    double tma_fetch_lat_pct = -1.0;
    double tma_fetch_bw_pct = -1.0;
    double tma_branch_misp_pct = -1.0;
    double tma_mach_clears_pct = -1.0;
    double tma_heavy_ops_pct = -1.0;
    double tma_light_ops_pct = -1.0;

    std::vector<double> custom_events_k;

    uint64_t smi_count = 0;
    uint64_t cum_smi_count = 0;

    double mem_read_gbs = -1.0;
    double mem_write_gbs = -1.0;
    double mem_ia_gbs = -1.0;
    double mem_gt_gbs = -1.0;
    double mem_io_gbs = -1.0;

    bool throttle_thermal = false;
    bool throttle_prochot = false;
    bool throttle_power = false;
    bool throttle_current = false;
    bool throttle_vr_thermal = false;
    bool throttle_log_thermal = false;
    bool throttle_log_prochot = false;
    bool throttle_log_power = false;
    bool throttle_log_current = false;
    bool throttle_log_vr_thermal = false;
    std::string throttle_raw_hex = "0x00000000";

    std::vector<CoreSample> cores;
    std::vector<SocketSnap> sockets;
};

std::string serializeHello(const HardwareInfo& hw)
{
    std::ostringstream ss;
    ss << std::fixed << std::setprecision(3);
    ss << "{\"type\":\"hello\""
       << ",\"cpu_brand\":\"" << jsonEscape(hw.cpu_brand) << "\""
       << ",\"cpu_family\":" << hw.cpu_family
       << ",\"cpu_model\":" << hw.cpu_model
       << ",\"is_hybrid\":" << (hw.is_hybrid ? "true" : "false")
       << ",\"num_logical_cores\":" << hw.num_logical_cores
       << ",\"num_p_cores\":" << hw.num_p_cores
       << ",\"num_e_cores\":" << hw.num_e_cores
       << ",\"nominal_ghz\":" << sanitizeDouble(hw.nominal_ghz)
       << ",\"tj_max_c\":" << hw.tj_max_c
       << ",\"pl1_watts\":" << sanitizeDouble(hw.pl1_watts, -1.0)
       << ",\"pl2_watts\":" << sanitizeDouble(hw.pl2_watts, -1.0)
       << ",\"pl1_tau_s\":" << sanitizeDouble(hw.pl1_tau_s, -1.0)
       << ",\"pl2_tau_s\":" << sanitizeDouble(hw.pl2_tau_s, -1.0)
       << ",\"pl_locked\":" << (hw.pl_locked ? "true" : "false")
       << ",\"tdp_watts\":" << sanitizeDouble(hw.tdp_watts, -1.0)
       << ",\"min_power_watts\":" << sanitizeDouble(hw.min_power_watts, -1.0)
       << ",\"max_power_watts\":" << sanitizeDouble(hw.max_power_watts, -1.0)
       << ",\"has_pkg_power\":" << (hw.has_pkg_power ? "true" : "false")
       << ",\"has_pp0_power\":" << (hw.has_pp0_power ? "true" : "false")
       << ",\"has_pp1_power\":" << (hw.has_pp1_power ? "true" : "false")
       << ",\"has_dram_power\":" << (hw.has_dram_power ? "true" : "false")
       << ",\"has_psys\":" << (hw.has_psys ? "true" : "false")
       << ",\"has_mem_bw\":" << (hw.has_mem_bw ? "true" : "false")
       << ",\"has_tma_l1\":" << (hw.has_tma_l1 ? "true" : "false")
       << ",\"has_tma_l2\":" << (hw.has_tma_l2 ? "true" : "false")
       << ",\"has_voltage\":" << (hw.has_voltage ? "true" : "false")
       << ",\"hwp_enabled\":" << (hw.hwp_enabled ? "true" : "false")
       << ",\"hwp_highest\":" << hw.hwp_highest
       << ",\"hwp_guaranteed\":" << hw.hwp_guaranteed
       << ",\"hwp_efficient\":" << hw.hwp_efficient
       << ",\"hwp_lowest\":" << hw.hwp_lowest
       << ",\"turbo_ratios\":[";
    for (size_t i = 0; i < hw.turbo_ratios.size(); ++i) {
        if (i > 0) ss << ",";
        ss << hw.turbo_ratios[i];
    }
    ss << "]"
       << ",\"pmu_preset\":\"" << jsonEscape(hw.pmu_preset) << "\""
       << ",\"custom_event_names\":[";
    for (size_t i = 0; i < hw.custom_event_names.size(); ++i) {
        if (i > 0) ss << ",";
        ss << "\"" << jsonEscape(hw.custom_event_names[i]) << "\"";
    }
    ss << "]"
       << ",\"interval_ms\":" << hw.interval_ms
       << ",\"http_port\":" << hw.http_port
       << "}\n";
    return ss.str();
}

std::string serializeSample(const TelemetrySample& s)
{
    std::ostringstream ss;
    ss << std::fixed << std::setprecision(3);
    ss << "{\"type\":\"sample\""
       << ",\"ts_ms\":" << s.ts_ms
       << ",\"elapsed_s\":" << sanitizeDouble(s.elapsed_s)
       << ",\"dt_s\":" << sanitizeDouble(s.dt_s)
       << ",\"pkg_w\":" << sanitizeDouble(s.pkg_w, -1.0)
       << ",\"ia_w\":" << sanitizeDouble(s.ia_w, -1.0)
       << ",\"gt_w\":" << sanitizeDouble(s.gt_w, -1.0)
       << ",\"dram_w\":" << sanitizeDouble(s.dram_w, -1.0)
       << ",\"psys_w\":" << sanitizeDouble(s.psys_w, -1.0)
       << ",\"cum_pkg_j\":" << sanitizeDouble(s.cum_pkg_j)
       << ",\"freq_all_ghz\":" << sanitizeDouble(s.freq_all_ghz)
       << ",\"freq_eff_ghz\":" << sanitizeDouble(s.freq_eff_ghz)
       << ",\"freq_p_avg_ghz\":" << sanitizeDouble(s.freq_p_avg_ghz, -1.0)
       << ",\"freq_p_max_ghz\":" << sanitizeDouble(s.freq_p_max_ghz, -1.0)
       << ",\"freq_e_avg_ghz\":" << sanitizeDouble(s.freq_e_avg_ghz, -1.0)
       << ",\"freq_e_max_ghz\":" << sanitizeDouble(s.freq_e_max_ghz, -1.0)
       << ",\"freq_max_ghz\":" << sanitizeDouble(s.freq_max_ghz)
       << ",\"uncore_ghz\":" << sanitizeDouble(s.uncore_ghz, -1.0)
       << ",\"uncore_v\":" << sanitizeDouble(s.uncore_v, -1.0)
       << ",\"uncore_throttle_ms\":" << sanitizeDouble(s.uncore_throttle_ms, -1.0)
       << ",\"vcore_v\":" << sanitizeDouble(s.vcore_v, -1.0)
       << ",\"perf_ratio\":" << sanitizeDouble(s.perf_ratio, -1.0)
       << ",\"hwp_req_min\":" << s.hwp_req_min
       << ",\"hwp_req_max\":" << s.hwp_req_max
       << ",\"hwp_req_desired\":" << s.hwp_req_desired
       << ",\"hwp_epp\":" << s.hwp_epp
       << ",\"pkg_temp_c\":" << sanitizeDouble(s.pkg_temp_c)
       << ",\"max_core_temp_c\":" << sanitizeDouble(s.max_core_temp_c)
       << ",\"pkg_thermal_headroom_c\":" << s.pkg_thermal_headroom_c
       << ",\"util_pct\":" << sanitizeDouble(s.util_pct)
       << ",\"ipc\":" << sanitizeDouble(s.ipc)
       << ",\"core_ipc\":" << sanitizeDouble(s.core_ipc, -1.0)
       << ",\"gips\":" << sanitizeDouble(s.gips)
       << ",\"c0_res_pct\":" << sanitizeDouble(s.c0_res_pct)
       << ",\"cc1_pct\":" << sanitizeDouble(s.cc1_pct, -1.0)
       << ",\"cc3_pct\":" << sanitizeDouble(s.cc3_pct, -1.0)
       << ",\"cc6_pct\":" << sanitizeDouble(s.cc6_pct, -1.0)
       << ",\"cc7_pct\":" << sanitizeDouble(s.cc7_pct, -1.0)
       << ",\"pc2_pct\":" << sanitizeDouble(s.pc2_pct, -1.0)
       << ",\"pc3_pct\":" << sanitizeDouble(s.pc3_pct, -1.0)
       << ",\"pc6_pct\":" << sanitizeDouble(s.pc6_pct, -1.0)
       << ",\"pc7_pct\":" << sanitizeDouble(s.pc7_pct, -1.0)
       << ",\"pc8_pct\":" << sanitizeDouble(s.pc8_pct, -1.0)
       << ",\"pc10_pct\":" << sanitizeDouble(s.pc10_pct, -1.0)
       << ",\"l2_hit_pct\":" << sanitizeDouble(s.l2_hit_pct, -1.0)
       << ",\"l3_hit_pct\":" << sanitizeDouble(s.l3_hit_pct, -1.0)
       << ",\"l2_misses_k\":" << sanitizeDouble(s.l2_misses_k, -1.0)
       << ",\"l3_misses_k\":" << sanitizeDouble(s.l3_misses_k, -1.0)
       << ",\"tma_retiring_pct\":" << sanitizeDouble(s.tma_retiring_pct, -1.0)
       << ",\"tma_frontend_pct\":" << sanitizeDouble(s.tma_frontend_pct, -1.0)
       << ",\"tma_backend_pct\":" << sanitizeDouble(s.tma_backend_pct, -1.0)
       << ",\"tma_bad_spec_pct\":" << sanitizeDouble(s.tma_bad_spec_pct, -1.0)
       << ",\"tma_mem_bound_pct\":" << sanitizeDouble(s.tma_mem_bound_pct, -1.0)
       << ",\"tma_core_bound_pct\":" << sanitizeDouble(s.tma_core_bound_pct, -1.0)
       << ",\"tma_fetch_lat_pct\":" << sanitizeDouble(s.tma_fetch_lat_pct, -1.0)
       << ",\"tma_fetch_bw_pct\":" << sanitizeDouble(s.tma_fetch_bw_pct, -1.0)
       << ",\"tma_branch_misp_pct\":" << sanitizeDouble(s.tma_branch_misp_pct, -1.0)
       << ",\"tma_mach_clears_pct\":" << sanitizeDouble(s.tma_mach_clears_pct, -1.0)
       << ",\"tma_heavy_ops_pct\":" << sanitizeDouble(s.tma_heavy_ops_pct, -1.0)
       << ",\"tma_light_ops_pct\":" << sanitizeDouble(s.tma_light_ops_pct, -1.0)
       << ",\"custom_events_k\":[";
    for (size_t i = 0; i < s.custom_events_k.size(); ++i) {
        if (i > 0) ss << ",";
        ss << sanitizeDouble(s.custom_events_k[i], 0.0);
    }
    ss << "]"
       << ",\"smi_count\":" << s.smi_count
       << ",\"cum_smi_count\":" << s.cum_smi_count
       << ",\"mem_read_gbs\":" << sanitizeDouble(s.mem_read_gbs, -1.0)
       << ",\"mem_write_gbs\":" << sanitizeDouble(s.mem_write_gbs, -1.0)
       << ",\"mem_ia_gbs\":" << sanitizeDouble(s.mem_ia_gbs, -1.0)
       << ",\"mem_gt_gbs\":" << sanitizeDouble(s.mem_gt_gbs, -1.0)
       << ",\"mem_io_gbs\":" << sanitizeDouble(s.mem_io_gbs, -1.0)
       << ",\"throttle_thermal\":" << (s.throttle_thermal ? "true" : "false")
       << ",\"throttle_prochot\":" << (s.throttle_prochot ? "true" : "false")
       << ",\"throttle_power\":" << (s.throttle_power ? "true" : "false")
       << ",\"throttle_current\":" << (s.throttle_current ? "true" : "false")
       << ",\"throttle_vr_thermal\":" << (s.throttle_vr_thermal ? "true" : "false")
       << ",\"throttle_log_thermal\":" << (s.throttle_log_thermal ? "true" : "false")
       << ",\"throttle_log_prochot\":" << (s.throttle_log_prochot ? "true" : "false")
       << ",\"throttle_log_power\":" << (s.throttle_log_power ? "true" : "false")
       << ",\"throttle_log_current\":" << (s.throttle_log_current ? "true" : "false")
       << ",\"throttle_log_vr_thermal\":" << (s.throttle_log_vr_thermal ? "true" : "false")
       << ",\"throttle_raw_hex\":\"" << jsonEscape(s.throttle_raw_hex) << "\""
       << ",\"sockets\":[";
    for (size_t i = 0; i < s.sockets.size(); ++i) {
        const auto& sk = s.sockets[i];
        if (i > 0) ss << ",";
        ss << "{\"id\":" << sk.id
           << ",\"pkg_w\":" << sanitizeDouble(sk.pkg_w, -1.0)
           << ",\"pkg_temp_c\":" << sanitizeDouble(sk.pkg_temp_c, -1.0)
           << ",\"freq_ghz\":" << sanitizeDouble(sk.freq_ghz, -1.0)
           << ",\"mem_read_gbs\":" << sanitizeDouble(sk.mem_read_gbs, -1.0)
           << ",\"mem_write_gbs\":" << sanitizeDouble(sk.mem_write_gbs, -1.0)
           << "}";
    }
    ss << "]"
       << ",\"cores\":[";

    for (size_t i = 0; i < s.cores.size(); ++i) {
        const auto& c = s.cores[i];
        if (i > 0) ss << ",";
        ss << "{\"id\":" << c.id
           << ",\"socket\":" << c.socket
           << ",\"core_id\":" << c.core_id
           << ",\"type\":\"" << jsonEscape(c.type) << "\""
           << ",\"freq_ghz\":" << sanitizeDouble(c.freq_ghz)
           << ",\"util_pct\":" << sanitizeDouble(c.util_pct)
           << ",\"temp_c\":" << sanitizeDouble(c.temp_c)
           << ",\"ipc\":" << sanitizeDouble(c.ipc)
           << ",\"gips\":" << sanitizeDouble(c.gips)
           << ",\"vcore_v\":" << sanitizeDouble(c.vcore_v, -1.0)
           << ",\"l2_hit_pct\":" << sanitizeDouble(c.l2_hit_pct, -1.0)
           << ",\"l3_hit_pct\":" << sanitizeDouble(c.l3_hit_pct, -1.0)
           << ",\"cc1_pct\":" << sanitizeDouble(c.cc1_pct, -1.0)
           << ",\"cc3_pct\":" << sanitizeDouble(c.cc3_pct, -1.0)
           << ",\"cc6_pct\":" << sanitizeDouble(c.cc6_pct, -1.0)
           << ",\"cc7_pct\":" << sanitizeDouble(c.cc7_pct, -1.0)
           << ",\"tma_retiring_pct\":" << sanitizeDouble(c.tma_retiring_pct, -1.0)
           << ",\"tma_frontend_pct\":" << sanitizeDouble(c.tma_frontend_pct, -1.0)
           << ",\"tma_backend_pct\":" << sanitizeDouble(c.tma_backend_pct, -1.0)
           << ",\"tma_bad_spec_pct\":" << sanitizeDouble(c.tma_bad_spec_pct, -1.0)
           << "}";
    }
    ss << "]}\n";
    return ss.str();
}

std::string buildPrometheusMetrics(const TelemetrySample& s)
{
    std::ostringstream out;
    out << std::fixed << std::setprecision(4);
    auto emitGauge = [&](const char* name, const char* help, double val) {
        if (!std::isfinite(val) || val < 0.0) return;
        out << "# HELP " << name << " " << help << "\n"
            << "# TYPE " << name << " gauge\n"
            << name << " " << val << "\n";
    };
    auto emitBoolGauge = [&](const char* name, const char* help, bool active) {
        out << "# HELP " << name << " " << help << "\n"
            << "# TYPE " << name << " gauge\n"
            << name << " " << (active ? 1 : 0) << "\n";
    };

    emitGauge("pcm_package_power_watts", "Intel Package power in watts", s.pkg_w);
    emitGauge("pcm_ia_power_watts", "IA Cores (PP0) power in watts", s.ia_w);
    emitGauge("pcm_gt_power_watts", "GT iGPU (PP1) power in watts", s.gt_w);
    emitGauge("pcm_dram_power_watts", "DRAM power in watts", s.dram_w);
    emitGauge("pcm_psys_power_watts", "Platform PSYS total power in watts", s.psys_w);
    emitGauge("pcm_vcore_volts", "Average CPU core voltage (IA32_PERF_STATUS)", s.vcore_v);
    if (s.hwp_epp >= 0) {
        emitGauge("pcm_hwp_epp", "Intel Speed Shift EPP (0=performance, 255=powersave)", static_cast<double>(s.hwp_epp));
    }
    emitGauge("pcm_freq_all_ghz", "Active average CPU frequency in GHz", s.freq_all_ghz);
    emitGauge("pcm_freq_p_avg_ghz", "P-Core average frequency in GHz", s.freq_p_avg_ghz);
    emitGauge("pcm_freq_e_avg_ghz", "E-Core average frequency in GHz", s.freq_e_avg_ghz);
    emitGauge("pcm_freq_max_ghz", "Peak logical core frequency in GHz", s.freq_max_ghz);
    emitGauge("pcm_uncore_freq_ghz", "Uncore / Ring frequency in GHz", s.uncore_ghz);
    emitGauge("pcm_uncore_volts", "Uncore fabric voltage from UFS_STATUS", s.uncore_v);
    emitGauge("pcm_uncore_throttle_ms", "Milliseconds the uncore frequency was throttled in this sample", s.uncore_throttle_ms);
    emitGauge("pcm_package_temp_celsius", "Package temperature in Celsius", s.pkg_temp_c);
    emitGauge("pcm_max_core_temp_celsius", "Hottest core temperature in Celsius", s.max_core_temp_c);
    emitGauge("pcm_utilization_percent", "CPU utilization / C0 residency percent", s.util_pct);
    emitGauge("pcm_ipc", "Instructions per cycle", s.ipc);
    emitGauge("pcm_gips", "Billions of retired instructions per second", s.gips);
    emitGauge("pcm_l2_cache_hit_percent", "L2 cache hit ratio percent", s.l2_hit_pct);
    emitGauge("pcm_l3_cache_hit_percent", "L3 cache hit ratio percent", s.l3_hit_pct);
    emitGauge("pcm_tma_retiring_percent", "Topdown TMA Retiring percent", s.tma_retiring_pct);
    emitGauge("pcm_tma_frontend_percent", "Topdown TMA Frontend Bound percent", s.tma_frontend_pct);
    emitGauge("pcm_tma_backend_percent", "Topdown TMA Backend Bound percent", s.tma_backend_pct);
    emitGauge("pcm_tma_bad_speculation_percent", "Topdown TMA Bad Speculation percent", s.tma_bad_spec_pct);
    emitGauge("pcm_mem_read_gbs", "Memory controller read bandwidth in GB/s", s.mem_read_gbs);
    emitGauge("pcm_mem_write_gbs", "Memory controller write bandwidth in GB/s", s.mem_write_gbs);
    emitGauge("pcm_mem_ia_gbs", "IMC IA requests bandwidth in GB/s", s.mem_ia_gbs);
    emitGauge("pcm_mem_gt_gbs", "IMC GT iGPU requests bandwidth in GB/s", s.mem_gt_gbs);
    emitGauge("pcm_mem_io_gbs", "IMC I/O requests bandwidth in GB/s", s.mem_io_gbs);

    out << "# HELP pcm_smi_count_total Cumulative SMI interrupts observed\n"
        << "# TYPE pcm_smi_count_total counter\n"
        << "pcm_smi_count_total " << s.cum_smi_count << "\n";

    emitBoolGauge("pcm_throttle_thermal", "Thermal throttling active flag", s.throttle_thermal);
    emitBoolGauge("pcm_throttle_prochot", "PROCHOT throttling active flag", s.throttle_prochot);
    emitBoolGauge("pcm_throttle_power", "Package power limit (PL1/PL2) throttling active flag", s.throttle_power);
    emitBoolGauge("pcm_throttle_current", "EDP current limit throttling active flag", s.throttle_current);
    emitBoolGauge("pcm_throttle_vr_thermal", "VR thermal throttling active flag", s.throttle_vr_thermal);

    return out.str();
}

std::string queryReadOnlyMsrJson(const std::string& queryString, int numLogicalCores)
{
    std::string addrStr;
    int coreIdx = 0;

    std::istringstream qss(queryString);
    std::string pair;
    while (std::getline(qss, pair, '&')) {
        size_t eq = pair.find('=');
        if (eq == std::string::npos) continue;
        std::string k = pair.substr(0, eq);
        std::string v = pair.substr(eq + 1);
        if (k == "addr") {
            addrStr = trimString(v);
        } else if (k == "core") {
            coreIdx = std::atoi(v.c_str());
        }
    }

    if (addrStr.empty()) {
        return "{\"ok\":false,\"error\":\"Missing addr query parameter\"}\n";
    }
    if (coreIdx < 0 || coreIdx >= std::max(1, numLogicalCores)) {
        return "{\"ok\":false,\"error\":\"Core index out of range\"}\n";
    }

    char* endPtr = nullptr;
    unsigned long long parsedAddr = std::strtoull(addrStr.c_str(), &endPtr, 16);
    if (endPtr == addrStr.c_str() || *endPtr != '\0' || parsedAddr > 0xFFFFFFFFULL) {
        return "{\"ok\":false,\"error\":\"Invalid hexadecimal MSR address\"}\n";
    }

    try {
        MsrHandle h(static_cast<uint32>(coreIdx));
        uint64 val = 0;
        if (h.read(static_cast<uint64>(parsedAddr), &val) != sizeof(uint64)) {
            return "{\"ok\":false,\"error\":\"MSR read failed (#GP or unsupported on this core)\"}\n";
        }
        uint64_t hi32 = (val >> 32) & 0xFFFFFFFFULL;
        uint64_t lo32 = val & 0xFFFFFFFFULL;
        std::ostringstream out;
        out << "{\"ok\":true"
            << ",\"addr\":\"" << formatHexAddr(parsedAddr) << "\""
            << ",\"core\":" << coreIdx
            << ",\"hex\":\"" << formatHex64(val) << "\""
            << ",\"dec\":" << static_cast<unsigned long long>(val)
            << ",\"hi32\":\"" << formatHex32(hi32) << "\""
            << ",\"lo32\":\"" << formatHex32(lo32) << "\""
            << "}\n";
        return out.str();
    } catch (...) {
        return "{\"ok\":false,\"error\":\"Failed to open MsrHandle on core\"}\n";
    }
}

class LocalHttpServer {
public:
    bool start(int port, int numLogicalCores)
    {
        num_cores_ = numLogicalCores;
        if (port <= 0) return true;
        listen_fd_ = ::socket(AF_INET, SOCK_STREAM, 0);
        if (listen_fd_ < 0) {
            std::cerr << "Warning: failed to create HTTP socket: " << strerror(errno) << "\n";
            return false;
        }

        int yes = 1;
        setsockopt(listen_fd_, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));

        int flags = fcntl(listen_fd_, F_GETFL, 0);
        if (flags >= 0) {
            fcntl(listen_fd_, F_SETFL, flags | O_NONBLOCK);
        }

        sockaddr_in addr{};
        addr.sin_family = AF_INET;
        addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
        addr.sin_port = htons(static_cast<uint16_t>(port));

        if (::bind(listen_fd_, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0) {
            std::cerr << "Warning: HTTP server bind 127.0.0.1:" << port << " failed: " << strerror(errno) << "\n";
            ::close(listen_fd_);
            listen_fd_ = -1;
            return false;
        }

        if (::listen(listen_fd_, 16) != 0) {
            std::cerr << "Warning: HTTP server listen failed: " << strerror(errno) << "\n";
            ::close(listen_fd_);
            listen_fd_ = -1;
            return false;
        }

        port_ = port;
        return true;
    }

    int port() const { return port_; }

    void updatePayloads(const std::string& helloJson, const std::string& sampleJson, const std::string& promMetrics)
    {
        hello_trimmed_ = trimTrailingNewlines(helloJson);
        sample_trimmed_ = trimTrailingNewlines(sampleJson);
        prom_metrics_ = promMetrics;
    }

    void poll()
    {
        if (listen_fd_ < 0) return;
        for (int i = 0; i < 8; ++i) {
            int cfd = ::accept(listen_fd_, nullptr, nullptr);
            if (cfd < 0) {
                break;
            }
            int set = 1;
            setsockopt(cfd, SOL_SOCKET, SO_NOSIGPIPE, &set, sizeof(set));
            int bufSize = 262144;
            setsockopt(cfd, SOL_SOCKET, SO_SNDBUF, &bufSize, sizeof(bufSize));
            setsockopt(cfd, SOL_SOCKET, SO_RCVBUF, &bufSize, sizeof(bufSize));

            timeval tv{};
            tv.tv_sec = 0;
            tv.tv_usec = 50000;
            setsockopt(cfd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
            setsockopt(cfd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

            char reqBuf[2048]{};
            ssize_t n = ::recv(cfd, reqBuf, sizeof(reqBuf) - 1, 0);
            if (n > 0) {
                std::string req(reqBuf, static_cast<size_t>(n));
                handleRequest(cfd, req);
            }
            ::close(cfd);
        }
    }

    void stop()
    {
        if (listen_fd_ >= 0) {
            ::close(listen_fd_);
            listen_fd_ = -1;
        }
        port_ = 0;
    }

    ~LocalHttpServer()
    {
        stop();
    }

private:
    void handleRequest(int cfd, const std::string& req) const
    {
        std::istringstream iss(req);
        std::string method, rawPath;
        iss >> method >> rawPath;

        std::string path = rawPath;
        std::string query;
        size_t qpos = rawPath.find('?');
        if (qpos != std::string::npos) {
            path = rawPath.substr(0, qpos);
            query = rawPath.substr(qpos + 1);
        }

        std::string status = "200 OK";
        std::string contentType = "text/plain; charset=utf-8";
        std::string body;

        if (method != "GET") {
            status = "405 Method Not Allowed";
            body = "Method Not Allowed\n";
        } else if (path == "/metrics") {
            contentType = "text/plain; version=0.0.4; charset=utf-8";
            body = prom_metrics_;
        } else if (path == "/msr") {
            contentType = "application/json; charset=utf-8";
            body = queryReadOnlyMsrJson(query, num_cores_);
        } else if (path == "/json" || path == "/") {
            contentType = "application/json; charset=utf-8";
            if (hello_trimmed_.empty() || sample_trimmed_.empty()) {
                body = "{\"status\":\"initializing\"}\n";
            } else {
                body = "{\"hardware\":" + hello_trimmed_ + ",\"latest\":" + sample_trimmed_ + "}\n";
            }
        } else {
            status = "404 Not Found";
            body = "Not Found\n";
        }

        std::ostringstream resp;
        resp << "HTTP/1.1 " << status << "\r\n"
             << "Content-Type: " << contentType << "\r\n"
             << "Content-Length: " << body.size() << "\r\n"
             << "Cache-Control: no-store\r\n"
             << "Access-Control-Allow-Origin: *\r\n"
             << "Connection: close\r\n\r\n"
             << body;

        const std::string raw = resp.str();
        size_t sent = 0;
        while (sent < raw.size()) {
            ssize_t w = ::send(cfd, raw.data() + sent, raw.size() - sent, 0);
            if (w > 0) {
                sent += static_cast<size_t>(w);
            } else if (w < 0 && errno == EINTR) {
                continue;
            } else {
                break;
            }
        }
    }

    int listen_fd_ = -1;
    int port_ = 0;
    int num_cores_ = 1;
    std::string hello_trimmed_;
    std::string sample_trimmed_;
    std::string prom_metrics_;
};

class UnixSocketBroadcaster {
public:
    explicit UnixSocketBroadcaster(const std::string& path) : path_(path) {}

    ~UnixSocketBroadcaster()
    {
        closeAll();
    }

    bool start()
    {
        if (path_.empty()) return true;

        unlink(path_.c_str());
        listen_fd_ = ::socket(AF_UNIX, SOCK_STREAM, 0);
        if (listen_fd_ < 0) {
            std::cerr << "Failed to create Unix socket: " << strerror(errno) << "\n";
            return false;
        }

        int bufSize = 262144;
        setsockopt(listen_fd_, SOL_SOCKET, SO_SNDBUF, &bufSize, sizeof(bufSize));
        setsockopt(listen_fd_, SOL_SOCKET, SO_RCVBUF, &bufSize, sizeof(bufSize));

        int flags = fcntl(listen_fd_, F_GETFL, 0);
        if (flags >= 0) {
            fcntl(listen_fd_, F_SETFL, flags | O_NONBLOCK);
        }

        sockaddr_un addr{};
        addr.sun_family = AF_UNIX;
        if (path_.size() >= sizeof(addr.sun_path)) {
            std::cerr << "Socket path too long: " << path_ << "\n";
            ::close(listen_fd_);
            listen_fd_ = -1;
            return false;
        }
        std::strncpy(addr.sun_path, path_.c_str(), sizeof(addr.sun_path) - 1);

        if (::bind(listen_fd_, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0) {
            std::cerr << "Failed to bind Unix socket " << path_ << ": " << strerror(errno) << "\n";
            ::close(listen_fd_);
            listen_fd_ = -1;
            return false;
        }

        chmod(path_.c_str(), 0666);

        if (::listen(listen_fd_, 16) != 0) {
            std::cerr << "Failed to listen on Unix socket " << path_ << ": " << strerror(errno) << "\n";
            ::close(listen_fd_);
            listen_fd_ = -1;
            unlink(path_.c_str());
            return false;
        }

        return true;
    }

    void setHello(const std::string& helloJson)
    {
        hello_json_ = helloJson;
    }

    void acceptNewClients()
    {
        if (listen_fd_ < 0) return;
        while (true) {
            int cfd = ::accept(listen_fd_, nullptr, nullptr);
            if (cfd < 0) {
                break;
            }
            int flags = fcntl(cfd, F_GETFL, 0);
            if (flags >= 0) {
                fcntl(cfd, F_SETFL, flags | O_NONBLOCK);
            }
            int set = 1;
            setsockopt(cfd, SOL_SOCKET, SO_NOSIGPIPE, &set, sizeof(set));
            int bufSize = 262144;
            setsockopt(cfd, SOL_SOCKET, SO_SNDBUF, &bufSize, sizeof(bufSize));
            setsockopt(cfd, SOL_SOCKET, SO_RCVBUF, &bufSize, sizeof(bufSize));
            if (!hello_json_.empty()) {
                if (!writeAllNonBlocking(cfd, hello_json_)) {
                    ::close(cfd);
                    continue;
                }
            }
            clients_.push_back(cfd);
        }
    }

    void broadcast(const std::string& payload)
    {
        acceptNewClients();
        for (auto it = clients_.begin(); it != clients_.end();) {
            if (!writeAllNonBlocking(*it, payload)) {
                ::close(*it);
                it = clients_.erase(it);
            } else {
                ++it;
            }
        }
    }

    void closeAll()
    {
        for (int fd : clients_) {
            ::close(fd);
        }
        clients_.clear();
        if (listen_fd_ >= 0) {
            ::close(listen_fd_);
            listen_fd_ = -1;
        }
        if (!path_.empty()) {
            unlink(path_.c_str());
        }
    }

private:
    static bool writeAllNonBlocking(int fd, const std::string& data)
    {
        size_t offset = 0;
        const auto deadline = std::chrono::steady_clock::now() + std::chrono::milliseconds(150);
        while (offset < data.size()) {
            ssize_t n = ::send(fd, data.data() + offset, data.size() - offset, 0);
            if (n > 0) {
                offset += static_cast<size_t>(n);
                continue;
            }
            if (n < 0 && errno == EINTR) {
                continue;
            }
            if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
                const auto now = std::chrono::steady_clock::now();
                if (now >= deadline) {
                    return false;
                }
                int remainingMs = static_cast<int>(
                    std::chrono::duration_cast<std::chrono::milliseconds>(deadline - now).count());
                if (remainingMs < 1) remainingMs = 1;
                pollfd pfd{};
                pfd.fd = fd;
                pfd.events = POLLOUT;
                int prc = ::poll(&pfd, 1, remainingMs);
                if (prc < 0) {
                    if (errno == EINTR) continue;
                    return false;
                }
                if (prc == 0 || (pfd.revents & (POLLERR | POLLHUP | POLLNVAL))) {
                    return false;
                }
                continue;
            }
            return false;
        }
        return true;
    }

    std::string path_;
    std::string hello_json_;
    int listen_fd_ = -1;
    std::vector<int> clients_;
};

int runSelfTest()
{
    PCM_CPUID_INFO info1{};
    pcm_cpuid(0, info1);
    const uint32 max_leaf = static_cast<uint32>(info1.array[0]);
    pcm_cpuid(1, info1);
    const int family = static_cast<int>(((info1.reg.eax >> 8) & 0xFU) + ((info1.reg.eax >> 20) & 0xFFU));
    const int model = static_cast<int>(((info1.reg.eax >> 4) & 0xFU) | (((info1.reg.eax >> 16) & 0xFU) << 4));
    bool hybrid = false;
    if (max_leaf >= 0x7) {
        PCM_CPUID_INFO info7{};
        pcm_cpuid(7, 0, info7);
        hybrid = ((info7.reg.edx >> 15) & 1U) != 0;
    }
    double nominal_ghz = 0.0;
    if (max_leaf >= 0x16) {
        PCM_CPUID_INFO info16{};
        pcm_cpuid(0x16, info16);
        nominal_ghz = static_cast<double>(extract_bits_32(info16.reg.eax, 0, 15)) / 1000.0;
    }
    int32 ncpus = 0;
    size_t sz = sizeof(ncpus);
    sysctlbyname("hw.logicalcpu", &ncpus, &sz, nullptr, 0);

    HardwareInfo hw;
    hw.cpu_brand = getCPUBrandFromCPUID();
    hw.cpu_family = family;
    hw.cpu_model = model;
    hw.is_hybrid = hybrid;
    hw.num_logical_cores = ncpus;
    hw.nominal_ghz = nominal_ghz;
    hw.has_pkg_power = true;
    hw.interval_ms = 1000;

    TelemetrySample sample;
    sample.ts_ms = std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::system_clock::now().time_since_epoch()).count();
    sample.dt_s = 0.5;
    sample.pkg_w = 0.0;
    sample.freq_all_ghz = nominal_ghz;
    sample.pkg_temp_c = 0.0;
    CoreSample cs;
    cs.id = 0;
    cs.core_id = 0;
    cs.type = hybrid ? "P" : "C";
    cs.freq_ghz = nominal_ghz;
    sample.cores.push_back(cs);

    std::cout << serializeHello(hw);
    std::cout << serializeSample(sample);
    std::cout.flush();
    return 0;
}

void printUsage(const char* prog)
{
    std::cout << "Usage: " << prog << " [options]\n"
              << "  --interval <ms>     Sampling interval in ms (100..10000, default 1000)\n"
              << "  --socket <path>     Broadcast NDJSON stream over Unix domain socket\n"
              << "  --http-port <port>  Expose localhost HTTP /metrics (Prometheus), /json, /msr\n"
              << "  --pmu-preset <name> PMU event preset: default | branch | cache_tlb | memory_retired\n"
              << "  --stdout            Print NDJSON stream to stdout (default if no --socket)\n"
              << "  --daemon            Detach and run in background (no TTY/nohup required)\n"
              << "  --pidfile <path>    Write daemon PID to path\n"
              << "  --logfile <path>    Redirect daemon stdout/stderr to log file\n"
              << "  --csv <path>        Write PowerLog-compatible CSV to path\n"
              << "  --count <N>         Stop after N samples\n"
              << "  --check-driver      Exit 0 if PcmMsrDriver.kext is loaded, 1 otherwise\n"
              << "  --self-test         Verify CPUID and JSON output without driver/root\n";
}

bool daemonizeProcess(const std::string& pidfile, const std::string& logfile)
{
    pid_t pid = ::fork();
    if (pid < 0) {
        std::cerr << "fork() failed: " << strerror(errno) << "\n";
        return false;
    }
    if (pid > 0) {
        ::_exit(0);
    }

    if (::setsid() < 0) {
        std::cerr << "setsid() failed: " << strerror(errno) << "\n";
        return false;
    }

    int devnull = ::open("/dev/null", O_RDONLY);
    if (devnull >= 0) {
        ::dup2(devnull, STDIN_FILENO);
        if (devnull > STDERR_FILENO) ::close(devnull);
    }

    int outfd = -1;
    if (!logfile.empty()) {
        outfd = ::open(logfile.c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0644);
    }
    if (outfd < 0) {
        outfd = ::open("/dev/null", O_WRONLY);
    }
    if (outfd >= 0) {
        ::dup2(outfd, STDOUT_FILENO);
        ::dup2(outfd, STDERR_FILENO);
        if (outfd > STDERR_FILENO) ::close(outfd);
    }

    if (!pidfile.empty()) {
        std::ofstream pf(pidfile, std::ios::out | std::ios::trunc);
        if (pf.is_open()) {
            pf << ::getpid() << "\n";
            pf.close();
        }
    }
    return true;
}

template <class StateType>
bool hasValidTopdownSlots(PCM* m, const StateType& before, const StateType& after)
{
    if (!m || !m->isHWTMAL1Supported()) {
        return false;
    }
    return getAllSlotsRaw(before, after) > 0 && getAllSlots(before, after) > 0;
}

PCM::ErrorCode programPmuPreset(PCM* m, const std::string& preset)
{
    if (preset == "default") {
        return m->program(PCM::DEFAULT_EVENTS, nullptr, true);
    }
    PCM::CustomCoreEventDescription events[4]{};
    if (preset == "branch") {
        events[0] = {0xC4, 0x00}; // BR_INST_RETIRED.ALL_BRANCHES
        events[1] = {0xC5, 0x00}; // BR_MISP_RETIRED.ALL_BRANCHES
        events[2] = {0xC4, 0x01}; // BR_INST_RETIRED.COND
        events[3] = {0xC5, 0x01}; // BR_MISP_RETIRED.COND
    } else if (preset == "cache_tlb") {
        events[0] = {0xD1, 0x01}; // MEM_LOAD_RETIRED.L1_HIT
        events[1] = {0xD1, 0x08}; // MEM_LOAD_RETIRED.L1_MISS
        events[2] = {0x08, 0x01}; // DTLB_LOAD_MISSES.MISS_CAUSES_A_WALK
        events[3] = {0x85, 0x01}; // ITLB_MISSES.MISS_CAUSES_A_WALK
    } else if (preset == "memory_retired") {
        events[0] = {0xD1, 0x01}; // MEM_LOAD_RETIRED.L1_HIT
        events[1] = {0xD1, 0x02}; // MEM_LOAD_RETIRED.L2_HIT
        events[2] = {0xD1, 0x04}; // MEM_LOAD_RETIRED.L3_HIT
        events[3] = {0xD1, 0x20}; // MEM_LOAD_RETIRED.L3_MISS
    }
    return m->program(PCM::CUSTOM_CORE_EVENTS, events, true);
}

} // namespace

int main(int argc, char* argv[])
{
    int interval_ms = 1000;
    int http_port = 0;
    std::string pmu_preset = "default";
    std::string socket_path;
    std::string csv_path;
    std::string pid_file;
    std::string log_file;
    bool use_stdout = false;
    bool stdout_explicit = false;
    bool daemon_mode = false;
    int64_t max_count = -1;
    bool check_driver = false;
    bool self_test = false;

    for (int i = 1; i < argc; ++i) {
        std::string arg = argv[i];
        if (arg == "--interval" && i + 1 < argc) {
            interval_ms = std::max(100, std::min(10000, std::atoi(argv[++i])));
        } else if (arg == "--http-port" && i + 1 < argc) {
            int p = std::atoi(argv[++i]);
            if (p >= 1 && p <= 65535) {
                http_port = p;
            }
        } else if (arg == "--pmu-preset" && i + 1 < argc) {
            std::string candidate = argv[++i];
            if (isValidPmuPreset(candidate)) {
                pmu_preset = candidate;
            }
        } else if (arg == "--socket" && i + 1 < argc) {
            socket_path = argv[++i];
        } else if (arg == "--stdout") {
            use_stdout = true;
            stdout_explicit = true;
        } else if (arg == "--daemon") {
            daemon_mode = true;
        } else if (arg == "--pidfile" && i + 1 < argc) {
            pid_file = argv[++i];
        } else if (arg == "--logfile" && i + 1 < argc) {
            log_file = argv[++i];
        } else if (arg == "--csv" && i + 1 < argc) {
            csv_path = argv[++i];
        } else if (arg == "--count" && i + 1 < argc) {
            max_count = std::atoll(argv[++i]);
        } else if (arg == "--check-driver") {
            check_driver = true;
        } else if (arg == "--self-test") {
            self_test = true;
        } else if (arg == "-h" || arg == "--help") {
            printUsage(argv[0]);
            return 0;
        } else {
            std::cerr << "Unknown argument: " << arg << "\n";
            printUsage(argv[0]);
            return 2;
        }
    }

    if (check_driver) {
        const bool loaded = MSRAccessor::isDriverLoaded();
        std::cout << "{\"driver_loaded\":" << (loaded ? "true" : "false") << "}\n";
        return loaded ? 0 : 1;
    }

    if (self_test) {
        return runSelfTest();
    }

    if (socket_path.empty() || stdout_explicit) {
        use_stdout = true;
    }

    std::signal(SIGPIPE, SIG_IGN);
    std::signal(SIGHUP, SIG_IGN);
    std::signal(SIGINT, signalHandler);
    std::signal(SIGTERM, signalHandler);

    if (daemon_mode) {
        if (!daemonizeProcess(pid_file, log_file)) {
            return 1;
        }
        if (!stdout_explicit) {
            use_stdout = false;
        }
    } else if (!pid_file.empty()) {
        std::ofstream pf(pid_file, std::ios::out | std::ios::trunc);
        if (pf.is_open()) {
            pf << ::getpid() << "\n";
            pf.close();
        }
    }

    UnixSocketBroadcaster broadcaster(socket_path);
    if (!socket_path.empty() && !broadcaster.start()) {
        return 1;
    }

    PCM* m = PCM::getInstance();
    if (!m || !m->good()) {
        std::cerr << "{\"type\":\"error\",\"message\":\"Failed to initialize PCM. Ensure PcmMsrDriver.kext is loaded and run as root (sudo).\"}\n";
        return 1;
    }

    PCM::ErrorCode status = programPmuPreset(m, pmu_preset);
    if (status == PCM::PMUBusy) {
        m->resetPMU();
        status = programPmuPreset(m, pmu_preset);
    }
    if (status != PCM::Success) {
        std::cerr << "{\"type\":\"error\",\"message\":\"PCM::program failed with error code " << static_cast<int>(status) << "\"}\n";
        m->cleanup();
        return 1;
    }

    const int num_cores = static_cast<int>(m->getNumCores());

    LocalHttpServer httpServer;
    if (http_port > 0) {
        if (!httpServer.start(http_port, num_cores)) {
            http_port = 0;
        }
    }

    // Detect real CPUID family/model + TjMax + PL1/PL2 + Tau + HWP + PSYS + Turbo ratios
    PCM_CPUID_INFO info1{};
    pcm_cpuid(1, info1);
    const int cpuid_family = static_cast<int>(((info1.reg.eax >> 8) & 0xFU) + ((info1.reg.eax >> 20) & 0xFFU));
    const int cpuid_model = static_cast<int>(((info1.reg.eax >> 4) & 0xFU) | (((info1.reg.eax >> 16) & 0xFU) << 4));

    int tj_max_c = 100;
    double pl1_w = -1.0;
    double pl2_w = -1.0;
    double pl1_tau_s = -1.0;
    double pl2_tau_s = -1.0;
    bool pl_locked = false;
    bool has_psys = false;
    bool hwp_enabled = false;
    int hwp_highest = -1;
    int hwp_guaranteed = -1;
    int hwp_efficient = -1;
    int hwp_lowest = -1;
    std::vector<int> turbo_ratios;
    std::unique_ptr<MsrHandle> msr0;

    try {
        msr0 = std::make_unique<MsrHandle>(0);
        uint64 temp_target = 0;
        if (msr0->read(0x1A2ULL, &temp_target) == sizeof(uint64)) {
            int parsed = static_cast<int>((temp_target >> 16) & 0xFFULL);
            if (parsed >= 50 && parsed <= 130) {
                tj_max_c = parsed;
            }
        }
        uint64 rapl_unit = 0;
        uint64 pkg_limit = 0;
        if (msr0->read(MSR_RAPL_POWER_UNIT, &rapl_unit) == sizeof(uint64) &&
            msr0->read(0x610ULL, &pkg_limit) == sizeof(uint64)) {
            uint64 pwr_exp = rapl_unit & 0xFULL;
            double pwr_unit = 1.0 / static_cast<double>(1ULL << pwr_exp);
            uint64 time_exp = (rapl_unit >> 16) & 0xFULL;
            double time_unit = 1.0 / static_cast<double>(1ULL << time_exp);

            if ((pkg_limit >> 15) & 1ULL) {
                pl1_w = static_cast<double>(pkg_limit & 0x7FFFULL) * pwr_unit;
                pl1_tau_s = parseRaplTauSeconds((pkg_limit >> 17) & 0x7FULL, time_unit);
            }
            if ((pkg_limit >> 47) & 1ULL) {
                pl2_w = static_cast<double>((pkg_limit >> 32) & 0x7FFFULL) * pwr_unit;
                pl2_tau_s = parseRaplTauSeconds((pkg_limit >> 49) & 0x7FULL, time_unit);
            }
            pl_locked = ((pkg_limit >> 63) & 1ULL) != 0;
        }
        uint64 psys_raw = 0;
        if (msr0->read(0x64DULL, &psys_raw) == sizeof(uint64) && psys_raw != 0) {
            has_psys = true;
        }
        uint64 hwp_en = 0;
        if (msr0->read(0x770ULL, &hwp_en) == sizeof(uint64)) {
            hwp_enabled = (hwp_en & 1ULL) != 0;
        }
        uint64 hwp_cap = 0;
        if (msr0->read(0x771ULL, &hwp_cap) == sizeof(uint64)) {
            hwp_highest = static_cast<int>(hwp_cap & 0xFFULL);
            hwp_guaranteed = static_cast<int>((hwp_cap >> 8) & 0xFFULL);
            hwp_efficient = static_cast<int>((hwp_cap >> 16) & 0xFFULL);
            hwp_lowest = static_cast<int>((hwp_cap >> 24) & 0xFFULL);
        }
        uint64 turbo_limit = 0;
        if (msr0->read(0x1ADULL, &turbo_limit) == sizeof(uint64)) {
            for (int b = 0; b < 8; ++b) {
                int ratio = static_cast<int>((turbo_limit >> (b * 8)) & 0xFFULL);
                if (ratio >= 10 && ratio <= 80) {
                    turbo_ratios.push_back(ratio);
                } else {
                    break;
                }
            }
        }
    } catch (...) {
        msr0.reset();
    }

    int num_p_threads = 0;
    int num_e_threads = 0;
    for (int i = 0; i < num_cores; ++i) {
        if (!m->isCoreOnline(i)) continue;
        if (m->isHybrid()) {
            if (m->getCoreType(i) == TopologyEntry::Atom) {
                ++num_e_threads;
            } else {
                ++num_p_threads;
            }
        } else {
            ++num_p_threads;
        }
    }

    SystemCounterState beforeSys, afterSys;
    std::vector<SocketCounterState> beforeSock, afterSock;
    std::vector<CoreCounterState> beforeCore, afterCore;

    m->getAllCounterStates(beforeSys, beforeSock, beforeCore);
    if (systemEnergyStatusValid(beforeSys)) {
        has_psys = true;
    }

    const bool is_default_pmu = (pmu_preset == "default");

    HardwareInfo hw;
    hw.cpu_brand = getCPUBrandFromCPUID();
    hw.cpu_family = cpuid_family;
    hw.cpu_model = cpuid_model;
    hw.is_hybrid = m->isHybrid();
    hw.num_logical_cores = num_cores;
    hw.num_p_cores = m->isHybrid() ? (num_p_threads / std::max(1, static_cast<int>(m->getThreadsPerCore()))) : (num_cores / std::max(1, static_cast<int>(m->getThreadsPerCore())));
    hw.num_e_cores = m->isHybrid() ? num_e_threads : 0;
    hw.nominal_ghz = static_cast<double>(m->getNominalFrequency()) / 1e9;
    hw.tj_max_c = tj_max_c;
    hw.pl1_watts = pl1_w;
    hw.pl2_watts = pl2_w;
    hw.pl1_tau_s = pl1_tau_s;
    hw.pl2_tau_s = pl2_tau_s;
    hw.pl_locked = pl_locked;
    hw.tdp_watts = (m->getPackageThermalSpecPower() > 0) ? static_cast<double>(m->getPackageThermalSpecPower()) : -1.0;
    hw.min_power_watts = (m->getPackageMinimumPower() > 0) ? static_cast<double>(m->getPackageMinimumPower()) : -1.0;
    hw.max_power_watts = (m->getPackageMaximumPower() > 0) ? static_cast<double>(m->getPackageMaximumPower()) : -1.0;
    hw.has_pkg_power = m->packageEnergyMetricsAvailable();
    hw.has_pp0_power = m->ppEnergyMetricsAvailable();
    hw.has_pp1_power = m->ppEnergyMetricsAvailable();
    hw.has_dram_power = m->dramEnergyMetricsAvailable();
    hw.has_psys = has_psys;
    hw.has_mem_bw = m->hasClientMCCounters();
    hw.has_tma_l1 = is_default_pmu && m->isHWTMAL1Supported();
    hw.has_tma_l2 = is_default_pmu && m->isHWTMAL2Supported();
    hw.has_voltage = beforeSys.isPerfStatusVoltageAvailable();
    hw.hwp_enabled = hwp_enabled;
    hw.hwp_highest = hwp_highest;
    hw.hwp_guaranteed = hwp_guaranteed;
    hw.hwp_efficient = hwp_efficient;
    hw.hwp_lowest = hwp_lowest;
    hw.turbo_ratios = turbo_ratios;
    hw.pmu_preset = pmu_preset;
    hw.custom_event_names = getPresetEventNames(pmu_preset);
    hw.interval_ms = interval_ms;
    hw.http_port = httpServer.port();

    const std::string hello_json = serializeHello(hw);
    broadcaster.setHello(hello_json);
    httpServer.updatePayloads(hello_json, "", "");
    if (use_stdout) {
        std::cout << hello_json << std::flush;
    }

    std::ofstream csv_file;
    if (!csv_path.empty()) {
        csv_file.open(csv_path, std::ios::out | std::ios::trunc);
        if (csv_file.is_open()) {
            csv_file << "TimestampMs,Elapsed(s),PackagePower(W),IAPower(W),GTPower(W),DRAMPower(W),PSYS(W),"
                     << "AllCoreFreq(GHz),PCoreAvg(GHz),ECoreAvg(GHz),MaxFreq(GHz),"
                     << "PackageTemp(C),MaxCoreTemp(C),Utilization(%),IPC,GIPS,MemRead(GB/s),MemWrite(GB/s),"
                     << "Vcore(V),EPP,L2Hit(%),L3Hit(%),UncoreFreq(GHz),TMARetiring(%),TMAFrontend(%),TMABackend(%),TMABadSpec(%),SMI\n";
        }
    }

    auto start_tp = std::chrono::steady_clock::now();
    auto prev_tp = start_tp;

    double cum_pkg_j = 0.0;
    uint64_t cum_smi_count = 0;
    int64_t sample_idx = 0;

    while (g_running && (max_count < 0 || sample_idx < max_count)) {
        int remaining = interval_ms;
        while (remaining > 0 && g_running) {
            int chunk = std::min(50, remaining);
            std::this_thread::sleep_for(std::chrono::milliseconds(chunk));
            remaining -= chunk;
            broadcaster.acceptNewClients();
            httpServer.poll();
        }
        if (!g_running) break;

        m->getAllCounterStates(afterSys, afterSock, afterCore);
        auto now_tp = std::chrono::steady_clock::now();
        double dt_s = std::chrono::duration<double>(now_tp - prev_tp).count();
        if (dt_s <= 0.0) dt_s = static_cast<double>(interval_ms) / 1000.0;
        double elapsed_s = std::chrono::duration<double>(now_tp - start_tp).count();

        TelemetrySample s;
        s.ts_ms = std::chrono::duration_cast<std::chrono::milliseconds>(
            std::chrono::system_clock::now().time_since_epoch()).count();
        s.elapsed_s = elapsed_s;
        s.dt_s = dt_s;

        if (hw.has_pkg_power) {
            double pkg_j = getConsumedJoules(beforeSys, afterSys);
            if (pkg_j >= 0.0) {
                cum_pkg_j += pkg_j;
                s.pkg_w = pkg_j / dt_s;
            }
        }
        s.cum_pkg_j = cum_pkg_j;

        if (hw.has_pp0_power) {
            double ia_j = getConsumedJoules(0, beforeSys, afterSys);
            if (ia_j >= 0.0) s.ia_w = ia_j / dt_s;
            double gt_j = getConsumedJoules(1, beforeSys, afterSys);
            if (gt_j >= 0.0) s.gt_w = gt_j / dt_s;
        }

        if (hw.has_dram_power) {
            double dram_j = getDRAMConsumedJoules(beforeSys, afterSys);
            if (dram_j >= 0.0) s.dram_w = dram_j / dt_s;
        }

        if (hw.has_psys && systemEnergyStatusValid(beforeSys) && systemEnergyStatusValid(afterSys)) {
            double sys_j = getSystemConsumedJoules(beforeSys, afterSys);
            if (std::isfinite(sys_j) && sys_j >= 0.0) {
                double pw = sys_j / dt_s;
                if (pw >= 0.0 && pw < 1000.0) {
                    s.psys_w = pw;
                }
            }
        }

        s.freq_all_ghz = sanitizeDouble(getActiveAverageFrequency(beforeSys, afterSys) / 1e9);
        s.freq_eff_ghz = sanitizeDouble(getAverageFrequency(beforeSys, afterSys) / 1e9);
        s.ipc = sanitizeDouble(getIPC(beforeSys, afterSys));
        double c_ipc = getCoreIPC(beforeSys, afterSys);
        s.core_ipc = (std::isfinite(c_ipc) && c_ipc >= 0.0) ? c_ipc : -1.0;
        s.gips = sanitizeDouble(static_cast<double>(getInstructionsRetired(beforeSys, afterSys)) / (dt_s * 1e9), 0.0);

        if (afterSys.isPerfStatusVoltageAvailable()) {
            double v = afterSys.getPerfStatusVoltage();
            if (std::isfinite(v) && v > 0.0 && v < 3.0) {
                s.vcore_v = v;
            }
        }
        if (afterSys.isPerfStatusRatioAvailable()) {
            double r = afterSys.getPerfStatusRatio();
            if (std::isfinite(r) && r > 0.0) {
                s.perf_ratio = r;
            }
        }

        if (m->isCoreCStateResidencySupported(0)) {
            s.c0_res_pct = clampDouble(getCoreCStateResidency(0, beforeSys, afterSys) * 100.0, 0.0, 100.0);
            s.util_pct = s.c0_res_pct;
        } else {
            s.util_pct = clampDouble(getExecUsage(beforeSys, afterSys) * 100.0, 0.0, 100.0);
            s.c0_res_pct = s.util_pct;
        }
        if (m->isCoreCStateResidencySupported(1)) s.cc1_pct = clampDouble(getCoreCStateResidency(1, beforeSys, afterSys) * 100.0, 0.0, 100.0);
        if (m->isCoreCStateResidencySupported(3)) s.cc3_pct = clampDouble(getCoreCStateResidency(3, beforeSys, afterSys) * 100.0, 0.0, 100.0);
        if (m->isCoreCStateResidencySupported(6)) s.cc6_pct = clampDouble(getCoreCStateResidency(6, beforeSys, afterSys) * 100.0, 0.0, 100.0);
        if (m->isCoreCStateResidencySupported(7)) s.cc7_pct = clampDouble(getCoreCStateResidency(7, beforeSys, afterSys) * 100.0, 0.0, 100.0);

        if (is_default_pmu) {
            if (m->isL2CacheHitRatioAvailable()) {
                s.l2_hit_pct = clampDouble(getL2CacheHitRatio(beforeSys, afterSys) * 100.0, 0.0, 100.0);
            }
            if (m->isL3CacheHitRatioAvailable()) {
                s.l3_hit_pct = clampDouble(getL3CacheHitRatio(beforeSys, afterSys) * 100.0, 0.0, 100.0);
            }
            if (m->isL2CacheMissesAvailable()) {
                s.l2_misses_k = sanitizeDouble(static_cast<double>(getL2CacheMisses(beforeSys, afterSys)) / (dt_s * 1000.0), 0.0);
            }
            if (m->isL3CacheMissesAvailable()) {
                s.l3_misses_k = sanitizeDouble(static_cast<double>(getL3CacheMisses(beforeSys, afterSys)) / (dt_s * 1000.0), 0.0);
            }

            if (hw.has_tma_l1 && hasValidTopdownSlots(m, beforeSys, afterSys)) {
                s.tma_retiring_pct = clampDouble(getRetiring(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                s.tma_frontend_pct = clampDouble(getFrontendBound(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                s.tma_backend_pct = clampDouble(getBackendBound(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                s.tma_bad_spec_pct = clampDouble(getBadSpeculation(beforeSys, afterSys) * 100.0, 0.0, 100.0);

                if (hw.has_tma_l2) {
                    s.tma_mem_bound_pct = clampDouble(getMemoryBound(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                    s.tma_core_bound_pct = clampDouble(getCoreBound(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                    s.tma_fetch_lat_pct = clampDouble(getFetchLatencyBound(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                    s.tma_fetch_bw_pct = clampDouble(getFetchBandwidthBound(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                    s.tma_branch_misp_pct = clampDouble(getBranchMispredictionBound(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                    s.tma_mach_clears_pct = clampDouble(getMachineClearsBound(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                    s.tma_heavy_ops_pct = clampDouble(getHeavyOperationsBound(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                    s.tma_light_ops_pct = clampDouble(getLightOperationsBound(beforeSys, afterSys) * 100.0, 0.0, 100.0);
                }
            }
        } else {
            for (int32 idx = 0; idx < 4; ++idx) {
                uint64 cnt = getNumberOfCustomEvents(idx, beforeSys, afterSys);
                s.custom_events_k.push_back(sanitizeDouble(static_cast<double>(cnt) / (dt_s * 1000.0), 0.0));
            }
        }

        s.smi_count = getSMICount(beforeSys, afterSys);
        if (s.smi_count > 1000000ULL) {
            s.smi_count = 0;
        }
        cum_smi_count += s.smi_count;
        s.cum_smi_count = cum_smi_count;

        if (!beforeSock.empty() && !afterSock.empty()) {
            int32 headroom = afterSock[0].getThermalHeadroom();
            if (headroom != PCM_INVALID_THERMAL_HEADROOM && headroom >= -50 && headroom <= 150) {
                s.pkg_thermal_headroom_c = headroom;
                s.pkg_temp_c = static_cast<double>(tj_max_c - headroom);
            }

            if (m->isPackageCStateResidencySupported(2))  s.pc2_pct  = clampDouble(getPackageCStateResidency(2, beforeSock[0], afterSock[0]) * 100.0, 0.0, 100.0);
            if (m->isPackageCStateResidencySupported(3))  s.pc3_pct  = clampDouble(getPackageCStateResidency(3, beforeSock[0], afterSock[0]) * 100.0, 0.0, 100.0);
            if (m->isPackageCStateResidencySupported(6))  s.pc6_pct  = clampDouble(getPackageCStateResidency(6, beforeSock[0], afterSock[0]) * 100.0, 0.0, 100.0);
            if (m->isPackageCStateResidencySupported(7))  s.pc7_pct  = clampDouble(getPackageCStateResidency(7, beforeSock[0], afterSock[0]) * 100.0, 0.0, 100.0);
            if (m->isPackageCStateResidencySupported(8))  s.pc8_pct  = clampDouble(getPackageCStateResidency(8, beforeSock[0], afterSock[0]) * 100.0, 0.0, 100.0);
            if (m->isPackageCStateResidencySupported(10)) s.pc10_pct = clampDouble(getPackageCStateResidency(10, beforeSock[0], afterSock[0]) * 100.0, 0.0, 100.0);

            const int socketCount = static_cast<int>(std::min(beforeSock.size(), afterSock.size()));
            s.sockets.resize(static_cast<size_t>(socketCount));
            for (int sk = 0; sk < socketCount; ++sk) {
                s.sockets[static_cast<size_t>(sk)].id = sk;
                if (hw.has_pkg_power) {
                    double joules = getConsumedJoules(beforeSock[static_cast<size_t>(sk)], afterSock[static_cast<size_t>(sk)]);
                    if (joules >= 0.0) s.sockets[static_cast<size_t>(sk)].pkg_w = joules / dt_s;
                }
                int32 headroom = afterSock[static_cast<size_t>(sk)].getThermalHeadroom();
                if (headroom != PCM_INVALID_THERMAL_HEADROOM && headroom >= -50 && headroom <= 150) {
                    s.sockets[static_cast<size_t>(sk)].pkg_temp_c = static_cast<double>(tj_max_c - headroom);
                }
                if (hw.has_mem_bw) {
                    s.sockets[static_cast<size_t>(sk)].mem_read_gbs =
                        static_cast<double>(getBytesReadFromMC(beforeSock[static_cast<size_t>(sk)], afterSock[static_cast<size_t>(sk)])) / (dt_s * 1e9);
                    s.sockets[static_cast<size_t>(sk)].mem_write_gbs =
                        static_cast<double>(getBytesWrittenToMC(beforeSock[static_cast<size_t>(sk)], afterSock[static_cast<size_t>(sk)])) / (dt_s * 1e9);
                }
            }

            if (m->uncoreFrequencyMetricAvailable()) {
                double uf = getAverageUncoreFrequency(beforeSock[0], afterSock[0]) / 1e9;
                if (std::isfinite(uf) && uf > 0.0 && uf < 10.0) {
                    s.uncore_ghz = uf;
                }
            } else {
                auto ufs = getUncoreFrequency(afterSock[0]);
                if (!ufs.empty() && std::isfinite(ufs[0]) && ufs[0] > 0.0) {
                    double uf = ufs[0] / 1e9;
                    if (uf > 0.0 && uf < 10.0) {
                        s.uncore_ghz = uf;
                    }
                }
            }

            auto uvolts = getUncoreVoltage(afterSock[0]);
            if (!uvolts.empty() && std::isfinite(uvolts[0]) && uvolts[0] > 0.0 && uvolts[0] < 3.0) {
                s.uncore_v = uvolts[0];
            }
            auto uthrottle = getUncoreThrottleCount(beforeSock[0], afterSock[0]);
            if (!uthrottle.empty()) {
                s.uncore_throttle_ms = static_cast<double>(uthrottle[0]);
            }
        }

        // Uncore fallback (0x621) + HWP Request (0x774) + Live & Historical Throttle Flags (0x64F/0x19C/0x1B1)
        if (msr0) {
            try {
                if (s.uncore_ghz < 0.0) {
                    uint64 unc_perf = 0;
                    if (msr0->read(0x621ULL, &unc_perf) == sizeof(uint64)) {
                        uint64 ratio = unc_perf & 0x7FULL;
                        if (ratio >= 4 && ratio <= 65) {
                            s.uncore_ghz = static_cast<double>(ratio) * 0.1;
                        }
                    }
                }

                if (hw.hwp_enabled) {
                    uint64 hwp_req = 0;
                    if (msr0->read(0x774ULL, &hwp_req) == sizeof(uint64)) {
                        s.hwp_req_min = static_cast<int>(hwp_req & 0xFFULL);
                        s.hwp_req_max = static_cast<int>((hwp_req >> 8) & 0xFFULL);
                        s.hwp_req_desired = static_cast<int>((hwp_req >> 16) & 0xFFULL);
                        s.hwp_epp = static_cast<int>((hwp_req >> 24) & 0xFFULL);
                    }
                }

                uint64 limit_reasons = 0;
                uint64 core_therm = 0;
                uint64 pkg_therm = 0;
                bool has_limit = (msr0->read(0x64FULL, &limit_reasons) == sizeof(uint64));
                bool has_ctherm = (msr0->read(0x19CULL, &core_therm) == sizeof(uint64));
                bool has_ptherm = (msr0->read(0x1B1ULL, &pkg_therm) == sizeof(uint64));

                if (has_limit) {
                    s.throttle_raw_hex = formatHex32(limit_reasons);
                }
                s.throttle_thermal =
                    (has_ctherm && ((core_therm & 0x1ULL) != 0)) ||
                    (has_ptherm && ((pkg_therm & 0x1ULL) != 0)) ||
                    (has_limit && (((limit_reasons >> 1) & 0x1ULL) != 0));
                s.throttle_prochot =
                    (has_ctherm && (((core_therm >> 2) & 0x1ULL) != 0)) ||
                    (has_ptherm && (((pkg_therm >> 2) & 0x1ULL) != 0)) ||
                    (has_limit && ((limit_reasons & 0x1ULL) != 0));
                s.throttle_power =
                    (has_limit && (((limit_reasons >> 10) & 0x1ULL) != 0)) ||
                    (has_ptherm && (((pkg_therm >> 10) & 0x1ULL) != 0));
                s.throttle_current =
                    has_limit && (((limit_reasons >> 11) & 0x1ULL) != 0);
                s.throttle_vr_thermal =
                    has_limit && (((limit_reasons >> 5) & 0x1ULL) != 0);

                // Historical / sticky log bits (bits [31:16] of 0x64F and bit 1/3/11 of 0x19C/0x1B1)
                s.throttle_log_thermal =
                    (has_ctherm && (((core_therm >> 1) & 0x1ULL) != 0)) ||
                    (has_ptherm && (((pkg_therm >> 1) & 0x1ULL) != 0)) ||
                    (has_limit && (((limit_reasons >> 17) & 0x1ULL) != 0));
                s.throttle_log_prochot =
                    (has_ctherm && (((core_therm >> 3) & 0x1ULL) != 0)) ||
                    (has_ptherm && (((pkg_therm >> 3) & 0x1ULL) != 0)) ||
                    (has_limit && (((limit_reasons >> 16) & 0x1ULL) != 0));
                s.throttle_log_power =
                    (has_limit && (((limit_reasons >> 26) & 0x1ULL) != 0)) ||
                    (has_ptherm && (((pkg_therm >> 11) & 0x1ULL) != 0));
                s.throttle_log_current =
                    has_limit && (((limit_reasons >> 27) & 0x1ULL) != 0);
                s.throttle_log_vr_thermal =
                    has_limit && (((limit_reasons >> 21) & 0x1ULL) != 0);
            } catch (...) {
            }
        }

        if (hw.has_mem_bw) {
            uint64 r_bytes = getBytesReadFromMC(beforeSys, afterSys);
            uint64 w_bytes = getBytesWrittenToMC(beforeSys, afterSys);
            s.mem_read_gbs = static_cast<double>(r_bytes) / (dt_s * 1e9);
            s.mem_write_gbs = static_cast<double>(w_bytes) / (dt_s * 1e9);
            if (m->memoryIOTrafficMetricAvailable()) {
                s.mem_ia_gbs = static_cast<double>(getIARequestBytesFromMC(beforeSys, afterSys)) / (dt_s * 1e9);
                s.mem_gt_gbs = static_cast<double>(getGTRequestBytesFromMC(beforeSys, afterSys)) / (dt_s * 1e9);
                s.mem_io_gbs = static_cast<double>(getIORequestBytesFromMC(beforeSys, afterSys)) / (dt_s * 1e9);
            }
        }

        double p_freq_sum = 0.0, e_freq_sum = 0.0;
        int p_count = 0, e_count = 0;
        double p_max = 0.0, e_max = 0.0, all_max = 0.0, max_temp = 0.0;

        for (int i = 0; i < num_cores && i < static_cast<int>(afterCore.size()); ++i) {
            if (!m->isCoreOnline(i)) continue;
            CoreSample cs;
            cs.id = i;
            cs.core_id = m->getCoreId(i);
            cs.socket = m->getSocketId(static_cast<uint32>(i));
            if (m->isHybrid()) {
                cs.type = (m->getCoreType(i) == TopologyEntry::Atom) ? "E" : "P";
            } else {
                cs.type = "C";
            }
            cs.freq_ghz = sanitizeDouble(getActiveAverageFrequency(beforeCore[i], afterCore[i]) / 1e9);
            cs.ipc = sanitizeDouble(getIPC(beforeCore[i], afterCore[i]));
            cs.gips = sanitizeDouble(static_cast<double>(getInstructionsRetired(beforeCore[i], afterCore[i])) / (dt_s * 1e9), 0.0);
            if (m->isCoreCStateResidencySupported(0)) {
                cs.util_pct = clampDouble(getCoreCStateResidency(0, beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
            } else {
                cs.util_pct = clampDouble(getExecUsage(beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
            }
            if (m->isCoreCStateResidencySupported(1)) cs.cc1_pct = clampDouble(getCoreCStateResidency(1, beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
            if (m->isCoreCStateResidencySupported(3)) cs.cc3_pct = clampDouble(getCoreCStateResidency(3, beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
            if (m->isCoreCStateResidencySupported(6)) cs.cc6_pct = clampDouble(getCoreCStateResidency(6, beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
            if (m->isCoreCStateResidencySupported(7)) cs.cc7_pct = clampDouble(getCoreCStateResidency(7, beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);

            if (afterCore[i].isPerfStatusVoltageAvailable()) {
                double cv = afterCore[i].getPerfStatusVoltage();
                if (std::isfinite(cv) && cv > 0.0 && cv < 3.0) {
                    cs.vcore_v = cv;
                }
            }
            if (is_default_pmu) {
                if (m->isL2CacheHitRatioAvailable()) {
                    cs.l2_hit_pct = clampDouble(getL2CacheHitRatio(beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
                }
                if (m->isL3CacheHitRatioAvailable()) {
                    cs.l3_hit_pct = clampDouble(getL3CacheHitRatio(beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
                }
                if (hw.has_tma_l1 && hasValidTopdownSlots(m, beforeCore[i], afterCore[i])) {
                    cs.tma_retiring_pct = clampDouble(getRetiring(beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
                    cs.tma_frontend_pct = clampDouble(getFrontendBound(beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
                    cs.tma_backend_pct = clampDouble(getBackendBound(beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
                    cs.tma_bad_spec_pct = clampDouble(getBadSpeculation(beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
                }
            }

            int32 th = afterCore[i].getThermalHeadroom();
            if (th != PCM_INVALID_THERMAL_HEADROOM && th >= -50 && th <= 150) {
                cs.temp_c = static_cast<double>(tj_max_c - th);
            } else {
                cs.temp_c = s.pkg_temp_c;
            }

            if (cs.socket >= 0 && cs.socket < static_cast<int>(s.sockets.size())) {
                auto& snap = s.sockets[static_cast<size_t>(cs.socket)];
                snap.freq_ghz = std::max(snap.freq_ghz, cs.freq_ghz);
            }

            all_max = std::max(all_max, cs.freq_ghz);
            max_temp = std::max(max_temp, cs.temp_c);

            if (cs.type == "P") {
                p_freq_sum += cs.freq_ghz;
                ++p_count;
                p_max = std::max(p_max, cs.freq_ghz);
            } else if (cs.type == "E") {
                e_freq_sum += cs.freq_ghz;
                ++e_count;
                e_max = std::max(e_max, cs.freq_ghz);
            }
            s.cores.push_back(std::move(cs));
        }

        s.freq_max_ghz = all_max;
        s.max_core_temp_c = (max_temp > 0.0) ? max_temp : s.pkg_temp_c;
        if (p_count > 0) {
            s.freq_p_avg_ghz = p_freq_sum / p_count;
            s.freq_p_max_ghz = p_max;
        }
        if (e_count > 0) {
            s.freq_e_avg_ghz = e_freq_sum / e_count;
            s.freq_e_max_ghz = e_max;
        }

        const std::string line = serializeSample(s);
        broadcaster.broadcast(line);
        httpServer.updatePayloads(hello_json, line, buildPrometheusMetrics(s));
        if (use_stdout) {
            std::cout << line << std::flush;
        }
        if (csv_file.is_open()) {
            csv_file << std::fixed << std::setprecision(3)
                     << s.ts_ms << "," << s.elapsed_s << ","
                     << s.pkg_w << "," << s.ia_w << "," << s.gt_w << "," << s.dram_w << "," << s.psys_w << ","
                     << s.freq_all_ghz << "," << s.freq_p_avg_ghz << "," << s.freq_e_avg_ghz << "," << s.freq_max_ghz << ","
                     << s.pkg_temp_c << "," << s.max_core_temp_c << "," << s.util_pct << "," << s.ipc << "," << s.gips << ","
                     << s.mem_read_gbs << "," << s.mem_write_gbs << ","
                     << s.vcore_v << "," << s.hwp_epp << "," << s.l2_hit_pct << "," << s.l3_hit_pct << "," << s.uncore_ghz << ","
                     << s.tma_retiring_pct << "," << s.tma_frontend_pct << "," << s.tma_backend_pct << "," << s.tma_bad_spec_pct << ","
                     << s.smi_count << "\n";
            csv_file.flush();
        }

        beforeSys = std::move(afterSys);
        beforeSock = std::move(afterSock);
        beforeCore = std::move(afterCore);
        prev_tp = now_tp;
        ++sample_idx;
    }

    if (csv_file.is_open()) csv_file.close();
    httpServer.stop();
    broadcaster.closeAll();
    msr0.reset();
    m->cleanup();
    return 0;
}
