import Foundation
import XCTest

@testable import DshMobile

@MainActor
final class SessionControlTextTests: XCTestCase {

    private let options = [
        PermissionOption(value: "read-only", name: "read-only"),
        PermissionOption(value: "workspace-write", name: "workspace-write"),
    ]

    private var catalog: PermissionCatalog {
        PermissionCatalog(options: options, defaultOptions: options,
                          defaultPreset: "workspace-write")
    }

    func testPermissionOutcomeLineKeepsWaitingAndFailureDistinct() async {
        let state = PermissionState(
            fetch: { throw RpcClientError.notActivated },
            select: { _ in }
        )
        XCTAssertEqual(state.outcomeLine, "正在读取权限目录…")
        await state.reload()
        XCTAssertEqual(state.outcomeLine, "权限目录没取到 —— 没连上网关。")
    }

    func testPermissionOutcomeLineIsAbsentWhenTheCatalogIsReady() async {
        let state = PermissionState(fetch: { self.catalog }, select: { _ in })
        await state.reload()
        XCTAssertNil(state.outcomeLine)
    }

    func testPermissionRefusalLineKeepsTheServerReason() {
        let line = PermissionState.Cause.refused(
            GatewayFailure(code: "denied", message: "the host said no", details: [:])
        ).line
        XCTAssertTrue(line.contains("the host said no"), line)
        XCTAssertFalse(line.isEmpty)
    }

    func testAFailedSwitchStillSurfacesItsOwnReason() async {
        let state = PermissionState(
            fetch: { self.catalog },
            select: { _ in throw RpcClientError.refused(
                GatewayFailure(code: "denied", message: "switch refused", details: [:])
            ) }
        )
        await state.reload()
        state.noteProjection(.object([
            "permissions": .object(["currentValue": .string("read-only")])
        ]))
        XCTAssertNil(state.failureLine)

        let accepted = await state.choose("workspace-write")
        XCTAssertFalse(accepted)
        XCTAssertNotNil(state.failureLine)
        XCTAssertTrue(state.failureLine?.contains("switch refused") == true)
        XCTAssertEqual(state.currentLabel, .readOnly, "失败不乐观更新当前档")
    }
}
