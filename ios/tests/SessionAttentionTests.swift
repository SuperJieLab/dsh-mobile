import Foundation
import XCTest

@testable import DshMobile

final class SessionAttentionTests: XCTestCase {

    private func row(_ id: String, title: String?, running: Bool = false) -> SessionRow {
        SessionRow(id: id, title: title, running: running, blank: false, origin: nil, updatedAt: 0)
    }

    private func approval(
        _ eventId: String,
        session: String,
        toolName: String = "Bash",
        reason: String? = nil
    ) -> ApprovalTable.Entry {
        ApprovalTable.Entry(
            eventId: eventId, sessionId: session, toolName: toolName, reason: reason
        )
    }

    private func question(_ eventId: String, session: String, count: Int = 1) -> QuestionTable.Entry {
        let questions = (0..<count).map { index in
            QuestionTable.Question(
                id: "\(eventId)-q\(index)",
                header: nil,
                question: "问题 \(index)",
                options: [],
                multiSelect: false,
                intent: nil
            )
        }
        return QuestionTable.Entry(eventId: eventId, sessionId: session, questions: questions)
    }

    func testEmptySummaryWhenThereIsNoPending() {
        let summary = SessionAttentionSummary.make(
            approvals: [], questions: [], rows: [row("s1", title: "发布前检查")]
        )
        XCTAssertTrue(summary.items.isEmpty)
        XCTAssertEqual(summary.count, 0)
    }

    func testApprovalsComeBeforeQuestionsAndEachKeepsArrivalOrder() {
        let summary = SessionAttentionSummary.make(
            approvals: [approval("a1", session: "s1"), approval("a2", session: "s2")],
            questions: [question("q1", session: "s1"), question("q2", session: "s2")],
            rows: [row("s1", title: "发布前检查"), row("s2", title: "整理文档")]
        )

        XCTAssertEqual(
            summary.items.map(\.id),
            ["approval:a1", "approval:a2", "question:q1", "question:q2"]
        )
        XCTAssertEqual(summary.count, 4)
        XCTAssertEqual(summary.items[0].kind, .approval(toolName: "Bash", reason: nil))
    }

    func testTitlesComeFromCurrentRowsAndStayNilWhenUnknown() {
        let summary = SessionAttentionSummary.make(
            approvals: [approval("a1", session: "s1")],
            questions: [question("q1", session: "missing")],
            rows: [row("s1", title: "发布前检查"), row("s2", title: "另一个")]
        )

        XCTAssertEqual(summary.items.map(\.sessionTitle), ["发布前检查", nil])
        XCTAssertEqual(summary.items.map(\.sessionId), ["s1", "missing"])
        XCTAssertEqual(summary.items[0].kind, .approval(toolName: "Bash", reason: nil))
    }

    func testEveryPendingEntrySurvivesEvenIfItsSessionIsNotInRows() {
        let summary = SessionAttentionSummary.make(
            approvals: [approval("a1", session: "hidden", reason: "清理构建目录")],
            questions: [question("q1", session: "s1")],
            rows: [row("s1", title: "发布前检查")]
        )

        XCTAssertEqual(summary.items.map(\.id), ["approval:a1", "question:q1"])
        XCTAssertNil(summary.items[0].sessionTitle)
        XCTAssertEqual(summary.items[0].kind, .approval(toolName: "Bash", reason: "清理构建目录"))
    }

    func testQuestionEntryCountsVisibleQuestions() {
        let summary = SessionAttentionSummary.make(
            approvals: [],
            questions: [question("q1", session: "s1", count: 2)],
            rows: [row("s1", title: "发布前检查")]
        )

        XCTAssertEqual(summary.items.first?.kind, .question(count: 2))
    }

    func testCrossSourceEventIDsDoNotCollide() {
        let summary = SessionAttentionSummary.make(
            approvals: [approval("e1", session: "s1")],
            questions: [question("e1", session: "s1")],
            rows: [row("s1", title: "发布前检查")]
        )

        XCTAssertEqual(summary.items.count, 2)
        XCTAssertNotEqual(summary.items[0].id, summary.items[1].id)
    }
}
