import Foundation
import XCTest

@testable import DshMobile

final class SettingsAccessSummaryTests: XCTestCase {

    func testSummaryKeepsMeshTextVerbatimAndDerivesOnlyThePairingLine() {
        let paired = SettingsAccessSummary.make(meshSummary: "已入虚拟网 · 直连", isPaired: true)
        XCTAssertEqual(paired.headline, "接入")
        XCTAssertEqual(paired.meshLine, "已入虚拟网 · 直连")
        XCTAssertEqual(paired.pairingLine, "已配对")

        let unpaired = SettingsAccessSummary.make(meshSummary: "未配置组网", isPaired: false)
        XCTAssertEqual(unpaired.headline, "接入")
        XCTAssertEqual(unpaired.meshLine, "未配置组网")
        XCTAssertEqual(unpaired.pairingLine, "未配对")
    }

    func testSummaryDoesNotClaimReadinessFromEitherInput() {
        let summary = SettingsAccessSummary.make(meshSummary: "已入虚拟网 · 直连", isPaired: true)
        XCTAssertFalse(summary.headline.contains("就绪"))
        XCTAssertFalse(summary.meshLine.contains("就绪"))
        XCTAssertEqual(summary.accessibilityLabel, "接入，组网：已入虚拟网 · 直连，已配对")
    }
}
