import Foundation
import Combine

/// Fixed-length rolling series for sparklines.
struct Series {
    static let capacity = 90
    private(set) var values: [Double] = []
    mutating func append(_ v: Double) {
        values.append(v)
        if values.count > Self.capacity { values.removeFirst(values.count - Self.capacity) }
    }
}

/// Everything the panel draws. Published only while the panel is on screen,
/// so a closed panel costs no SwiftUI/Charts work.
struct PanelState {
    var snap = Snapshot()
    var ssd: SSDInfo?
    var processes: [ProcInfo] = []
    var cpu = Series(), gpu = Series(), soc = Series(), power = Series()
    var netRx = Series(), netTx = Series(), diskR = Series(), diskW = Series()
}

/// The menu bar text lives in its own object so the label doesn't re-render with the panel.
final class MenuLabelModel: ObservableObject {
    @Published var text = ""
}

final class MonitorStore: ObservableObject {
    @Published private(set) var state = PanelState()
    let label = MenuLabelModel()
    let settings: AppSettings
    let alerts = Alerts()

    let chip = Sampler.sysctlString("machdep.cpu.brand_string") ?? "Mac"
    let model = Sampler.sysctlString("hw.model") ?? ""

    /// Set by the panel's window observer.
    var panelVisible = false {
        didSet {
            guard panelVisible != oldValue else { return }
            if panelVisible { lastProcs = .distantPast; state = latest; tick() }
        }
    }
    /// Reading all ~45 HID sensors costs ~50 ms, so only while the list is expanded.
    var wantsAllSensors = false { didSet { if wantsAllSensors && !oldValue { tick() } } }

    private var latest = PanelState()
    private let queue = DispatchQueue(label: "monitor.sampler", qos: .utility)
    private var sampler: Sampler!
    private var timer: Timer?
    private var timerInterval: Double = 0
    private var lastSSD = Date.distantPast
    private var lastProcs = Date.distantPast   // ps costs ~80 ms, so at most every 5 s
    private var settingsSink: AnyCancellable?

    init(settings: AppSettings) {
        self.settings = settings
        queue.sync { sampler = Sampler() }
        tick()
        restartTimerIfNeeded()
        // objectWillChange fires before the value changes; read it on the next turn.
        settingsSink = settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                guard let self else { return }
                self.restartTimerIfNeeded()
                self.label.text = self.menuText(self.latest.snap)
            }
    }

    private func restartTimerIfNeeded() {
        let interval = max(1, settings.interval)
        guard interval != timerInterval else { return }
        timerInterval = interval
        timer?.invalidate()
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = interval * 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let wantSSD = Date().timeIntervalSince(lastSSD) > 60
        if wantSSD { lastSSD = Date() }
        let visible = panelVisible
        let allSensors = visible && wantsAllSensors
        let wantProcs = visible && settings.cardProcesses && Date().timeIntervalSince(lastProcs) >= 5
        if wantProcs { lastProcs = Date() }
        queue.async { [weak self] in
            guard let self else { return }
            let s = self.sampler.sample(detail: visible, allSensors: allSensors)
            let d = wantSSD ? self.sampler.ssd() : nil
            let procs = wantProcs ? self.sampler.processes() : nil
            DispatchQueue.main.async { self.apply(s, ssd: d, processes: procs) }
        }
    }

    private func apply(_ s: Snapshot, ssd: SSDInfo?, processes: [ProcInfo]?) {
        var st = latest
        var s = s
        // Keep panel-only details from the last detailed sample when this one skipped them.
        if s.loadAverage.isEmpty {
            s.loadAverage = st.snap.loadAverage; s.wifi = st.snap.wifi
            s.volumes = st.snap.volumes; s.peripherals = st.snap.peripherals
        }
        st.snap = s
        if let ssd { st.ssd = ssd }
        if let processes { st.processes = processes }
        st.cpu.append(s.cpuTotal)
        st.gpu.append(s.gpu)
        st.soc.append(s.socMax)
        st.power.append(s.systemPower ?? 0)
        st.netRx.append(s.netRx)
        st.netTx.append(s.netTx)
        st.diskR.append(s.diskRead)
        st.diskW.append(s.diskWrite)
        latest = st
        if panelVisible { state = st }

        let text = menuText(s)
        if text != label.text { label.text = text }

        alerts.evaluate(s, ssd: ssd, settings: settings) { [weak self] done in
            self?.queue.async {
                let top = self?.sampler.processes().max { $0.cpu < $1.cpu }
                DispatchQueue.main.async { done(top) }
            }
        }
    }

    /// Menu bar text. Numbers are padded with figure spaces so the item doesn't jitter.
    func menuText(_ s: Snapshot) -> String {
        var parts: [String] = []
        if settings.mbCPU { parts.append("CPU " + Fmt.padded(Int((s.cpuTotal * 100).rounded()), width: 3) + "%") }
        if settings.mbTemp { parts.append(Fmt.padded(Int(s.socMax.rounded()), width: 2) + "°") }
        if settings.mbMemory { parts.append("MEM " + Fmt.padded(Int((s.memory.ratio * 100).rounded()), width: 2) + "%") }
        if settings.mbPower, let w = s.systemPower { parts.append(Fmt.padded(Int(w.rounded()), width: 2) + "W") }
        if settings.mbNetwork { parts.append("↓" + Fmt.shortRate(s.netRx) + " ↑" + Fmt.shortRate(s.netTx)) }
        if settings.mbFan, let f = s.fans.first { parts.append(Fmt.padded(Int(f.rpm), width: 4) + "rpm") }
        return parts.joined(separator: "  ")
    }
}
