import SwiftUI

struct PanelView: View {
    @ObservedObject var store: MonitorStore
    @ObservedObject var settings: AppSettings
    @State private var showAllSensors = false
    @State private var showingSettings = false
    @State private var procSort = 0 // 0 = CPU, 1 = memory
    @State private var isVisible = false
    @Environment(\.colorScheme) private var systemScheme

    private var st: PanelState { store.state }
    private var s: Snapshot { store.state.snap }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                if showingSettings {
                    SettingsView(settings: settings).padding(10)
                } else if settings.isClassic {
                    ClassicPanel(st: st, settings: settings, animate: isVisible).padding(10)
                } else {
                    cards.padding(10)
                }
            }
            .frame(height: 600)
            Divider()
            footer
        }
        .frame(width: 360)
        .background {
            if settings.isClassic { BrushedBackground(tint: 0.72) }
        }
        // The metal look is a light material; keep text dark on it even in Dark Mode.
        .environment(\.colorScheme, settings.isClassic ? .light : systemScheme)
        .background(WindowVisibilityReader {
            store.panelVisible = $0
            isVisible = $0
        })
        .onChange(of: showAllSensors) { _, on in store.wantsAllSensors = on }
    }

    private var cards: some View {
        VStack(spacing: 8) {
            if settings.cardStorage { storageCard }
            if settings.cardThermal { thermalCard }
            if settings.cardProcesses { processCard }
            if settings.cardCPU { cpuCard }
            if settings.cardGPU { gpuCard }
            if settings.cardMemory { memoryCard }
            if settings.cardPower { powerCard }
            if settings.cardBattery, let b = s.battery { batteryCard(b) }
            if settings.cardIO { ioCard }
            if settings.cardSystem { systemCard }
            if settings.cardSSD, let d = st.ssd { ssdCard(d) }
        }
    }

    // MARK: Header / footer

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(store.chip).font(.system(size: 13, weight: .semibold))
                Text("\(store.model) · 起動から \(Fmt.duration(s.uptime))")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 5) {
                Circle().fill(s.thermalState.color).frame(width: 7, height: 7)
                Text(s.thermalState.label).font(.system(size: 11))
            }
            .help("macOSが判断している熱の状態。高温になると自動で性能を落とします")
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private var footer: some View {
        HStack {
            Text("v\(AppInfo.version)").font(.system(size: 11)).foregroundStyle(.tertiary)
            Spacer()
            Button {
                settings.theme = settings.isClassic ? "modern" : "classic"
            } label: {
                Image(systemName: "paintpalette")
            }
            .help("デザインを切り替え（モダン / クラシック）")
            Button {
                showingSettings.toggle()
            } label: {
                Label(showingSettings ? "戻る" : "設定", systemImage: showingSettings ? "chevron.left" : "gearshape")
            }
            .keyboardShortcut(",")
            Button("終了") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .controlSize(.small)
        .padding(.horizontal, 14).padding(.vertical, 8)
    }

    // MARK: Cards

    private var storageCard: some View {
        let main = s.volumes.first
        let low = (main?.usedRatio ?? 0) > 0.9
        return Card(title: "ストレージ", symbol: "internaldrive",
                    trailing: main.map { "空き " + Fmt.decimalBytes(UInt64($0.available)) },
                    trailingColor: low ? .orange : .primary) {
            if s.volumes.isEmpty {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
            }
            ForEach(s.volumes) { v in
                let warn = v.usedRatio > 0.9
                VStack(spacing: 4) {
                    Meter(value: v.usedRatio, color: warn ? .orange : .accentColor)
                    Row(label: v.name,
                        value: "使用 \(Fmt.decimalBytes(UInt64(v.total - v.available))) / \(Fmt.decimalBytes(UInt64(v.total)))（\(Int((v.usedRatio * 100).rounded()))%）",
                        color: warn ? .orange : .primary,
                        help: "空き容量は、macOSが必要に応じて消せるキャッシュなども空きとして数えた値です")
                }
            }
        }
    }

    private var thermalCard: some View {
        let accent = heatColor(s.socMax) == .primary ? Color.accentColor : heatColor(s.socMax)
        return Card(title: "温度", symbol: "thermometer.medium",
                    trailing: Fmt.temp(s.socMax), trailingColor: heatColor(s.socMax)) {
            Sparkline(values: st.soc.values, maxValue: 105, minValue: 25, color: accent)
            Row(label: "SoC 最高 / 平均", value: "\(Fmt.temp(s.socMax)) / \(Fmt.temp(s.socAvg))",
                help: "チップ内のダイ温度センサー（PMU tdie）の最大値と平均")
            Row(label: "SSD (NAND)", value: Fmt.temp(s.nandTemp), color: heatColor(s.nandTemp ?? 0))
            Row(label: "バッテリー", value: Fmt.temp(s.batteryTemp), color: heatColor(s.batteryTemp ?? 0))
            ForEach(s.fans) { f in
                let hot = f.ratio > 0.85
                VStack(spacing: 4) {
                    Row(label: s.fans.count > 1 ? "ファン \(f.id + 1)" : "ファン",
                        value: "\(Int(f.rpm)) / \(Int(f.maxRPM)) rpm", color: hot ? .orange : .primary)
                    Meter(value: f.ratio, color: hot ? .orange : .accentColor)
                }
            }
            DisclosureGroup(isExpanded: $showAllSensors) {
                VStack(spacing: 3) {
                    if s.sensors.isEmpty {
                        ProgressView().controlSize(.small)
                    }
                    ForEach(s.sensors) { t in
                        Row(label: t.name, value: String(format: "%.1f°C", t.celsius), color: heatColor(t.celsius))
                    }
                }
                .padding(.top, 4)
            } label: {
                Text("全センサー").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    private var processCard: some View {
        let sorted = procSort == 0
            ? st.processes.sorted { $0.cpu > $1.cpu }
            : st.processes.sorted { $0.memory > $1.memory }
        return Card(title: "プロセス", symbol: "list.bullet.rectangle",
                    trailing: st.processes.isEmpty ? nil : "\(st.processes.count)") {
            Picker("", selection: $procSort) {
                Text("CPU").tag(0)
                Text("メモリ").tag(1)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.small)
            if st.processes.isEmpty {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity)
            }
            ForEach(sorted.prefix(6)) { p in
                ProcessRow(proc: p, value: procSort == 0 ? String(format: "%.1f%%", p.cpu) : Fmt.bytes(p.memory))
            }
            Text(procSort == 0 ? "1コアを使い切ると100%（\(s.cores.count)コアで最大\(s.cores.count * 100)%）"
                               : "実メモリ（RSS）。共有メモリを含むので合計は物理メモリを超えます")
                .font(.system(size: 10)).foregroundStyle(.tertiary)
        }
    }

    private var cpuCard: some View {
        Card(title: "CPU", symbol: "cpu", trailing: Fmt.pct(s.cpuTotal)) {
            Sparkline(values: st.cpu.values, maxValue: 1)
            CoreBars(cores: s.cores, efficiencyCount: s.efficiencyCoreCount)
        }
    }

    private var gpuCard: some View {
        Card(title: "GPU", symbol: "square.stack.3d.up", trailing: Fmt.pct(s.gpu)) {
            Sparkline(values: st.gpu.values, maxValue: 1, color: .purple)
            Row(label: "GPUが使用中のメモリ", value: Fmt.bytes(s.gpuMemory))
        }
    }

    private var memoryCard: some View {
        let m = s.memory
        let pressure: (String, Color) = switch m.pressureLevel {
            case 4: ("危険", .red)
            case 2: ("警告", .orange)
            default: ("正常", .green)
        }
        return Card(title: "メモリ", symbol: "memorychip",
                    trailing: "\(Fmt.bytes(m.used)) / \(Fmt.bytes(m.total))") {
            Meter(value: m.ratio, color: pressure.1 == .green ? .accentColor : pressure.1)
            Row(label: "メモリプレッシャー", value: pressure.0, color: pressure.1,
                help: "macOSがメモリ不足をどれだけ感じているか。使用量より重要な指標")
            Row(label: "圧縮", value: Fmt.bytes(m.compressed))
            Row(label: "確保済み（Wired）", value: Fmt.bytes(m.wired))
            Row(label: "スワップ", value: Fmt.bytes(m.swapUsed), color: m.swapUsed > 2 << 30 ? .orange : .primary,
                help: "メモリが足りずSSDに逃がしている量。多いとSSDへの書き込みが増える")
        }
    }

    private var powerCard: some View {
        Card(title: "電力", symbol: "bolt", trailing: Fmt.watts(s.systemPower)) {
            Sparkline(values: st.power.values, color: .yellow)
            Row(label: "Mac全体の消費", value: Fmt.watts(s.systemPower), help: "SMC PSTR")
            if let a = s.adapterPower, a > 0.5 {
                Row(label: "電源アダプタからの入力", value: Fmt.watts(a), help: "SMC PDTR")
            }
            if let b = s.battery, abs(b.watts) > 0.1 {
                Row(label: b.watts > 0 ? "バッテリーへ充電" : "バッテリーから放電",
                    value: String(format: "%.1f W", abs(b.watts)))
            }
        }
    }

    private func batteryCard(_ b: BatteryInfo) -> some View {
        let state = b.isCharging ? "充電中" : (b.externalConnected ? "電源接続" : "バッテリー駆動")
        return Card(title: "バッテリー", symbol: "battery.75percent", trailing: "\(b.percent)%") {
            Row(label: "状態", value: state)
            if let m = b.minutesToEmpty { Row(label: "残り時間（推定）", value: Fmt.minutes(m)) }
            if let m = b.minutesToFull { Row(label: "満充電まで（推定）", value: Fmt.minutes(m)) }
            if let w = b.chargerWatts {
                Row(label: "充電器", value: "\(w) W" + (b.chargerName.map { "（\($0)）" } ?? ""),
                    help: "接続中の電源アダプタの定格。表示より小さいと充電が遅くなります")
            }
            Row(label: "最大容量（劣化度）", value: String(format: "%.1f%%", b.health * 100),
                color: b.health < 0.8 ? .orange : .primary,
                help: "新品時の設計容量 \(b.designCapacity) mAh に対し、今満充電できるのは \(b.maxCapacity) mAh")
            Row(label: "充放電サイクル", value: "\(b.cycleCount) 回")
            Row(label: "電圧 / 電流", value: String(format: "%.2f V / %+.2f A", b.voltage, b.amperage))
            Row(label: "温度", value: Fmt.temp(b.temperature), color: heatColor(b.temperature))
        }
    }

    private var ioCard: some View {
        Card(title: "ネットワーク・ディスク", symbol: "arrow.up.arrow.down") {
            HStack {
                legend("↓ \(Fmt.rate(s.netRx))", .blue)
                legend("↑ \(Fmt.rate(s.netTx))", .pink)
            }
            DualSparkline(a: st.netRx.values, b: st.netTx.values, colorA: .blue, colorB: .pink)
            HStack {
                legend("読込 \(Fmt.rate(s.diskRead))", .green)
                legend("書込 \(Fmt.rate(s.diskWrite))", .orange)
            }
            .padding(.top, 4)
            DualSparkline(a: st.diskR.values, b: st.diskW.values, colorA: .green, colorB: .orange)
        }
    }

    private var systemCard: some View {
        Card(title: "システム", symbol: "info.circle") {
            if s.loadAverage.count == 3 {
                Row(label: "ロードアベレージ（1/5/15分）",
                    value: s.loadAverage.map { String(format: "%.2f", $0) }.joined(separator: " / "),
                    help: "実行待ちのスレッド数の平均。コア数（\(s.cores.count)）を大きく超えると混雑しています")
            }
            if let w = s.wifi {
                Row(label: "Wi-Fi 信号", value: "\(w.rssi) dBm（\(Self.signalLabel(w.rssi))）",
                    color: w.rssi < -75 ? .orange : .primary,
                    help: "-50 dBm に近いほど強い。-75 dBm を下回ると不安定になりやすい")
                Row(label: "ノイズ / SN比", value: "\(w.noise) dBm / \(w.snr) dB")
                Row(label: "リンク速度", value: "\(Int(w.txRate)) Mbps")
                Row(label: "チャンネル", value: "\(w.channel) · \(w.band) · \(w.standard)")
            }
            if !settings.cardStorage {
                ForEach(s.volumes) { v in
                    VStack(spacing: 4) {
                        Row(label: v.name, value: "空き \(Fmt.decimalBytes(UInt64(v.available))) / \(Fmt.decimalBytes(UInt64(v.total)))",
                            color: v.usedRatio > 0.9 ? .orange : .primary)
                        Meter(value: v.usedRatio, color: v.usedRatio > 0.9 ? .orange : .accentColor)
                    }
                }
            }
            ForEach(s.peripherals) { p in
                Row(label: p.name, value: "\(p.percent)%", color: p.percent <= 15 ? .orange : .primary)
            }
        }
    }

    private func ssdCard(_ d: SSDInfo) -> some View {
        Card(title: "SSD の健康状態", symbol: "internaldrive",
             trailing: "寿命 \(100 - d.percentageUsed)%",
             trailingColor: d.percentageUsed > 80 ? .orange : .primary) {
            Row(label: "総書き込み量", value: Fmt.decimalBytes(d.bytesWritten))
            Row(label: "総読み込み量", value: Fmt.decimalBytes(d.bytesRead))
            Row(label: "予備領域", value: "\(d.availableSpare)%（下限 \(d.spareThreshold)%）",
                color: d.availableSpare <= d.spareThreshold ? .red : .primary)
            Row(label: "通電時間", value: Fmt.hours(d.powerOnHours))
            Row(label: "電源投入回数", value: "\(d.powerCycles) 回")
            Row(label: "不正シャットダウン", value: "\(d.unsafeShutdowns) 回",
                help: "強制終了やバッテリー切れなど、正常に終了しなかった回数")
            Row(label: "メディアエラー", value: "\(d.mediaErrors)", color: d.mediaErrors > 0 ? .red : .primary)
            Row(label: "温度", value: Fmt.temp(d.temperature), color: heatColor(d.temperature))
            if d.criticalWarning != 0 {
                Row(label: "警告フラグ", value: String(format: "0x%02X", d.criticalWarning), color: .red)
            }
        }
    }

    private func legend(_ text: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(.system(size: 12)).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static func signalLabel(_ rssi: Int) -> String {
        switch rssi {
        case (-55)...: return "非常に良い"
        case (-67)...: return "良い"
        case (-75)...: return "普通"
        default: return "弱い"
        }
    }
}

enum AppInfo {
    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}
