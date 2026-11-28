import Foundation
import IOKit
import Darwin
import CoreWLAN
import CMonitor

// MARK: - Snapshot model

struct TempSensor: Identifiable {
    let id: Int
    let name: String
    let celsius: Double
}

struct FanInfo: Identifiable {
    let id: Int
    let rpm: Double
    let minRPM: Double
    let maxRPM: Double
    var ratio: Double { maxRPM > 0 ? rpm / maxRPM : 0 }
}

struct MemoryInfo {
    var used: UInt64 = 0
    var total: UInt64 = 0
    var compressed: UInt64 = 0
    var wired: UInt64 = 0
    var swapUsed: UInt64 = 0
    var pressureLevel: Int32 = 1 // 1 normal, 2 warn, 4 critical
    var ratio: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

struct BatteryInfo {
    var percent: Int = 0
    var cycleCount: Int = 0
    var designCapacity: Int = 0   // mAh
    var maxCapacity: Int = 0      // mAh (raw)
    var temperature: Double = 0   // °C
    var voltage: Double = 0       // V
    var amperage: Double = 0      // A (negative = discharging)
    var isCharging = false
    var externalConnected = false
    var minutesToEmpty: Int?
    var minutesToFull: Int?
    var chargerWatts: Int?
    var chargerName: String?
    var health: Double { designCapacity > 0 ? Double(maxCapacity) / Double(designCapacity) : 0 }
    var watts: Double { voltage * amperage }
}

struct SSDInfo {
    var temperature: Double = 0
    var percentageUsed: Int = 0
    var availableSpare: Int = 0
    var spareThreshold: Int = 0
    var bytesRead: UInt64 = 0
    var bytesWritten: UInt64 = 0
    var powerCycles: UInt64 = 0
    var powerOnHours: UInt64 = 0
    var unsafeShutdowns: UInt64 = 0
    var mediaErrors: UInt64 = 0
    var criticalWarning: Int = 0
}

struct WiFiInfo {
    var rssi = 0          // dBm
    var noise = 0         // dBm
    var txRate = 0.0      // Mbps
    var channel = 0
    var band = ""
    var standard = ""
    var snr: Int { rssi - noise }
}

struct VolumeInfo: Identifiable {
    let id: String
    let name: String
    let total: Int64
    let available: Int64
    var usedRatio: Double { total > 0 ? 1 - Double(available) / Double(total) : 0 }
}

struct Peripheral: Identifiable {
    var id: String { name }
    let name: String
    let percent: Int
}

struct ProcInfo: Identifiable {
    let id: Int32
    let name: String
    let cpu: Double        // % of one core (ps semantics)
    let memory: UInt64     // resident bytes
}

struct Snapshot {
    var cores: [Double] = []
    var efficiencyCoreCount = 0
    var cpuTotal: Double { cores.isEmpty ? 0 : cores.reduce(0, +) / Double(cores.count) }

    var gpu: Double = 0
    var gpuMemory: UInt64 = 0

    var memory = MemoryInfo()

    var sensors: [TempSensor] = []   // only filled when the full list is requested
    var socMax: Double = 0
    var socAvg: Double = 0
    var nandTemp: Double?
    var batteryTemp: Double?

    var fans: [FanInfo] = []
    var systemPower: Double?   // W, whole machine (SMC PSTR)
    var adapterPower: Double?  // W, DC in (SMC PDTR)

    var battery: BatteryInfo?

    var netRx: Double = 0      // bytes/s
    var netTx: Double = 0
    var diskRead: Double = 0
    var diskWrite: Double = 0

    var thermalState: ProcessInfo.ThermalState = .nominal
    var uptime: TimeInterval = 0

    // Panel-only details (filled when `detail` is requested)
    var loadAverage: [Double] = []
    var wifi: WiFiInfo?
    var volumes: [VolumeInfo] = []
    var peripherals: [Peripheral] = []
}

// MARK: - Sampler (call from one serial queue)

final class Sampler {
    private var prevTicks: [(UInt32, UInt32, UInt32, UInt32)] = []
    private var prevNet: [String: (UInt32, UInt32)] = [:]
    private var prevDisk: (UInt64, UInt64)?
    private var prevTime: TimeInterval?
    private var volumeCache: (Date, [VolumeInfo])?
    let efficiencyCores: Int

    /// HID sensor names, indexed like the C side. Reading a PMU sensor costs ~1 ms,
    /// so the menu bar path reads only the main die sensors and NAND.
    private lazy var hidNames: [String] = (0..<Int(cm_hid_sensor_count())).map { i in
        var buf = [CChar](repeating: 0, count: 64)
        _ = cm_hid_sensor_name(Int32(i), &buf, 64)
        return String(cString: buf)
    }
    private lazy var dieIndices: [Int] = {
        let primary = hidNames.indices.filter { hidNames[$0].hasPrefix("PMU tdie") }
        return primary.isEmpty ? hidNames.indices.filter { hidNames[$0].contains("tdie") } : primary
    }()
    private lazy var nandIndices: [Int] = hidNames.indices.filter { hidNames[$0].hasPrefix("NAND") }

