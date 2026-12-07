// SPDX-License-Identifier: BSD-3-Clause
// PCM Power Gadget - macOS Telemetry Core Engine
// Uses latest Intel PCM APIs over PcmMsrDriver.kext

#include "cpucounters.h"
#include "msr.h"
#include "MacMSRDriver/MSRAccessor.h"

#include <algorithm>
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
    bool has_pkg_power = false;
    bool has_pp0_power = false;
    bool has_pp1_power = false;
    bool has_dram_power = false;
    bool has_mem_bw = false;
    int interval_ms = 1000;
};

struct CoreSample {
    int id = 0;
    int core_id = 0;
    std::string type = "C";
    double freq_ghz = 0.0;
    double util_pct = 0.0;
    double temp_c = 0.0;
    double ipc = 0.0;
};

struct TelemetrySample {
    int64_t ts_ms = 0;
    double elapsed_s = 0.0;
    double dt_s = 0.0;

    double pkg_w = -1.0;
    double ia_w = -1.0;
    double gt_w = -1.0;
    double dram_w = -1.0;
    double cum_pkg_j = 0.0;

    double freq_all_ghz = 0.0;
    double freq_eff_ghz = 0.0;
    double freq_p_avg_ghz = -1.0;
    double freq_p_max_ghz = -1.0;
    double freq_e_avg_ghz = -1.0;
    double freq_e_max_ghz = -1.0;
    double freq_max_ghz = 0.0;

    double pkg_temp_c = 0.0;
    double max_core_temp_c = 0.0;
    int pkg_thermal_headroom_c = 0;

    double util_pct = 0.0;
    double ipc = 0.0;
    double c0_res_pct = 0.0;
    double pc2_pct = -1.0;
    double pc3_pct = -1.0;
    double pc6_pct = -1.0;
    double pc7_pct = -1.0;
    double pc8_pct = -1.0;
    double pc10_pct = -1.0;

    double mem_read_gbs = -1.0;
    double mem_write_gbs = -1.0;

    std::vector<CoreSample> cores;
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
       << ",\"has_pkg_power\":" << (hw.has_pkg_power ? "true" : "false")
       << ",\"has_pp0_power\":" << (hw.has_pp0_power ? "true" : "false")
       << ",\"has_pp1_power\":" << (hw.has_pp1_power ? "true" : "false")
       << ",\"has_dram_power\":" << (hw.has_dram_power ? "true" : "false")
       << ",\"has_mem_bw\":" << (hw.has_mem_bw ? "true" : "false")
       << ",\"interval_ms\":" << hw.interval_ms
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
       << ",\"cum_pkg_j\":" << sanitizeDouble(s.cum_pkg_j)
       << ",\"freq_all_ghz\":" << sanitizeDouble(s.freq_all_ghz)
       << ",\"freq_eff_ghz\":" << sanitizeDouble(s.freq_eff_ghz)
       << ",\"freq_p_avg_ghz\":" << sanitizeDouble(s.freq_p_avg_ghz, -1.0)
       << ",\"freq_p_max_ghz\":" << sanitizeDouble(s.freq_p_max_ghz, -1.0)
       << ",\"freq_e_avg_ghz\":" << sanitizeDouble(s.freq_e_avg_ghz, -1.0)
       << ",\"freq_e_max_ghz\":" << sanitizeDouble(s.freq_e_max_ghz, -1.0)
       << ",\"freq_max_ghz\":" << sanitizeDouble(s.freq_max_ghz)
       << ",\"pkg_temp_c\":" << sanitizeDouble(s.pkg_temp_c)
       << ",\"max_core_temp_c\":" << sanitizeDouble(s.max_core_temp_c)
       << ",\"pkg_thermal_headroom_c\":" << s.pkg_thermal_headroom_c
       << ",\"util_pct\":" << sanitizeDouble(s.util_pct)
       << ",\"ipc\":" << sanitizeDouble(s.ipc)
       << ",\"c0_res_pct\":" << sanitizeDouble(s.c0_res_pct)
       << ",\"pc2_pct\":" << sanitizeDouble(s.pc2_pct, -1.0)
       << ",\"pc3_pct\":" << sanitizeDouble(s.pc3_pct, -1.0)
       << ",\"pc6_pct\":" << sanitizeDouble(s.pc6_pct, -1.0)
       << ",\"pc7_pct\":" << sanitizeDouble(s.pc7_pct, -1.0)
       << ",\"pc8_pct\":" << sanitizeDouble(s.pc8_pct, -1.0)
       << ",\"pc10_pct\":" << sanitizeDouble(s.pc10_pct, -1.0)
       << ",\"mem_read_gbs\":" << sanitizeDouble(s.mem_read_gbs, -1.0)
       << ",\"mem_write_gbs\":" << sanitizeDouble(s.mem_write_gbs, -1.0)
       << ",\"cores\":[";

