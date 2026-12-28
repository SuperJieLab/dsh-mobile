import Foundation
import XCTest

@testable import DshMobile

@MainActor
final class SessionControlTextTests: XCTestCase {

    func testPermissionOutcomeLineKeepsWaitingAndFailureDistinct() async {
        let state = PermissionState(
            fetch: { throw RpcClientError.notActivated },
            select: { _ in }
        )
        XCTAssertEqual(state.outcomeLine, "正在读取权限目录…")
        await state.reload()
        XCTAssertEqual(state.outcomeLine, "权限目录没取到 —— 没连上网关。")
    }

    func testPermissionRefusalLineKeepsTheServerReason() {
        let line = PermissionState.Cause.refused(
            GatewayFailure(code: "denied", message: "the host said no", details: [:])
        ).line
        XCTAssertTrue(line.contains("the host said no"), line)
        XCTAssertFalse(line.isEmpty)
    }
}