    init() {
        efficiencyCores = Sampler.sysctlInt("hw.perflevel1.logicalcpu") ?? 0
        _ = cm_smc_open()
    }

    func sample(detail: Bool = false, allSensors: Bool = false) -> Snapshot {
        var s = Snapshot()
        let now = ProcessInfo.processInfo.systemUptime
        let dt = prevTime.map { now - $0 } ?? 0
        prevTime = now

        s.cores = cpuUsage()
        s.efficiencyCoreCount = efficiencyCores
        (s.gpu, s.gpuMemory) = gpuUsage()
        s.memory = memory()
        readTemperatures(into: &s, all: allSensors)
        readSMC(into: &s)
        s.battery = battery()
        s.batteryTemp = s.battery?.temperature

        let net = networkRate(dt: dt)
        s.netRx = net.0; s.netTx = net.1
        let disk = diskRate(dt: dt)
        s.diskRead = disk.0; s.diskWrite = disk.1

        s.thermalState = ProcessInfo.processInfo.thermalState
        s.uptime = Date().timeIntervalSince(Self.bootDate)

        if detail {
            var load = [Double](repeating: 0, count: 3)
            if getloadavg(&load, 3) == 3 { s.loadAverage = load }
            s.wifi = wifi()
            s.volumes = volumes()
            s.peripherals = peripherals()
        }
        return s
    }

    // MARK: CPU

    private func cpuUsage() -> [Double] {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info else { return [] }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        var cur: [(UInt32, UInt32, UInt32, UInt32)] = []
        for i in 0..<Int(count) {
            let b = Int(CPU_STATE_MAX) * i
            cur.append((UInt32(bitPattern: info[b + Int(CPU_STATE_USER)]),
                        UInt32(bitPattern: info[b + Int(CPU_STATE_SYSTEM)]),
                        UInt32(bitPattern: info[b + Int(CPU_STATE_NICE)]),
                        UInt32(bitPattern: info[b + Int(CPU_STATE_IDLE)])))
        }
        defer { prevTicks = cur }
        guard prevTicks.count == cur.count else { return cur.map { _ in 0 } }
        return zip(cur, prevTicks).map { c, p in
            let busy = Double(c.0 &- p.0) + Double(c.1 &- p.1) + Double(c.2 &- p.2)
            let total = busy + Double(c.3 &- p.3)
            return total > 0 ? busy / total : 0
        }
    }

    // MARK: GPU

    private func gpuUsage() -> (Double, UInt64) {
        var util = 0.0, mem: UInt64 = 0
        forEachService("IOAccelerator") { svc in
            if let stats = Self.property(svc, "PerformanceStatistics") as? [String: Any] {
                util = max(util, ((stats["Device Utilization %"] as? NSNumber)?.doubleValue ?? 0) / 100)
                mem += (stats["In use system memory"] as? NSNumber)?.uint64Value ?? 0
            }
        }
        return (util, mem)
    }

    // MARK: Memory

    private func memory() -> MemoryInfo {
        var m = MemoryInfo()
        m.total = ProcessInfo.processInfo.physicalMemory
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let page = UInt64(pageSize)
        if kr == KERN_SUCCESS {
            // Same definition as Activity Monitor: app memory + wired + compressed.
            let app = UInt64(stats.internal_page_count) - UInt64(stats.purgeable_count)
            m.wired = UInt64(stats.wire_count) * page
            m.compressed = UInt64(stats.compressor_page_count) * page
            m.used = app * page + m.wired + m.compressed
        }
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 { m.swapUsed = swap.xsu_used }
        var level: Int32 = 1
        size = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 { m.pressureLevel = level }
        return m
    }

    // MARK: Temperatures (HID)

    private func readHID(_ i: Int) -> Double? {
        let v = cm_hid_read(Int32(i))
        return v.isNaN ? nil : v
    }

    private func readTemperatures(into s: inout Snapshot, all: Bool) {
        if all {
            let sensors = hidNames.indices.compactMap { i in
                readHID(i).map { TempSensor(id: i, name: hidNames[i], celsius: $0) }
            }
            s.sensors = sensors.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            let dieSet = Set(dieIndices), nandSet = Set(nandIndices)
            let dies = sensors.filter { dieSet.contains($0.id) }.map(\.celsius)
            s.socMax = dies.max() ?? 0
            s.socAvg = dies.isEmpty ? 0 : dies.reduce(0, +) / Double(dies.count)
            s.nandTemp = sensors.filter { nandSet.contains($0.id) }.map(\.celsius).max()
        } else {
            let dies = dieIndices.compactMap(readHID)
            s.socMax = dies.max() ?? 0
            s.socAvg = dies.isEmpty ? 0 : dies.reduce(0, +) / Double(dies.count)
            s.nandTemp = nandIndices.compactMap(readHID).max()
        }
    }

