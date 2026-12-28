import Foundation
import XCTest

@testable import DshMobile

final class WorkspaceBrowserTextTests: XCTestCase {

    func testResultOutcomeControlsTheClosingState() {
        XCTAssertFalse(WorkspaceBrowserText.hasOutcome(nil))
        XCTAssertFalse(WorkspaceBrowserText.hasOutcome(.failed("nope")))
        XCTAssertTrue(WorkspaceBrowserText.hasOutcome(.created))
        XCTAssertTrue(WorkspaceBrowserText.hasOutcome(.alreadyExists))
    }

    func testCreationMessagesKeepTheirExistingWordingAndOwnFailureColor() {
        XCTAssertEqual(
            WorkspaceBrowserText.status(creation: .created, browseFailure: nil,
                                        truncated: false, path: "/Users/example/project").text,
            "建好了。关掉这里就能在列表里看到它。"
        )
        XCTAssertEqual(
            WorkspaceBrowserText.status(creation: .alreadyExists, browseFailure: nil,
                                        truncated: false, path: "/tmp").text,
            "这个工作空间已经有了，不用再建一次。"
        )
        let failed = WorkspaceBrowserText.status(creation: .failed("宿主拒绝了"), browseFailure: "浏览失败",
                                                 truncated: true, path: "/tmp")
        XCTAssertEqual(failed.text, "宿主拒绝了")
        XCTAssertTrue(failed.isFailure)
    }

    func testBrowseFailureTruncationAndPathStayInThatOrder() {
        let browse = WorkspaceBrowserText.status(creation: nil, browseFailure: "没连上网关",
                                                 truncated: true, path: "/tmp")
        XCTAssertEqual(browse.text, "没连上网关")
        XCTAssertTrue(browse.isFailure)

        let truncated = WorkspaceBrowserText.status(creation: nil, browseFailure: nil,
                                                    truncated: true, path: "/tmp")
        XCTAssertEqual(truncated.text, "这一层的子目录太多，只列出了前面一部分。")
        XCTAssertFalse(truncated.isFailure)

        let path = WorkspaceBrowserText.status(creation: nil, browseFailure: nil,
                                               truncated: false, path: "/Users/example/project")
        XCTAssertEqual(path.text, "在这个目录下新建工作空间：/Users/example/project")
        XCTAssertFalse(path.isFailure)
    }
}
