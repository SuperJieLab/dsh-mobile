import Foundation
import XCTest

@testable import DshMobile

final class SessionActivityTests: XCTestCase {

    private func assistant(_ status: AssistantNodeData.Status,
                           visibility: NodeVisibility = .visible) -> ChatNode {
        ChatNode(
            key: "assistant",
            kind: "assistant",
            businessId: "a1",
            anchorSeq: 1,
            visibility: visibility,
            data: .assistant(AssistantNodeData(
                status: status, turn: 1, step: 1, text: "", blocks: [], time: 0
            ))
        )
    }

    private func process(_ status: ToolRow.Status,
                         visibility: NodeVisibility = .visible) -> ChatNode {
        let tool = ToolRow(
            callId: "call", name: "Bash", summary: nil, argumentsRaw: nil,
            resultText: nil, errorCode: nil, status: status, step: 1, seq: 1, time: 0
        )
        return ChatNode(
            key: "process",
            kind: "process",
            businessId: "t1",
            anchorSeq: 2,
            visibility: visibility,
            data: .process(ProcessNodeData(
                turn: 1, segment: ProcessSegment(hasHeader: true, entries: [.tool(tool)])
            ))
        )
    }

    func testWaitingDecisionsOutrankRunning() {
        XCTAssertEqual(SessionActivity.make(approvals: 2, questions: 1, hasRunningActivity: true),
                       .awaitingApproval)
        XCTAssertEqual(SessionActivity.make(approvals: 0, questions: 1, hasRunningActivity: true),
                       .awaitingQuestion)
        XCTAssertEqual(SessionActivity.make(approvals: 0, questions: 0, hasRunningActivity: true),
                       .running)
        XCTAssertEqual(SessionActivity.make(approvals: 0, questions: 0, hasRunningActivity: false),
                       .idle)
    }

    func testOnlyTheTwoWaitingStatesAreWaiting() {
        XCTAssertTrue(SessionActivity.awaitingApproval.isWaiting)
        XCTAssertTrue(SessionActivity.awaitingQuestion.isWaiting)
        XCTAssertFalse(SessionActivity.running.isWaiting)
        XCTAssertFalse(SessionActivity.idle.isWaiting)
    }

    func testHiddenAssistantAndRunningToolBothCountAsRunningActivity() {
        XCTAssertTrue(SessionActivity.hasRunningActivity(in: [assistant(.running, visibility: .hidden)]),
                      "hidden 的 assistant 仍可能在跑，不能只看可见节点")
        XCTAssertTrue(SessionActivity.hasRunningActivity(in: [assistant(.settled), process(.running)]),
                      "assistant 定稿之后，仍在跑的工具也要算")
        XCTAssertTrue(SessionActivity.hasRunningActivity(
            in: [assistant(.settled), process(.running, visibility: .hidden)]
        ), "隐藏的过程节点里正在跑的工具也算 — 不能只看 visibleNodes")
        XCTAssertFalse(SessionActivity.hasRunningActivity(in: [assistant(.settled), process(.succeeded)]))
        XCTAssertFalse(SessionActivity.hasRunningActivity(in: []))
    }

    func testActivityStatusLinesAndContext() {
        XCTAssertEqual(SessionActivityText.status(for: .awaitingApproval), "等待你批准")
        XCTAssertEqual(SessionActivityText.status(for: .awaitingQuestion), "等待你回答")
        XCTAssertEqual(SessionActivityText.status(for: .running), "DSH 正在运行")
        XCTAssertNil(SessionActivityText.status(for: .idle))

        XCTAssertEqual(SessionActivityText.waitingDetail(for: .awaitingApproval), "这次操作需要授权")
        XCTAssertEqual(SessionActivityText.waitingDetail(for: .awaitingQuestion), "DSH 有问题要问你")
        XCTAssertNil(SessionActivityText.waitingDetail(for: .running))

        let done = SessionStatus.Value.done(added: 0, recovered: false)
        XCTAssertEqual(SessionActivityText.primary(activity: .idle, syncStatus: done), "已是最新")
        XCTAssertEqual(SessionActivityText.primary(activity: .running, syncStatus: done), "DSH 正在运行")
        XCTAssertEqual(SessionActivityText.primary(activity: .awaitingApproval, syncStatus: done),
                       "等待你批准")

        let failed = SessionStatus.Value.failed(step: .streaming, cause: .transport)
        XCTAssertEqual(SessionActivityText.failure(activity: .running, syncStatus: failed),
                       "没连上网关。")
        XCTAssertEqual(SessionActivityText.failure(activity: .awaitingQuestion, syncStatus: failed),
                       "没连上网关。")
        XCTAssertNil(SessionActivityText.failure(activity: .idle, syncStatus: failed))
        XCTAssertNil(SessionActivityText.failure(activity: .running, syncStatus: done))

        XCTAssertEqual(SessionActivityText.context(usage: nil), "上下文 --")
        XCTAssertEqual(SessionActivityText.context(
            usage: UsagePayload(usedTokens: 150_000, contextWindow: 1_000_000)
        ), "上下文 15%")
    }

    func testConnectionPromptOnlyForAbnormalStatesAndKeepsInfoAndDangerApart() {
        XCTAssertNil(SessionConnectionPrompt.make(phase: .ready, mesh: .ready, carrier: .direct),
                     "正常直连不占字")
        XCTAssertNil(SessionConnectionPrompt.make(phase: .ready, mesh: .ready, carrier: nil))
        XCTAssertNil(SessionConnectionPrompt.make(phase: .idle, mesh: .ready, carrier: .direct))
        XCTAssertNil(SessionConnectionPrompt.make(phase: .connecting, mesh: .ready, carrier: .direct))
        XCTAssertNil(SessionConnectionPrompt.make(phase: .awaitingMesh, mesh: .connecting, carrier: nil))
        XCTAssertNil(SessionConnectionPrompt.make(phase: .awaitingMesh, mesh: .ready, carrier: nil))

        let relay = SessionConnectionPrompt.make(phase: .ready, mesh: .ready, carrier: .relay)
        XCTAssertEqual(relay?.tone, .info)
        XCTAssertEqual(relay?.text, "中继")

        let reconnecting = SessionConnectionPrompt.make(
            phase: .waiting(ms: 3_000), mesh: .ready, carrier: .direct
        )
        XCTAssertEqual(reconnecting?.tone, .danger)
        XCTAssertEqual(reconnecting?.text, "重连中…")

        let noMesh = SessionConnectionPrompt.make(
            phase: .awaitingMesh, mesh: .needsSetup, carrier: nil
        )
        XCTAssertEqual(noMesh?.tone, .danger)
        XCTAssertEqual(noMesh?.text, "未配置组网")

        let meshFailed = SessionConnectionPrompt.make(
            phase: .awaitingMesh, mesh: .failed(.unreachable), carrier: nil
        )
        XCTAssertEqual(meshFailed?.tone, .danger)
        XCTAssertEqual(meshFailed?.text, "组网不可达")
    }
}
