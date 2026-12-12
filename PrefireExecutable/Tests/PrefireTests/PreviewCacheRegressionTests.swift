import CryptoKit
import Foundation
import PathKit
@testable import PrefireCore
import XCTest

final class PreviewCacheRegressionTests: XCTestCase {
    func testDefaultEnabledTransitionsWithoutSourceEdits() async throws {
        let root = Path(NSTemporaryDirectory()) + UUID().uuidString
        try root.mkpath()
        defer { try? root.delete() }

        let source = root + "Screen.swift"
        let output = root + "Tests.swift"
        try source.write("""
        #Preview("Library") {
            Library().prefireEnabled()
        }

        #Preview("Development") {
            Development()
        }
        """)
        let stamp = try source.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate

        try seedLegacyCache(source: source, root: root)
        var baseline: String?
        for enabled in [false, false, true, true, false, false] {
            try await PrefireGenerator.generate(
                version: "test",
                sources: [source],
                output: output,
                arguments: [:],
                inlineTemplate: EmbeddedTemplates.previewTests,
                defaultEnabled: enabled,
                cacheDir: root,
                useGroupedSnapshots: true
            )
            let result = try output.read(.utf8)
            let tests = result.components(separatedBy: "\n").filter { $0.contains("func test_") }
            let expected = ["func test_Library_Preview() {"] + (enabled ? ["func test_Development_Preview() {"] : [])
            XCTAssertEqual(tests.map { $0.trimmingCharacters(in: .whitespaces) }.sorted(), expected.sorted())
            if !enabled {
                if let baseline { XCTAssertEqual(result, baseline) }
                baseline = result
            }
            XCTAssertTrue(result.contains("Library().prefireEnabled()"))
            XCTAssertEqual(result.contains("Development()"), enabled)
            XCTAssertEqual(try source.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, stamp)
        }
    }

