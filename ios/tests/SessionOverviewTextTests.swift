import Foundation
import SwiftUI
import XCTest

@testable import DshMobile

final class SessionOverviewTextTests: XCTestCase {

    private func item(
        title: String?,
        kind: SessionAttentionItem.Kind
    ) -> SessionAttentionItem {
        SessionAttentionItem(
            id: "approval:test", sessionId: "s1", sessionTitle: title, kind: kind
        )
    }

    func testSummaryOmitsZeroParts() {
        XCTAssertNil(SessionOverviewText.summary(running: 0, pending: 0))
        XCTAssertEqual(SessionOverviewText.summary(running: 2, pending: 1),
                       "2 个进行中 · 1 项待处理")
        XCTAssertEqual(SessionOverviewText.summary(running: 2, pending: 0), "2 个进行中")
        XCTAssertEqual(SessionOverviewText.summary(running: 0, pending: 1), "1 项待处理")
    }

    func testTitleUsesFallbackOnlyForDisplay() {
        XCTAssertEqual(SessionOverviewText.title(for: item(title: "发布前检查", kind: .question(count: 1))),
                       "发布前检查")
        XCTAssertEqual(SessionOverviewText.title(for: item(title: nil, kind: .question(count: 1))),
                       "（无标题）")
    }

    func testApprovalCopyKeepsToolAndReason() {
        let withReason = item(title: "发布前检查", kind: .approval(toolName: "Bash", reason: "清理构建目录"))
        XCTAssertEqual(SessionOverviewText.status(for: withReason.kind), "待批准")
        XCTAssertEqual(SessionOverviewText.detail(for: withReason.kind), "Bash · 清理构建目录")
        XCTAssertEqual(SessionOverviewText.action(for: withReason.kind), "查看请求")

        let noReason = item(title: "发布前检查", kind: .approval(toolName: "Bash", reason: nil))
        XCTAssertEqual(SessionOverviewText.detail(for: noReason.kind), "Bash 请求批准")
    }

    func testQuestionCopyCountsVisibleQuestions() {
        let kind = SessionAttentionItem.Kind.question(count: 2)
        XCTAssertEqual(SessionOverviewText.status(for: kind), "待回答")
        XCTAssertEqual(SessionOverviewText.detail(for: kind), "2 个问题")
        XCTAssertEqual(SessionOverviewText.action(for: kind), "去回答")
        XCTAssertEqual(SessionOverviewText.detail(for: .question(count: 1)), "1 个问题")
    }

    func testFailureBannerDefaultsToLegacyTone() {
        XCTAssertEqual(FailureBanner(text: "失败").tone, .legacy)
        XCTAssertNotEqual(FailureBanner(text: "失败", tone: .danger).tone, .legacy)
    }
}