    // MARK: SMC (fans, power)

    private func smc(_ key: String) -> Double? {
        var v = 0.0
        return key.withCString { cm_smc_read_number($0, &v) } ? v : nil
    }

    private func readSMC(into s: inout Snapshot) {
        let fanCount = Int(smc("FNum") ?? 0)
        s.fans = (0..<fanCount).compactMap { i in
            guard let rpm = smc("F\(i)Ac") else { return nil }
            return FanInfo(id: i, rpm: rpm, minRPM: smc("F\(i)Mn") ?? 0, maxRPM: smc("F\(i)Mx") ?? 0)
        }
        s.systemPower = smc("PSTR")
        s.adapterPower = smc("PDTR")
    }

    // MARK: Battery

    private func battery() -> BatteryInfo? {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard svc != 0 else { return nil }
        defer { IOObjectRelease(svc) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let d = props?.takeRetainedValue() as? [String: Any] else { return nil }
        func num(_ k: String) -> NSNumber? { d[k] as? NSNumber }
        var b = BatteryInfo()
        b.percent = num("CurrentCapacity")?.intValue ?? 0
        b.cycleCount = num("CycleCount")?.intValue ?? 0
        b.designCapacity = num("DesignCapacity")?.intValue ?? 0
        b.maxCapacity = num("AppleRawMaxCapacity")?.intValue ?? num("NominalChargeCapacity")?.intValue ?? 0
        b.temperature = (num("Temperature")?.doubleValue ?? 0) / 100
        b.voltage = (num("Voltage")?.doubleValue ?? 0) / 1000
        b.amperage = Double(Int64(truncatingIfNeeded: num("Amperage")?.int64Value ?? 0)) / 1000
        b.isCharging = (d["IsCharging"] as? Bool) ?? false
        b.externalConnected = (d["ExternalConnected"] as? Bool) ?? false
        // 65535 means "still estimating"
        if !b.externalConnected, let m = num("AvgTimeToEmpty")?.intValue, m > 0, m < 65535 { b.minutesToEmpty = m }
        if b.isCharging, let m = num("AvgTimeToFull")?.intValue, m > 0, m < 65535 { b.minutesToFull = m }
        if b.externalConnected, let adapter = d["AdapterDetails"] as? [String: Any] {
            b.chargerWatts = (adapter["Watts"] as? NSNumber)?.intValue
            b.chargerName = (adapter["Name"] as? String) ?? (adapter["Description"] as? String)
        }
        return b
    }

    // MARK: Network (physical en* interfaces)

    private func networkRate(dt: Double) -> (Double, Double) {
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let first = ifap else { return (0, 0) }
        defer { freeifaddrs(ifap) }
        var rx = 0.0, tx = 0.0
        var cur: [String: (UInt32, UInt32)] = [:]
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = p.pointee
            guard let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  let data = ifa.ifa_data?.assumingMemoryBound(to: if_data.self) else { continue }
            let name = String(cString: ifa.ifa_name)
            guard name.hasPrefix("en") else { continue }
            let v = (data.pointee.ifi_ibytes, data.pointee.ifi_obytes)
            cur[name] = v
            if let old = prevNet[name], dt > 0 {
                rx += Double(v.0 &- old.0) / dt   // UInt32 counters: wrap-safe delta
                tx += Double(v.1 &- old.1) / dt
            }
        }
        prevNet = cur
        return (rx, tx)
    }

    private func wifi() -> WiFiInfo? {
        guard let iface = CWWiFiClient.shared().interface(), iface.powerOn() else { return nil }
        let rssi = iface.rssiValue()
        guard rssi != 0 else { return nil }
        var w = WiFiInfo()
        w.rssi = rssi
        w.noise = iface.noiseMeasurement()
        w.txRate = iface.transmitRate()
        if let ch = iface.wlanChannel() {
            w.channel = ch.channelNumber
            // raw values keep this compiling across SDKs: 1=2.4GHz, 2=5GHz, 3=6GHz
            w.band = [1: "2.4GHz", 2: "5GHz", 3: "6GHz"][ch.channelBand.rawValue] ?? ""
        }
        // 4=11n, 5=11ac, 6=11ax, 7=11be
        w.standard = [1: "802.11a", 2: "802.11b", 3: "802.11g", 4: "Wi-Fi 4", 5: "Wi-Fi 5",
                      6: "Wi-Fi 6", 7: "Wi-Fi 7"][iface.activePHYMode().rawValue] ?? ""
        return w
    }

