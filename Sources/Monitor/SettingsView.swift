import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @StateObject private var loginItem = LoginItem()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            section("一般") {
                Toggle("ログイン時に起動", isOn: Binding(
                    get: { loginItem.isEnabled || loginItem.needsApproval },
                    set: { loginItem.set($0) }))
                if loginItem.needsApproval {
                    note("システム設定 › 一般 › ログイン項目 で許可してください", .orange)
                } else if let e = loginItem.lastError {
                    note(e, .red)
                }
                HStack {
                    Text("更新間隔")
                    Spacer()
                    Picker("", selection: $settings.interval) {
                        Text("1秒").tag(1.0)
                        Text("2秒").tag(2.0)
                        Text("5秒").tag(5.0)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 150)
                }
            }

            section("デザイン") {
                Picker("", selection: $settings.theme) {
                    Text("モダン").tag("modern")
                    Text("クラシック").tag("classic")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                note("クラシックは温度計・回るファン・アナログメーターで表示します")
            }

            section("メニューバーに表示") {
                Toggle("CPU使用率", isOn: $settings.mbCPU)
                Toggle("SoC温度", isOn: $settings.mbTemp)
                Toggle("メモリ使用率", isOn: $settings.mbMemory)
                Toggle("消費電力", isOn: $settings.mbPower)
                Toggle("ネットワーク速度", isOn: $settings.mbNetwork)
                Toggle("ファン回転数", isOn: $settings.mbFan)
                note("すべてオフにするとアイコンだけになります")
            }

            section("パネルに表示") {
                Toggle("ストレージ残量", isOn: $settings.cardStorage)
                Toggle("温度・ファン", isOn: $settings.cardThermal)
                Toggle("プロセス", isOn: $settings.cardProcesses)
                Toggle("CPU", isOn: $settings.cardCPU)
                Toggle("GPU", isOn: $settings.cardGPU)
                Toggle("メモリ", isOn: $settings.cardMemory)
                Toggle("電力", isOn: $settings.cardPower)
                Toggle("バッテリー", isOn: $settings.cardBattery)
                Toggle("ネットワーク・ディスク", isOn: $settings.cardIO)
                Toggle("システム（Wi-Fi・周辺機器）", isOn: $settings.cardSystem)
                Toggle("SSD の健康状態", isOn: $settings.cardSSD)
            }

            section("通知") {
                Toggle("異常を通知する", isOn: $settings.alertsEnabled)
                    .onChange(of: settings.alertsEnabled) { _, on in
                        if on { Alerts.requestPermission() }
                    }
                Group {
                    HStack {
                        Text("SoCが \(Int(settings.alertTemperature))°C 以上で20秒続いたら")
                        Spacer()
                        Stepper("", value: $settings.alertTemperature, in: 70...110, step: 5).labelsHidden()
                    }
                    Toggle("メモリプレッシャーが「危険」になったら", isOn: $settings.alertMemory)
                    Toggle("熱で性能が制限されたら", isOn: $settings.alertThermal)
                    note("同じ通知は10分に1回まで。SSDの警告フラグは常に通知します")
                }
                .disabled(!settings.alertsEnabled)
            }

            section("このアプリについて") {
                note("Monitor v\(AppInfo.version)。値はすべてこのMacの中で読み取り、外部とは通信しません。")
            }
        }
        .toggleStyle(.checkbox)
        .font(.system(size: 12))
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.05)))
    }

    private func note(_ text: String, _ color: Color = .secondary) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
    }
}