    for (size_t i = 0; i < s.cores.size(); ++i) {
        const auto& c = s.cores[i];
        if (i > 0) ss << ",";
        ss << "{\"id\":" << c.id
           << ",\"core_id\":" << c.core_id
           << ",\"type\":\"" << jsonEscape(c.type) << "\""
           << ",\"freq_ghz\":" << sanitizeDouble(c.freq_ghz)
           << ",\"util_pct\":" << sanitizeDouble(c.util_pct)
           << ",\"temp_c\":" << sanitizeDouble(c.temp_c)
           << ",\"ipc\":" << sanitizeDouble(c.ipc)
           << "}";
    }
    ss << "]}\n";
    return ss.str();
}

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
        while (offset < data.size()) {
            ssize_t n = ::send(fd, data.data() + offset, data.size() - offset, 0);
            if (n > 0) {
                offset += static_cast<size_t>(n);
            } else if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
                // Client is slow; drop message if partial or disconnect if stuck
                return offset == 0;
            } else {
                return false;
            }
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
    sample.cores.push_back(CoreSample{0, 0, hybrid ? "P" : "C", nominal_ghz, 0.0, 0.0, 0.0});

    std::cout << serializeHello(hw);
    std::cout << serializeSample(sample);
    std::cout.flush();
    return 0;
}

void printUsage(const char* prog)
{
    std::cout << "Usage: " << prog << " [options]\n"
              << "  --interval <ms>   Sampling interval in ms (100..10000, default 1000)\n"
              << "  --socket <path>   Broadcast NDJSON stream over Unix domain socket\n"
              << "  --stdout          Print NDJSON stream to stdout (default if no --socket)\n"
              << "  --daemon          Detach and run in background (no TTY/nohup required)\n"
              << "  --pidfile <path>  Write daemon PID to path\n"
              << "  --logfile <path>  Redirect daemon stdout/stderr to log file\n"
              << "  --csv <path>      Write PowerLog-compatible CSV to path\n"
              << "  --count <N>       Stop after N samples\n"
              << "  --check-driver    Exit 0 if PcmMsrDriver.kext is loaded, 1 otherwise\n"
              << "  --self-test       Verify CPUID and JSON output without driver/root\n";
}