    // MARK: Disk I/O

    private func diskRate(dt: Double) -> (Double, Double) {
        var r: UInt64 = 0, w: UInt64 = 0
        forEachService("IOBlockStorageDriver") { svc in
            if let st = Self.property(svc, "Statistics") as? [String: Any] {
                r += (st["Bytes (Read)"] as? NSNumber)?.uint64Value ?? 0
                w += (st["Bytes (Write)"] as? NSNumber)?.uint64Value ?? 0
            }
        }
        defer { prevDisk = (r, w) }
        guard let old = prevDisk, dt > 0, r >= old.0, w >= old.1 else { return (0, 0) }
        return (Double(r - old.0) / dt, Double(w - old.1) / dt)
    }

    /// Mounted, user-visible volumes. Cached for 10 s; free space doesn't need 1 s resolution.
    private func volumes() -> [VolumeInfo] {
        if let (t, v) = volumeCache, Date().timeIntervalSince(t) < 10 { return v }
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey,
                                      .volumeAvailableCapacityForImportantUsageKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys,
                                                         options: [.skipHiddenVolumes]) ?? []
        let v: [VolumeInfo] = urls.compactMap { url in
            guard let r = try? url.resourceValues(forKeys: Set(keys)),
                  let total = r.volumeTotalCapacity, total > 0 else { return nil }
            return VolumeInfo(id: url.path, name: r.volumeName ?? url.lastPathComponent,
                              total: Int64(total), available: r.volumeAvailableCapacityForImportantUsage ?? 0)
        }
        volumeCache = (Date(), v)
        return v
    }

    /// Bluetooth mice/keyboards/trackpads that report a battery level.
    private func peripherals() -> [Peripheral] {
        var out: [String: Int] = [:]
        forEachService("AppleDeviceManagementHIDEventService") { svc in
            guard let pct = (Self.property(svc, "BatteryPercent") as? NSNumber)?.intValue,
                  let name = Self.property(svc, "Product") as? String else { return }
            out[name] = pct
        }
        return out.map { Peripheral(name: $0.key, percent: $0.value) }.sorted { $0.name < $1.name }
    }

    // MARK: Processes

    /// All processes via /bin/ps. ps is setuid root on macOS, so unlike proc_pid_rusage
    /// it also sees system processes (WindowServer, kernel_task...) without sudo.
    func processes() -> [ProcInfo] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/ps")
        p.arguments = ["-Aceo", "pid=,pcpu=,rss=,comm="]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard let text = String(data: data, encoding: .utf8) else { return [] }
        return text.split(separator: "\n").compactMap { line in
            let f = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard f.count == 4, let pid = Int32(f[0]), let cpu = Double(f[1]), let rss = UInt64(f[2]),
                  f[3] != "ps" else { return nil }
            return ProcInfo(id: pid, name: String(f[3]), cpu: cpu, memory: rss * 1024)
        }
    }

    // MARK: SSD SMART

    func ssd() -> SSDInfo? {
        var raw = cm_nvme_smart()
        guard cm_nvme_read_smart(&raw) else { return nil }
        let unit: UInt64 = 512_000 // NVMe "data unit" = 1000 * 512 bytes
        return SSDInfo(
            temperature: raw.temperature_c,
            percentageUsed: Int(raw.percentage_used),
            availableSpare: Int(raw.available_spare),
            spareThreshold: Int(raw.spare_threshold),
            bytesRead: raw.data_units_read &* unit,
            bytesWritten: raw.data_units_written &* unit,
            powerCycles: raw.power_cycles,
            powerOnHours: raw.power_on_hours,
            unsafeShutdowns: raw.unsafe_shutdowns,
            mediaErrors: raw.media_errors,
            criticalWarning: Int(raw.critical_warning))
    }

    // MARK: Helpers

    private func forEachService(_ cls: String, _ body: (io_service_t) -> Void) {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(cls), &iter) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iter) }
        while true {
            let svc = IOIteratorNext(iter)
            if svc == 0 { break }
            body(svc)
            IOObjectRelease(svc)
        }
    }

    private static func property(_ svc: io_service_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(svc, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    /// Wall-clock boot time (systemUptime drifts from "time since boot" across sleep).
    static let bootDate: Date = {
        var tv = timeval()
        var size = MemoryLayout<timeval>.size
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        guard sysctl(&mib, 2, &tv, &size, nil, 0) == 0 else { return Date() }
        return Date(timeIntervalSince1970: TimeInterval(tv.tv_sec))
    }()

    static func sysctlInt(_ name: String) -> Int? {
        var v: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname(name, &v, &size, nil, 0) == 0 ? Int(v) : nil
    }

    static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }
}
