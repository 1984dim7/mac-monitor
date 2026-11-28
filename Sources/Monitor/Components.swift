import SwiftUI
import Charts

struct Card<Content: View>: View {
    let title: String
    let symbol: String
    var trailing: String? = nil
    var trailingColor: Color = .primary
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label(title, systemImage: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let trailing {
                    Text(trailing)
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(trailingColor)
                }
            }
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
    }
}

struct Row: View {
    let label: String
    let value: String
    var color: Color = .primary
    var help: String? = nil

    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(color)
        }
        .font(.system(size: 12))
        .help(help ?? "")
    }
}

struct Sparkline: View {
    let values: [Double]
    var maxValue: Double? = nil
    var minValue: Double = 0
    var color: Color = .accentColor
    var height: CGFloat = 34

    var body: some View {
        let top = max(maxValue ?? (values.max() ?? 1), minValue + 0.0001)
        Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                let i = 90 - values.count + i
                AreaMark(x: .value("t", i), yStart: .value("min", minValue), yEnd: .value("v", min(v, top)))
                    .foregroundStyle(color.opacity(0.18))
                LineMark(x: .value("t", i), y: .value("v", min(v, top)))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXScale(domain: 0...89)
        .chartYScale(domain: minValue...top)
        .frame(height: height)
    }
}

/// Two series sharing one scale (e.g. download/upload).
struct DualSparkline: View {
    let a: [Double], b: [Double]
    let colorA: Color, colorB: Color

    var body: some View {
        let top = max((a + b).max() ?? 1, 1024)
        Chart {
            ForEach(Array(a.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("t", 90 - a.count + i), y: .value("v", v), series: .value("s", "a")).foregroundStyle(colorA)
            }
            ForEach(Array(b.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("t", 90 - b.count + i), y: .value("v", v), series: .value("s", "b")).foregroundStyle(colorB)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartXScale(domain: 0...89)
        .chartYScale(domain: 0...top)
        .frame(height: 30)
    }
}

struct Meter: View {
    let value: Double // 0...1
    var color: Color = .accentColor
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule().fill(color).frame(width: max(3, g.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: 6)
    }
}

/// Vertical bars per core; efficiency cores first (Apple Silicon numbering).
struct CoreBars: View {
    let cores: [Double]
    let efficiencyCount: Int

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(Array(cores.enumerated()), id: \.offset) { i, v in
                let isE = i < efficiencyCount
                VStack(spacing: 3) {
                    GeometryReader { g in
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 2).fill(Color.primary.opacity(0.08))
                            RoundedRectangle(cornerRadius: 2)
                                .fill(isE ? Color.teal : Color.accentColor)
                                .frame(height: max(2, g.size.height * v))
                        }
                    }
                    .frame(height: 30)
                    Text(isE ? "E" : "P")
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                .help("cpu\(i) \(isE ? "高効率" : "高性能") \(Fmt.pct(v))")
                if i == efficiencyCount - 1 { Spacer().frame(width: 4) }
            }
        }
    }
}

/// Reports whether the hosting window is actually on screen. MenuBarExtra keeps its
/// window around after closing, so onAppear/onDisappear alone aren't reliable.
struct WindowVisibilityReader: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView {
        let v = TrackingView()
        v.onChange = onChange
        return v
    }
    func updateNSView(_ v: TrackingView, context: Context) { v.onChange = onChange }

    final class TrackingView: NSView {
        var onChange: ((Bool) -> Void)?
        private var tokens: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            tokens.forEach(NotificationCenter.default.removeObserver)
            tokens = []
            guard let w = window else { onChange?(false); return }
            let names: [Notification.Name] = [NSWindow.didChangeOcclusionStateNotification,
                                              NSWindow.didBecomeKeyNotification,
                                              NSWindow.didResignKeyNotification]
            for n in names {
                tokens.append(NotificationCenter.default.addObserver(forName: n, object: w, queue: .main) { [weak self] _ in
                    self?.report()
                })
            }
            tokens.append(NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
                self?.onChange?(false)
            })
            report()
        }

        private func report() {
            guard let w = window else { return }
            onChange?(w.isVisible && w.occlusionState.contains(.visible))
        }

        deinit { tokens.forEach(NotificationCenter.default.removeObserver) }
    }
}

/// App icons for GUI processes, cached by pid.
enum ProcessIcon {
    private static var cache: [Int32: NSImage?] = [:]
    static func image(for pid: Int32) -> NSImage? {
        if let hit = cache[pid] { return hit }
        let img = NSRunningApplication(processIdentifier: pid)?.icon
        if cache.count > 500 { cache.removeAll() }
        cache[pid] = img
        return img
    }
}

struct ProcessRow: View {
    let proc: ProcInfo
    let value: String
    var body: some View {
        HStack(spacing: 6) {
            Group {
                if let img = ProcessIcon.image(for: proc.id) {
                    Image(nsImage: img).resizable()
                } else {
                    Image(systemName: "gearshape").resizable().scaledToFit().padding(2).foregroundStyle(.tertiary)
                }
            }
            .frame(width: 16, height: 16)
            Text(proc.name).lineLimit(1).truncationMode(.middle)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(.system(size: 12))
        .help("PID \(proc.id)")
    }
}