bool daemonizeProcess(const std::string& pidfile, const std::string& logfile)
{
    pid_t pid = ::fork();
    if (pid < 0) {
        std::cerr << "fork() failed: " << strerror(errno) << "\n";
        return false;
    }
    if (pid > 0) {
        // Parent exits immediately so osascript / shell returns cleanly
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

} // namespace

int main(int argc, char* argv[])
{
    int interval_ms = 1000;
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

    PCM::ErrorCode status = m->program(PCM::DEFAULT_EVENTS, nullptr, true);
    if (status == PCM::PMUBusy) {
        m->resetPMU();
        status = m->program(PCM::DEFAULT_EVENTS, nullptr, true);
    }
    if (status != PCM::Success) {
        std::cerr << "{\"type\":\"error\",\"message\":\"PCM::program failed with error code " << static_cast<int>(status) << "\"}\n";
        m->cleanup();
        return 1;
    }

    // Detect real CPUID family/model + TjMax + PL1/PL2
    PCM_CPUID_INFO info1{};
    pcm_cpuid(1, info1);
    const int cpuid_family = static_cast<int>(((info1.reg.eax >> 8) & 0xFU) + ((info1.reg.eax >> 20) & 0xFFU));
    const int cpuid_model = static_cast<int>(((info1.reg.eax >> 4) & 0xFU) | (((info1.reg.eax >> 16) & 0xFU) << 4));

    int tj_max_c = 100;
    double pl1_w = -1.0;
    double pl2_w = -1.0;
    try {
        MsrHandle msr0(0);
        uint64 temp_target = 0;
        if (msr0.read(0x1A2ULL, &temp_target) == sizeof(uint64)) {
            int parsed = static_cast<int>((temp_target >> 16) & 0xFFULL);
            if (parsed >= 50 && parsed <= 130) {
                tj_max_c = parsed;
            }
        }
        uint64 rapl_unit = 0;
        uint64 pkg_limit = 0;
        if (msr0.read(MSR_RAPL_POWER_UNIT, &rapl_unit) == sizeof(uint64) &&
            msr0.read(0x610ULL, &pkg_limit) == sizeof(uint64)) {
            uint64 pwr_exp = rapl_unit & 0xFULL;
            double pwr_unit = 1.0 / static_cast<double>(1ULL << pwr_exp);
            if ((pkg_limit >> 15) & 1ULL) {
                pl1_w = static_cast<double>(pkg_limit & 0x7FFFULL) * pwr_unit;
            }
            if ((pkg_limit >> 47) & 1ULL) {
                pl2_w = static_cast<double>((pkg_limit >> 32) & 0x7FFFULL) * pwr_unit;
            }
        }
    } catch (...) {
    }

    const int num_cores = static_cast<int>(m->getNumCores());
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
    hw.has_pkg_power = m->packageEnergyMetricsAvailable();
    hw.has_pp0_power = m->ppEnergyMetricsAvailable();
    hw.has_pp1_power = m->ppEnergyMetricsAvailable();
    hw.has_dram_power = m->dramEnergyMetricsAvailable();
    hw.has_mem_bw = m->hasClientMCCounters();
    hw.interval_ms = interval_ms;

    const std::string hello_json = serializeHello(hw);
    broadcaster.setHello(hello_json);
    if (use_stdout) {
        std::cout << hello_json << std::flush;
    }

    std::ofstream csv_file;
    if (!csv_path.empty()) {
        csv_file.open(csv_path, std::ios::out | std::ios::trunc);
        if (csv_file.is_open()) {
            csv_file << "TimestampMs,Elapsed(s),PackagePower(W),IAPower(W),GTPower(W),DRAMPower(W),"
                     << "AllCoreFreq(GHz),PCoreAvg(GHz),ECoreAvg(GHz),MaxFreq(GHz),"
                     << "PackageTemp(C),MaxCoreTemp(C),Utilization(%),IPC,MemRead(GB/s),MemWrite(GB/s)\n";
        }
    }

    SystemCounterState beforeSys, afterSys;
    std::vector<SocketCounterState> beforeSock, afterSock;
    std::vector<CoreCounterState> beforeCore, afterCore;

    m->getAllCounterStates(beforeSys, beforeSock, beforeCore);
    auto start_tp = std::chrono::steady_clock::now();
    auto prev_tp = start_tp;

    double cum_pkg_j = 0.0;
    int64_t sample_idx = 0;

    while (g_running && (max_count < 0 || sample_idx < max_count)) {
        // Sleep in 50ms slices while accepting new socket clients promptly
        int remaining = interval_ms;
        while (remaining > 0 && g_running) {
            int chunk = std::min(50, remaining);
            std::this_thread::sleep_for(std::chrono::milliseconds(chunk));
            remaining -= chunk;
            broadcaster.acceptNewClients();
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

        s.freq_all_ghz = sanitizeDouble(getActiveAverageFrequency(beforeSys, afterSys) / 1e9);
        s.freq_eff_ghz = sanitizeDouble(getAverageFrequency(beforeSys, afterSys) / 1e9);
        s.ipc = sanitizeDouble(getIPC(beforeSys, afterSys));

        if (m->isCoreCStateResidencySupported(0)) {
            s.c0_res_pct = clampDouble(getCoreCStateResidency(0, beforeSys, afterSys) * 100.0, 0.0, 100.0);
            s.util_pct = s.c0_res_pct;
        } else {
            s.util_pct = clampDouble(getExecUsage(beforeSys, afterSys) * 100.0, 0.0, 100.0);
            s.c0_res_pct = s.util_pct;
        }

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
        }

        if (hw.has_mem_bw) {
            uint64 r_bytes = getBytesReadFromMC(beforeSys, afterSys);
            uint64 w_bytes = getBytesWrittenToMC(beforeSys, afterSys);
            s.mem_read_gbs = static_cast<double>(r_bytes) / (dt_s * 1e9);
            s.mem_write_gbs = static_cast<double>(w_bytes) / (dt_s * 1e9);
        }

        double p_freq_sum = 0.0, e_freq_sum = 0.0;
        int p_count = 0, e_count = 0;
        double p_max = 0.0, e_max = 0.0, all_max = 0.0, max_temp = 0.0;

        for (int i = 0; i < num_cores && i < static_cast<int>(afterCore.size()); ++i) {
            if (!m->isCoreOnline(i)) continue;
            CoreSample cs;
            cs.id = i;
            cs.core_id = m->getCoreId(i);
            if (m->isHybrid()) {
                cs.type = (m->getCoreType(i) == TopologyEntry::Atom) ? "E" : "P";
            } else {
                cs.type = "C";
            }
            cs.freq_ghz = sanitizeDouble(getActiveAverageFrequency(beforeCore[i], afterCore[i]) / 1e9);
            cs.ipc = sanitizeDouble(getIPC(beforeCore[i], afterCore[i]));
            if (m->isCoreCStateResidencySupported(0)) {
                cs.util_pct = clampDouble(getCoreCStateResidency(0, beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
            } else {
                cs.util_pct = clampDouble(getExecUsage(beforeCore[i], afterCore[i]) * 100.0, 0.0, 100.0);
            }

            int32 th = afterCore[i].getThermalHeadroom();
            if (th != PCM_INVALID_THERMAL_HEADROOM && th >= -50 && th <= 150) {
                cs.temp_c = static_cast<double>(tj_max_c - th);
            } else {
                cs.temp_c = s.pkg_temp_c;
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
        if (use_stdout) {
            std::cout << line << std::flush;
        }
        if (csv_file.is_open()) {
            csv_file << std::fixed << std::setprecision(3)
                     << s.ts_ms << "," << s.elapsed_s << ","
                     << s.pkg_w << "," << s.ia_w << "," << s.gt_w << "," << s.dram_w << ","
                     << s.freq_all_ghz << "," << s.freq_p_avg_ghz << "," << s.freq_e_avg_ghz << "," << s.freq_max_ghz << ","
                     << s.pkg_temp_c << "," << s.max_core_temp_c << "," << s.util_pct << "," << s.ipc << ","
                     << s.mem_read_gbs << "," << s.mem_write_gbs << "\n";
            csv_file.flush();
        }

        beforeSys = std::move(afterSys);
        beforeSock = std::move(afterSock);
        beforeCore = std::move(afterCore);
        prev_tp = now_tp;
        ++sample_idx;
    }

    if (csv_file.is_open()) csv_file.close();
    broadcaster.closeAll();
    m->cleanup();
    return 0;
}
