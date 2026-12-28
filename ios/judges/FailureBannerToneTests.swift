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
        let files = swiftSources()
        XCTAssertGreaterThan(files.count, 50, "只扫到 \(files.count) 个源码文件 —— 扫描坏了")
        let listPath = sourcesRoot
            .appendingPathComponent("Features/SessionList/Views/SessionListView.swift")
            .standardizedFileURL.path
        var callSites = 0
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for (line, code) in codeLines(in: text) where code.contains("FailureBanner(") {
                callSites += 1
                if file.standardizedFileURL.path == listPath {
                    XCTAssertTrue(code.contains("tone: .danger"),
                                  "\(file.lastPathComponent):\(line) 根页必须显式传 danger")
                } else {
                    XCTAssertFalse(code.contains("tone:"),
                                   "\(file.lastPathComponent):\(line) 不该越过范围改默认色")
                }
            }
        }
        XCTAssertGreaterThanOrEqual(callSites, 4, "只扫到 \(callSites) 个 FailureBanner 调用 —— 扫描坏了")
    }

    func testLegacyOrangeRemainsTheDefaultTone() throws {
        let source = try String(
            contentsOf: sourcesRoot.appendingPathComponent("SharedUI/FailureBanner.swift"),
            encoding: .utf8
        )
        XCTAssertTrue(source.contains("tone: FailureBannerTone = .legacy"),
                      "默认 tone 不是 legacy —— 配对 / 详情会被默认改色")
        XCTAssertTrue(source.contains(": .orange"), "legacy 的默认颜色不再是原来的橙色")
    }

    private func swiftSources() -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: sourcesRoot, includingPropertiesForKeys: nil
        ) else { return [] }
        var files: [URL] = []
        for case let file as URL in enumerator where file.pathExtension == "swift" {
            files.append(file)
        }
        return files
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