    // Reproduce the 6.6.2 key with valid, deliberately stale models for the opposite setting.
    private func seedLegacyCache(source: Path, root: Path) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: source.string)
        let date = try XCTUnwrap(attributes[.modificationDate] as? Date)
        var hash = SHA256()
        hash.update(data: Data(source.string.utf8))
        withUnsafeBytes(of: date.timeIntervalSince1970.bitPattern) { hash.update(data: Data($0)) }
        hash.update(data: Data((EmbeddedTemplates.previewTests + "\npreview-model-cache-v3").utf8))
        let key = hash.finalize().map { String(format: "%02x", $0) }.joined()
        let dir = Path.cachesDir(sourcePath: source, basePath: root)
        let previews = try XCTUnwrap(PreviewLoader.previewModels(
            from: source.read(.utf8), filename: "Screen", defaultEnabled: true
        ))
        try (dir + "test-\(key).types.json").write("[]")
        try JSONEncoder().encode(previews).write(to: (dir + "test-\(key).previews.json").url)
    }

    func testRenderingChangesReuseParsedModels() async throws {
        let root = Path(NSTemporaryDirectory()) + UUID().uuidString
        try root.mkpath()
        defer { try? root.delete() }
        let source = root + "Panel.swift"
        try source.write(#"#Preview("Library") { Library() }"#)
        let dir = Path.cachesDir(sourcePath: source, basePath: root)

        func generate(prefix: String, module: String, grouped: Bool) async throws -> String {
            let output = root + (grouped ? "Grouped.swift" : "{PREVIEW_FILE_NAME}Tests.swift")
            try await PrefireGenerator.generate(
                version: "test",
                sources: [source],
                output: output,
                arguments: ["module": module as NSString],
                inlineTemplate: prefix + "{{ argument.module }}{% for p in argument.previewsMacrosDict %} func test_{{ p.componentTestName }}(){% endfor %}",
                defaultEnabled: true,
                cacheDir: root,
                useGroupedSnapshots: grouped
            )
            return try (grouped ? output : root + "PanelTests.swift").read(.utf8)
        }

        let first = try await generate(prefix: "import ", module: "App", grouped: true)
        XCTAssertEqual(first, "import App func test_Library()")
        let files = try dir.children().sorted { $0.string < $1.string }
        XCTAssertEqual(files.count, 2)
        let stamp = Date(timeIntervalSince1970: 100)
        for file in files {
            try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: file.string)
        }
        let second = try await generate(prefix: "@testable import ", module: "Other", grouped: false)
        XCTAssertEqual(second, "@testable import Other func test_Library()")
        XCTAssertEqual(try dir.children().sorted { $0.string < $1.string }, files)
        for file in files {
            XCTAssertEqual(try file.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, stamp)
        }
    }

    func testUngroupedOutputLosingItsLastPreview() async throws {
        let root = Path(NSTemporaryDirectory()) + UUID().uuidString
        try root.mkpath()
        defer { try? root.delete() }
        let source = root + "Dev.swift"
        let generated = root + "DevTests.generated.swift"
        let unrelated = root + "OtherTests.generated.swift"
        try source.write(#"#Preview("Development") { Development() }"#)
        try unrelated.write("untouched")

        func generate(_ enabled: Bool, grouped: Bool = false) async throws {
            try await PrefireGenerator.generate(
                version: "test",
                sources: [source],
                output: root + (grouped ? "PreviewTests.generated.swift" : "{PREVIEW_FILE_NAME}Tests.generated.swift"),
                arguments: [:],
                inlineTemplate: EmbeddedTemplates.previewTests,
                defaultEnabled: enabled,
                cacheDir: root,
                useGroupedSnapshots: grouped
            )
        }

        try await generate(true)
        XCTAssertTrue(try generated.read(.utf8).contains("func test_Development_Preview()"))
        try await generate(false)
        XCTAssertFalse(generated.exists)
        try await generate(true)
        try await generate(true, grouped: true)
        XCTAssertFalse(generated.exists)
        let grouped = root + "PreviewTests.generated.swift"
        XCTAssertTrue(try grouped.read(.utf8).contains("func test_Development_Preview()"))
        try await generate(true)
        XCTAssertFalse(grouped.exists)
        try generated.write("edited")
        try await generate(false)
        XCTAssertEqual(try generated.read(.utf8), "edited")
        XCTAssertEqual(try unrelated.read(.utf8), "untouched")
    }

    func testOutputOwnershipSurvivesCacheChangesAndNestedPaths() async throws {
        let root = Path(NSTemporaryDirectory()) + UUID().uuidString
        try root.mkpath()
        defer { try? root.delete() }
        let first = root + "First.swift"
        let second = root + "Second.swift"
        try first.write(#"#Preview("First") { First() }"#)
        try second.write(#"#Preview("Second") { Second() }"#)

        func generate(_ source: Path, owner: String, enabled: Bool, cache: String) async throws -> [Path] {
            try await PrefireGenerator.generateFiles(
                version: "test",
                sources: [source],
                output: root + "Tests/{PREVIEW_FILE_NAME}/{PREVIEW_FILE_NAME}Tests.generated.swift",
                arguments: [:],
                inlineTemplate: EmbeddedTemplates.previewTests,
                defaultEnabled: enabled,
                cacheDir: root + cache,
                useGroupedSnapshots: false,
                owner: owner
            )
        }

        let firstFiles = try await generate(first, owner: "AppTests", enabled: true, cache: "old")
        let secondFiles = try await generate(second, owner: "OtherTests", enabled: true, cache: "old")
        let a = try XCTUnwrap(firstFiles.first)
        let b = try XCTUnwrap(secondFiles.first)
        XCTAssertEqual(a, root + "Tests/First/FirstTests.generated.swift")
        XCTAssertTrue(try a.read(.utf8).contains("func test_First_Preview()"))
        XCTAssertTrue(try b.read(.utf8).contains("func test_Second_Preview()"))
        try (root + "old").delete()
        let current = try await generate(first, owner: "AppTests", enabled: false, cache: "new")
        XCTAssertTrue(current.isEmpty)
        XCTAssertFalse(a.exists)
        XCTAssertTrue(b.exists)
    }
}
