import SwiftUI

/// User preferences, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    @AppStorage("interval") var interval: Double = 2
    /// "modern" (flat cards) or "classic" (skeuomorphic instruments)
    @AppStorage("theme") var theme = "modern"
    var isClassic: Bool { theme == "classic" }

    // Menu bar label
    @AppStorage("mb.cpu") var mbCPU = true
    @AppStorage("mb.temp") var mbTemp = true
    @AppStorage("mb.mem") var mbMemory = false
    @AppStorage("mb.power") var mbPower = false
    @AppStorage("mb.net") var mbNetwork = false
    @AppStorage("mb.fan") var mbFan = false

    // Panel cards
    @AppStorage("card.storage") var cardStorage = true
    @AppStorage("card.thermal") var cardThermal = true
    @AppStorage("card.processes") var cardProcesses = true
    @AppStorage("card.cpu") var cardCPU = true
    @AppStorage("card.gpu") var cardGPU = true
    @AppStorage("card.memory") var cardMemory = true
    @AppStorage("card.power") var cardPower = true
    @AppStorage("card.battery") var cardBattery = true
    @AppStorage("card.io") var cardIO = true
    @AppStorage("card.system") var cardSystem = true
    @AppStorage("card.ssd") var cardSSD = true

    // Notifications
    @AppStorage("alert.enabled") var alertsEnabled = false
    @AppStorage("alert.temp") var alertTemperature: Double = 95
    @AppStorage("alert.memory") var alertMemory = true
    @AppStorage("alert.thermal") var alertThermal = true
}
