import XCTest

@testable import DshMobile

final class MeshSettingsTextTests: XCTestCase {

    func testEndpointProblemMessagesNameTheirField() {
        XCTAssertEqual(meshEndpointProblemText(.hostEmpty), "请填对端 IP 或主机")
        XCTAssertEqual(meshEndpointProblemText(.hostInvalid), "主机格式不对，只填 IP 或主机名")
        XCTAssertEqual(meshEndpointProblemText(.portOutOfRange), "端口要在 1–65535 之间")
    }
}
