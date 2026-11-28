import SwiftUI
import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory) // no Dock icon, even when run unbundled
    }
}

@main
struct MonitorApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var settings: AppSettings
    @StateObject private var store: MonitorStore

    init() {
        let args = CommandLine.arguments
        if args.contains("--dump") { CLI.dump(); exit(0) }
        if args.contains("--bench") { CLI.bench(); exit(0) }
        if let i = args.firstIndex(of: "--render"), i + 1 < args.count { CLI.render(to: args[i + 1]); exit(0) }
        if args.contains("--login-status") { print(SMAppService.mainApp.status.rawValue); exit(0) }
        let s = AppSettings()
        _settings = StateObject(wrappedValue: s)
        _store = StateObject(wrappedValue: MonitorStore(settings: s))
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView(store: store, settings: settings)
        } label: {
            MenuBarLabel(model: store.label)
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuBarLabel: View {
    @ObservedObject var model: MenuLabelModel
    var body: some View {
        if model.text.isEmpty {
            Image(systemName: "gauge.with.dots.needle.50percent")
        } else {
            Text(model.text).monospacedDigit()
        }
    }
}

/// Terminal helpers: `Monitor --dump` prints readings, `--bench` times the sampler.
enum CLI {
    static func dump() {
        let sampler = Sampler()
        _ = sampler.sample()
        Thread.sleep(forTimeInterval: 1)
        let s = sampler.sample(detail: true, allSensors: true)
        print("CPU \(Fmt.pct(s.cpuTotal))  cores:", s.cores.map { Fmt.pct($0) }.joined(separator: " "), "(E=\(s.efficiencyCoreCount))")
        print("GPU \(Fmt.pct(s.gpu))  mem \(Fmt.bytes(s.gpuMemory))")
        let m = s.memory
        print("Mem \(Fmt.bytes(m.used))/\(Fmt.bytes(m.total)) compressed \(Fmt.bytes(m.compressed)) swap \(Fmt.bytes(m.swapUsed)) pressure \(m.pressureLevel)")
        print("Temp SoC max \(Fmt.temp(s.socMax)) avg \(Fmt.temp(s.socAvg)) NAND \(Fmt.temp(s.nandTemp)) battery \(Fmt.temp(s.batteryTemp)) sensors \(s.sensors.count)")
        print("Fans", s.fans.map { "\(Int($0.rpm))/\(Int($0.maxRPM)) rpm" })
        print("Power system \(Fmt.watts(s.systemPower)) adapter \(Fmt.watts(s.adapterPower))")
        if let b = s.battery {
            print("Battery \(b.percent)% health \(String(format: "%.1f", b.health * 100))% cycles \(b.cycleCount) \(String(format: "%.2fV %+.2fA", b.voltage, b.amperage)) charging \(b.isCharging) external \(b.externalConnected) toEmpty \(b.minutesToEmpty.map(String.init) ?? "-") charger \(b.chargerWatts.map { "\($0)W" } ?? "-")")
        }
        print("Net ↓\(Fmt.rate(s.netRx)) ↑\(Fmt.rate(s.netTx))  Disk R \(Fmt.rate(s.diskRead)) W \(Fmt.rate(s.diskWrite))")
        print("Load", s.loadAverage.map { String(format: "%.2f", $0) }, "Thermal \(s.thermalState.label)")
        if let w = s.wifi { print("Wi-Fi \(w.rssi) dBm noise \(w.noise) tx \(Int(w.txRate)) Mbps ch \(w.channel) \(w.band) \(w.standard)") } else { print("Wi-Fi none") }
        for v in s.volumes { print("Volume \(v.name) free \(Fmt.decimalBytes(UInt64(v.available)))/\(Fmt.decimalBytes(UInt64(v.total)))") }
        for p in s.peripherals { print("Peripheral \(p.name) \(p.percent)%") }
        let procs = sampler.processes()
        print("Processes \(procs.count), top CPU:", procs.sorted { $0.cpu > $1.cpu }.prefix(3).map { "\($0.name) \($0.cpu)%" })
        if let d = sampler.ssd() { print("SSD life used \(d.percentageUsed)% written \(Fmt.decimalBytes(d.bytesWritten)) read \(Fmt.decimalBytes(d.bytesRead)) hours \(d.powerOnHours) unsafe \(d.unsafeShutdowns) temp \(Fmt.temp(d.temperature))") }
    }

    /// Renders the classic panel with live readings to a PNG (for checking the design without the UI).
    @MainActor static func render(to path: String) {
        OffscreenRender.active = true
        let sampler = Sampler()
        var st = PanelState()
        for _ in 0..<4 {
            let s = sampler.sample(detail: true)
            st.snap = s
            st.power.append(s.systemPower ?? 0)
            Thread.sleep(forTimeInterval: 0.5)
        }
        st.processes = sampler.processes()
        st.ssd = sampler.ssd()
        // FAKE_RPM=5000 previews the spinning-fan look while the real fan is idle.
        if let rpm = ProcessInfo.processInfo.environment["FAKE_RPM"].flatMap(Double.init) {
            st.snap.fans = [FanInfo(id: 0, rpm: rpm, minRPM: 2317, maxRPM: 6550)]
        }
        let settings = AppSettings()
        let hideProcs = ProcessInfo.processInfo.environment["HIDE_PROCESSES"] != nil
        let view = ClassicPanel(st: st, settings: settings, animate: false, showProcesses: !hideProcs)
            .padding(10)
            .frame(width: 360)
            .background(BrushedBackground(tint: 0.72))
            .environment(\.colorScheme, .light)
        let r = ImageRenderer(content: view)
        r.scale = 2
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            print("render failed"); return
        }
        try? png.write(to: URL(fileURLWithPath: path))
        print("wrote \(path)")
    }

    static func bench() {
        let sampler = Sampler()
        let clock = ContinuousClock()
        _ = sampler.sample()
        print("menu bar sample:", (0..<5).map { _ in clock.measure { _ = sampler.sample() } }.min()!)
        print("panel sample:   ", (0..<3).map { _ in clock.measure { _ = sampler.sample(detail: true) } }.min()!)
        print("all sensors:    ", clock.measure { _ = sampler.sample(detail: true, allSensors: true) })
        print("processes (ps): ", clock.measure { _ = sampler.processes() })
        print("ssd:            ", clock.measure { _ = sampler.ssd() })
    }
}
