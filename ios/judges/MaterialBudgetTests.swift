/**
 * The C-direction material budget: content is opaque enough to read without blur, while the
 * composer and other deliberately floating surfaces go through one shared material entry.
 *
 * The source scan covers only the screens and shared parts touched by this UI redesign. A
 * scanner failure must fail loudly: both a forbidden hit and an empty positive control go red.
 */
import Foundation
import XCTest

final class MaterialBudgetTests: XCTestCase {

    private var iosRoot: URL {
        judgeSourceURL(#filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private var sourcesRoot: URL {
        iosRoot.appendingPathComponent("Sources")
    }

    /// Each root has its own floor so a vanished directory cannot hide behind the other roots'
    /// files and still produce a green aggregate count.
    private let rootFloors: [(relative: String, minimum: Int)] = [
        ("Features/SessionList", 10),
        ("Features/SessionDetail", 50),
        ("Features/Settings", 3),
        ("SharedUI", 4),
    ]

    private var scannedRoots: [URL] {
        rootFloors.map { sourcesRoot.appendingPathComponent($0.relative) }
    }

    private let allowedMaterialFile = "SharedUI/AppSurfaces.swift"
    private let materialMarkers = [
        ".glassEffect(",
        ".ultraThinMaterial",
        ".thinMaterial",
        ".regularMaterial",
        ".thickMaterial",
        ".background(.bar",
    ]

    /// Direct material / glass writing is allowed only in the shared surface file.
    func testOnlySharedSurfaceUsesSystemMaterials() throws {
        assertScannedRootsAlive()
        let files = swiftFiles(under: scannedRoots)
        XCTAssertGreaterThanOrEqual(files.count, 70,
                                    "只扫到 \(files.count) 个文件 —— 路径推算或范围错了？")

        var hits: [String] = []
        for file in files {
            let relative = relativePath(of: file)
            guard relative != allowedMaterialFile else { continue }
            let text = try String(contentsOf: file, encoding: .utf8)
            for (number, code) in codeLines(in: text) {
                for marker in materialMarkers where code.contains(marker) {
                    hits.append("\(relative):\(number) \(marker)")
                }
            }
        }
        XCTAssertEqual(hits, [], "材料只能从共享的 AppSurfaces.swift 走：\(hits)")

        let allowed = try String(contentsOf: sourcesRoot.appendingPathComponent(allowedMaterialFile), encoding: .utf8)
        XCTAssertFalse(materialMarkers.filter { allowed.contains($0) }.isEmpty,
                       "共享表面文件没有被扫到材料 token —— 扫描坏了或入口不见了")
    }

    /// A floating surface has to be registered here when it is first used. Both a new file and
    /// an extra call in an already registered file fail until the declared count is updated.
    func testGlassSurfaceCallSitesAreDeclared() throws {
        assertScannedRootsAlive()
        let declared = [
            "Features/SessionDetail/Root/Views/SessionDetailView.swift": 1,
        ]
        var calls: [String: [Int]] = [:]
        for file in swiftFiles(under: scannedRoots) {
            let relative = relativePath(of: file)
            let text = try String(contentsOf: file, encoding: .utf8)
            for (number, code) in codeLines(in: text) where code.contains(".glassSurface(") {
                calls[relative, default: []].append(number)
            }
        }
        XCTAssertEqual(Set(calls.keys), Set(declared.keys),
                       "出现了未登记的 .glassSurface 文件：\(calls.keys.sorted())")
        for (relative, expectedCount) in declared {
            XCTAssertEqual(calls[relative]?.count, expectedCount,
                           "\(relative) 的 .glassSurface 调用点数量变了：\(calls[relative] ?? [])")
        }
        XCTAssertGreaterThan(calls.values.reduce(0) { $0 + $1.count }, 0,
                             "扫描没有找到已登记的 .glassSurface 调用 —— 反证失败")
    }

    private func assertScannedRootsAlive() {
        for root in rootFloors {
            let files = swiftFiles(under: [sourcesRoot.appendingPathComponent(root.relative)])
            XCTAssertGreaterThanOrEqual(
                files.count, root.minimum,
                "扫描根 \(root.relative) 只剩 \(files.count) 个 swift 文件（至少应有 \(root.minimum) 个）"
            )
        }
    }

    private func relativePath(of file: URL) -> String {
        file.path.replacingOccurrences(of: sourcesRoot.path + "/", with: "")
    }

    private func swiftFiles(under roots: [URL]) -> [URL] {
        var result: [URL] = []
        for root in roots {
            guard let walker = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ) else { continue }
            for case let url as URL in walker where url.pathExtension == "swift" {
                result.append(url)
            }
        }
        return result.sorted { $0.path < $1.path }
    }

    /// Split lines and drop full-line comments only; inline comments deliberately remain so a
    /// forbidden material mention near code is still visible to the reviewer.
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
