import Foundation
import UserNotifications

/// Posts local notifications for sustained heat, memory pressure and thermal throttling.
final class Alerts: NSObject, UNUserNotificationCenterDelegate {
    private var lastFired: [String: Date] = [:]
    private var hotSince: Date?
    private var ssdWarned = false
    private let cooldown: TimeInterval = 10 * 60
    private let sustain: TimeInterval = 20

    /// UNUserNotificationCenter crashes in a process without a bundle (e.g. `swift run`).
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()
    }

    override init() {
        super.init()
        center?.delegate = self
    }

    static func requestPermission() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Called on the main thread after each sample. `topProcess` is fetched lazily, only when firing.
    func evaluate(_ s: Snapshot, ssd: SSDInfo?, settings: AppSettings, topProcess: @escaping (@escaping (ProcInfo?) -> Void) -> Void) {
        guard settings.alertsEnabled else { hotSince = nil; return }
        let now = Date()

        if s.socMax >= settings.alertTemperature {
            hotSince = hotSince ?? now
            if now.timeIntervalSince(hotSince!) >= sustain, canFire("temp", now) {
                let temp = Int(s.socMax.rounded())
                topProcess { [weak self] p in
                    var body = "SoCが\(temp)°Cの状態が続いています。"
                    if let p, p.cpu >= 20 { body += "\nCPUを一番使っているのは \(p.name)（\(Int(p.cpu))%）です。" }
                    self?.post(id: "temp", title: "Macが高温です", body: body)
                }
            }
        } else {
            hotSince = nil
        }

        if settings.alertMemory, s.memory.pressureLevel >= 4, canFire("memory", now) {
            post(id: "memory", title: "メモリが不足しています",
                 body: "メモリプレッシャーが「危険」です。スワップ \(Fmt.bytes(s.memory.swapUsed))。使っていないアプリを閉じると改善します。")
        }

        if settings.alertThermal, s.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue, canFire("thermal", now) {
            post(id: "thermal", title: "熱で性能が制限されています",
                 body: "macOSが温度を下げるためにCPUの速度を落としています（\(s.thermalState.label)）。")
        }

        if let ssd, ssd.criticalWarning != 0, !ssdWarned {
            ssdWarned = true
            post(id: "ssd", title: "SSDが警告を出しています",
                 body: String(format: "SMARTの警告フラグ 0x%02X が立っています。早めにバックアップを取ってください。", ssd.criticalWarning))
        }
    }

    private func canFire(_ id: String, _ now: Date) -> Bool {
        if let last = lastFired[id], now.timeIntervalSince(last) < cooldown { return false }
        lastFired[id] = now
        return true
    }

    private func post(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        center?.add(UNNotificationRequest(identifier: "\(id)-\(Date().timeIntervalSince1970)", content: content, trigger: nil))
    }

    // Show banners even while the panel (our app) is frontmost.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}
