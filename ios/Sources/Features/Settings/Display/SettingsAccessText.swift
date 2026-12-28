import Foundation

/// 设置顶部的接入摘要。只用 spec 允许的两项：现有 `meshSummary` 原文与 `isPaired`。
/// 不推断「就绪」、不读 store.phase —— 原文说什么就显示什么。
struct SettingsAccessSummary: Equatable {
    let headline: String
    let meshLine: String
    let pairingLine: String

    static func make(meshSummary: String, isPaired: Bool) -> SettingsAccessSummary {
        SettingsAccessSummary(
            headline: "接入",
            meshLine: meshSummary,
            pairingLine: isPaired ? "已配对" : "未配对"
        )
    }

    var accessibilityLabel: String {
        "\(headline)，组网：\(meshLine)，\(pairingLine)"
    }
}
