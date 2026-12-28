/**
 * The danger tone of the shared failure banner is opt-in at the session list only. The pairing
 * and session-detail screens stay on their current orange default so this redesign does not
 * recolour screens outside its scope.
 */
import Foundation
import XCTest

final class FailureBannerToneTests: XCTestCase {

    private var sourcesRoot: URL {
        judgeSourceURL(#filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources")
    }

    func testOnlyTheSessionListRequestsDangerTone() throws {
        let files = [
            "Features/SessionList/Views/SessionListView.swift",
            "Features/Pairing/Views/PairingView.swift",
            "Features/SessionDetail/Root/Views/SessionDetailView.swift",
        ]
        var callSites = 0
        for relative in files {
            let text = try String(
                contentsOf: sourcesRoot.appendingPathComponent(relative), encoding: .utf8
            )
            for (line, code) in codeLines(in: text) where code.contains("FailureBanner(") {
                callSites += 1
                if relative == "Features/SessionList/Views/SessionListView.swift" {
                    XCTAssertTrue(code.contains("tone: .danger"),
                                  "\(relative):\(line) 根页必须显式传 danger")
                } else {
                    XCTAssertFalse(code.contains("tone:"),
                                   "\(relative):\(line) 不该越过范围改默认色")
                }
            }
        }
        XCTAssertGreaterThanOrEqual(callSites, 4, "只扫到 \(callSites) 个 FailureBanner 调用 —— 扫描坏了")
    }

    private func codeLines(in text: String) -> [(Int, String)] {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .enumerated()
            .compactMap { index, line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("//") || trimmed.hasPrefix("*") || trimmed.hasPrefix("/*") {
                    return nil
                }
                return (index + 1, String(line))
            }
    }
}
