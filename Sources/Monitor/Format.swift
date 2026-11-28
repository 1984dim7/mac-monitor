import Foundation
import SwiftUI

enum Fmt {
    static func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
    static func temp(_ v: Double?) -> String { v.map { String(format: "%.0f°C", $0) } ?? "—" }
    static func watts(_ v: Double?) -> String { v.map { String(format: "%.1f W", $0) } ?? "—" }

    static func bytes(_ v: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: v), countStyle: .memory)
    }
    static func decimalBytes(_ v: UInt64) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(clamping: v), countStyle: .decimal)
    }
    static func rate(_ v: Double) -> String {
        switch v {
        case ..<1_000_000: return String(format: "%.1f KB/s", v / 1_000)
        case ..<1_000_000_000: return String(format: "%.1f MB/s", v / 1_000_000)
        default: return String(format: "%.2f GB/s", v / 1_000_000_000)
        }
    }
    static func duration(_ t: TimeInterval) -> String {
        let m = Int(t) / 60, h = m / 60, d = h / 24
        if d > 0 { return "\(d)日 \(h % 24)時間" }
        if h > 0 { return "\(h)時間 \(m % 60)分" }
        return "\(m)分"
    }
    /// Left-pads with figure spaces (same width as digits) to keep menu bar width stable.
    static func padded(_ n: Int, width: Int) -> String {
        let s = String(n)
        return String(repeating: "\u{2007}", count: max(0, width - s.count)) + s
    }
    /// Compact rate for the menu bar: "840K", "12.3M".
    static func shortRate(_ v: Double) -> String {
        switch v {
        case ..<1_000_000: return "\(Int(v / 1_000))K"
        case ..<10_000_000: return String(format: "%.1fM", v / 1_000_000)
        default: return "\(Int(v / 1_000_000))M"
        }
    }
    static func minutes(_ m: Int) -> String {
        m >= 60 ? "\(m / 60)時間\(m % 60)分" : "\(m)分"
    }
    static func hours(_ h: UInt64) -> String {
        h >= 48 ? "\(h)時間（約\(h / 24)日）" : "\(h)時間"
    }
}

/// Temperature color: calm below 60°C, warning 60–80, hot above.
func heatColor(_ c: Double) -> Color {
    switch c {
    case ..<60: return .primary
    case ..<80: return .orange
    default: return .red
    }
}

extension ProcessInfo.ThermalState {
    var label: String {
        switch self {
        case .nominal: return "正常"
        case .fair: return "やや高温"
        case .serious: return "高温・性能制限中"
        case .critical: return "危険"
        @unknown default: return "不明"
        }
    }
    var color: Color {
        switch self {
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        default: return .red
        }
    }
}
