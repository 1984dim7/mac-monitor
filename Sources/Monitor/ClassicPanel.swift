import SwiftUI

/// The skeuomorphic panel: thermometers, a spinning fan, analog dials, LED bars and LCD readouts.
struct ClassicPanel: View {
    let st: PanelState
    @ObservedObject var settings: AppSettings
    var animate: Bool
    /// Off for README screenshots, which shouldn't show the author's running apps.
    var showProcesses = true

    private var s: Snapshot { st.snap }

    var body: some View {
        VStack(spacing: 10) {
            if settings.cardStorage { storagePlate }
            if settings.cardThermal { thermalPlate }
            if !gauges.isEmpty { gaugePlate }
            if settings.cardCPU, !s.cores.isEmpty { coresPlate }
            if settings.cardBattery, let b = s.battery { batteryPlate(b) }
            if settings.cardProcesses, showProcesses { processPlate }
            if settings.cardSystem { systemPlate }
            if settings.cardSSD, let d = st.ssd { ssdPlate(d) }
        }
    }

    // MARK: Thermal

    // MARK: Storage

    private var storagePlate: some View {
        Plate(title: "ストレージ残量", subtitle: "STORAGE") {
            if s.volumes.isEmpty {
                LCDScreen(rows: [("読み込み中", "…")])
            }
            ForEach(s.volumes) { v in
                VStack(spacing: 6) {
                    Recess {
                        HStack(spacing: 8) {
                            Text("E").foregroundStyle(Retro.ledRed.opacity(0.8))
                            LEDBar(value: 1 - v.usedRatio)
                            Text("F").foregroundStyle(Retro.ledGreen.opacity(0.8))
                        }
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 9).padding(.vertical, 7)
                    }
                    LCDScreen(rows: [
                        (v.name, "空き " + Fmt.decimalBytes(UInt64(v.available))),
                        ("使用 / 合計", "\(Fmt.decimalBytes(UInt64(v.total - v.available))) / \(Fmt.decimalBytes(UInt64(v.total)))"),
                    ], color: v.usedRatio > 0.9 ? Retro.amber : Retro.lcd)
                }
            }
        }
    }

    private var thermalPlate: some View {
        Plate(title: "温度・冷却", subtitle: "THERMAL") {
            HStack(alignment: .center, spacing: 8) {
                HStack(spacing: 4) {
                    Thermometer(celsius: s.socMax > 0 ? s.socMax : nil, label: "SoC")
                    Thermometer(celsius: s.nandTemp, label: "SSD")
                    Thermometer(celsius: s.batteryTemp, label: "電池")
                }
                VStack(spacing: 6) {
                    if let f = s.fans.first {
                        SpinningFan(rpm: f.rpm, maxRPM: f.maxRPM, animate: animate, size: 120)
                        Engraved(text: "ファン", size: 9)
                        LCDReadout(text: f.rpm < 1 ? "停止中" : "\(Int(f.rpm)) RPM", size: 10,
                                   color: f.ratio > 0.85 ? Retro.amber : Retro.lcd)
                    } else {
                        Engraved(text: "ファンなし", size: 10)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Gauges

    private var gauges: [AnyView] {
        var g: [AnyView] = []
        if settings.cardCPU {
            g.append(AnyView(AnalogGauge(value: s.cpuTotal, unit: "CPU %", ticks: ["0", "25", "50", "75", "100"],
                                         readout: Fmt.pct(s.cpuTotal), glide: settings.interval)))
        }
        if settings.cardGPU {
            g.append(AnyView(AnalogGauge(value: s.gpu, unit: "GPU %", ticks: ["0", "25", "50", "75", "100"],
                                         readout: Fmt.pct(s.gpu), glide: settings.interval)))
        }
        if settings.cardMemory {
            let gb = Double(s.memory.total) / Double(1 << 30)
            let ticks = (0...4).map { String(Int((gb * Double($0) / 4).rounded())) }
            g.append(AnyView(AnalogGauge(value: s.memory.ratio, unit: "MEM GB", ticks: ticks, redFrom: 0.85,
                                         readout: String(format: "%.1f GB", Double(s.memory.used) / Double(1 << 30)), glide: settings.interval)))
        }
        if settings.cardPower, let w = s.systemPower {
            let peak = max(st.power.values.max() ?? 0, s.adapterPower ?? 0, w, 30)
            let scale = [20.0, 40, 60, 100, 140, 200, 300].first { $0 >= peak } ?? 300
            let ticks = (0...4).map { String(Int(scale * Double($0) / 4)) }
            g.append(AnyView(AnalogGauge(value: w / scale, unit: "WATT", ticks: ticks, redFrom: 0.85,
                                         readout: String(format: "%.1f W", w), glide: settings.interval)))
        }
        if settings.cardIO {
            g.append(AnyView(AnalogGauge(value: Self.logScale(s.netRx), second: Self.logScale(s.netTx),
                                         unit: "NET ↓赤 ↑黒", ticks: ["1K", "100K", "10M", "1G"], redFrom: 0.97,
                                         readout: "↓\(Fmt.shortRate(s.netRx)) ↑\(Fmt.shortRate(s.netTx))", glide: settings.interval)))
            g.append(AnyView(AnalogGauge(value: Self.logScale(s.diskRead), second: Self.logScale(s.diskWrite),
                                         unit: "DISK 読赤 書黒", ticks: ["1K", "100K", "10M", "1G"], redFrom: 0.97,
                                         readout: "R\(Fmt.shortRate(s.diskRead)) W\(Fmt.shortRate(s.diskWrite))", glide: settings.interval)))
        }
        return g
    }

    /// 1 KB/s → 0, 1 GB/s → 1, logarithmic.
    static func logScale(_ bytesPerSecond: Double) -> Double {
        min(max(log10(max(bytesPerSecond, 1000) / 1000) / 6, 0), 1)
    }

    private var gaugePlate: some View {
        let g = gauges
        return Plate(title: "メーター", subtitle: "METERS") {
            VStack(spacing: 12) {
                ForEach(Array(stride(from: 0, to: g.count, by: 2)), id: \.self) { i in
                    HStack(spacing: 12) {
                        g[i]
                        if i + 1 < g.count { g[i + 1] } else { Spacer().frame(width: 148) }
                    }
                }
            }
        }
    }

    // MARK: Cores

    private var coresPlate: some View {
        Plate(title: "コア別使用率", subtitle: "CORES") {
            Recess {
                HStack(alignment: .bottom, spacing: 5) {
                    ForEach(Array(s.cores.enumerated()), id: \.offset) { i, v in
                        let isE = i < s.efficiencyCoreCount
                        VStack(spacing: 4) {
                            LEDColumn(value: v).frame(width: 16)
                            Text(isE ? "E" : "P")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .foregroundStyle(Retro.lcd.opacity(0.55))
                        }
                        if i == s.efficiencyCoreCount - 1 {
                            Rectangle().fill(Retro.lcd.opacity(0.15)).frame(width: 1, height: 54)
                        }
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 9)
                .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Battery

    private func batteryPlate(_ b: BatteryInfo) -> some View {
        let state = b.isCharging ? "充電中" : (b.externalConnected ? "電源接続" : "バッテリー")
        var rows: [(String, String)] = [("残量", "\(b.percent)%"), ("状態", state),
                                        ("劣化度", String(format: "%.1f%%", b.health * 100)), ("サイクル", "\(b.cycleCount)")]
        if let m = b.minutesToEmpty { rows.append(("残り", Fmt.minutes(m))) }
        if let w = b.chargerWatts { rows.append(("充電器", "\(w)W")) }
        return Plate(title: "バッテリー", subtitle: "BATTERY") {
            HStack(spacing: 12) {
                RetroBattery(percent: b.percent, charging: b.isCharging)
                LCDScreen(rows: rows)
            }
        }
    }

    // MARK: LCD plates

    private var processPlate: some View {
        let top = st.processes.sorted { $0.cpu > $1.cpu }.prefix(5)
        let rows: [(String, String)] = top.isEmpty ? [("読み込み中", "…")]
            : top.map { (String($0.name.prefix(24)), String(format: "%5.1f%%", $0.cpu)) }
        return Plate(title: "プロセス", subtitle: "TOP CPU") {
            LCDScreen(rows: rows, color: Retro.amber)
        }
    }

    private var systemPlate: some View {
        var rows: [(String, String)] = [("起動から", Fmt.duration(s.uptime)), ("熱の状態", s.thermalState.label)]
        if s.loadAverage.count == 3 {
            rows.append(("ロード", s.loadAverage.map { String(format: "%.2f", $0) }.joined(separator: " ")))
        }
        if let w = s.wifi {
            rows.append(("Wi-Fi", "\(w.rssi)dBm \(Int(w.txRate))Mbps"))
            rows.append(("チャンネル", "\(w.channel) \(w.band)"))
        }
        for v in s.volumes { rows.append((v.name, "空き " + Fmt.decimalBytes(UInt64(v.available)))) }
        for p in s.peripherals { rows.append((p.name, "\(p.percent)%")) }
        return Plate(title: "システム", subtitle: "SYSTEM") { LCDScreen(rows: rows) }
    }

    private func ssdPlate(_ d: SSDInfo) -> some View {
        Plate(title: "SSD の健康状態", subtitle: "S.M.A.R.T.") {
            LCDScreen(rows: [
                ("寿命", "\(100 - d.percentageUsed)%"),
                ("総書き込み", Fmt.decimalBytes(d.bytesWritten)),
                ("通電時間", "\(d.powerOnHours)h"),
                ("不正終了", "\(d.unsafeShutdowns)回"),
                ("メディアエラー", "\(d.mediaErrors)"),
                ("温度", Fmt.temp(d.temperature)),
            ])
        }
    }
}
