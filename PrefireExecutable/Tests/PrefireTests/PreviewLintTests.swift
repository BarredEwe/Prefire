import Foundation
@testable import PrefireCore
import XCTest

final class PreviewLintTests: XCTestCase {
    private func check(_ files: [String], enabled: Bool = true, grouped: Bool = true, standard: Bool = true) throws -> [PreviewDiagnostic] {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        for (index, source) in files.enumerated() {
            try source.write(to: root.appendingPathComponent("View\(index).swift"), atomically: true, encoding: .utf8)
        }
        return try PreviewLint.check(.init(sources: [root.path, root.path], previewDefaultEnabled: enabled,
                                           useGroupedSnapshots: grouped, testsHaveDefaultNames: standard))
    }

    func testNestedBindingDoesNotHideOuterReferences() throws {
        let source = """
        private let title = "title"
        #Preview {
            VStack {
                Text(title)
                ForEach(values) { title in Text(title) }
                Text(title)
            }
        }
        #Preview {
            let title = title
            Text(title)
        }
        """
        XCTAssertEqual(try check([source]).map(\.line), [4, 6, 10])
    }

    func testDuplicateGeneratorKeysEvenWithDifferentDisplayNames() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for name in ["First", "Second"] {
            let directory = root.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try "#Preview(\"\(name)\") { Card() }".write(
                to: directory.appendingPathComponent("Card.swift"), atomically: true, encoding: .utf8
            )
        }
        let issues = try PreviewLint.check(.init(sources: [root.path], useGroupedSnapshots: false))
        XCTAssertEqual(issues.map(\.rule), ["duplicate-preview-key", "duplicate-preview-key"])
    }

    func testVisibilityAndLocation() throws {
        let issues = try check(["""
        #if DEBUG
        private struct Wrapper {}
        fileprivate func model() {}
        private let title = "test"
        #Preview {
            Wrapper(model(), title)
        }
        #endif
        """])
        XCTAssertEqual(issues.map(\.line), [6, 6, 6])
        XCTAssertEqual(issues.map(\.column), [5, 13, 22])
        XCTAssertTrue(issues.allSatisfy { $0.rule == "inaccessible-symbol" })
        XCTAssertTrue(issues[1].message.contains("fileprivate"))
    }

    func testMarkersShadowingAndMembers() throws {
        let source = """
        private let label = "title"
        private struct Hidden {}
        #Preview { Hidden().prefireIgnored() }
        #Preview { Hidden().prefireEnabled() }
        #Preview {
            let label = "Hidden"
            Text(label).label()
        }
        #Preview { Thing.label }
        """
        XCTAssertEqual(try check([source]).map(\.line), [4])
        XCTAssertEqual(try check([source], enabled: false).map(\.line), [4])
        XCTAssertTrue(try check(["private struct Hidden {}\n#Preview { Hidden() }"], enabled: false).isEmpty)
    }

    func testSanitizedNamesRespectGenerationMode() throws {
        let files = [#"#Preview("Sign in") { Content() }"#, #"#Preview("Sign-in") { Other() }"#]
        XCTAssertEqual(try check(files).map(\.rule), ["duplicate-test", "duplicate-test"])
        XCTAssertTrue(try check(files, grouped: false).isEmpty)
        XCTAssertTrue(try check(files, standard: false).isEmpty)
        XCTAssertEqual(try check([files.joined(separator: "\n")], grouped: false).count, 2)
    }
}

extension PreviewLintTests {
    func testChangedCLIIncludesCollisionsWithCleanFiles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        func run(_ executable: URL, _ arguments: [String], status: Int32 = 0, cwd: URL? = nil) throws -> Data {
            let process = Process()
            process.currentDirectoryURL = cwd ?? root
            process.executableURL = executable
            process.arguments = arguments
            let output = Pipe()
            process.standardOutput = output
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            XCTAssertEqual(process.terminationStatus, status)
            return data
        }

        func write(_ file: String, _ source: String) throws {
            try source.write(to: root.appendingPathComponent(file), atomically: true, encoding: .utf8)
        }

        let git = URL(fileURLWithPath: "/usr/bin/git")
        _ = try run(git, ["init", "-q"])
        try write("A.swift", #"#Preview("Same") { A() }"#)
        _ = try run(git, ["add", "A.swift"])
        _ = try run(git, ["-c", "user.name=Prefire", "-c", "user.email=test@example.com",
                          "-c", "commit.gpgSign=false", "-c", "core.hooksPath=/dev/null", "commit", "-qm", "Fixture"])
        try write("B view.swift", #"#Preview("Same") { B() }"#)
        try write("C.swift", "private struct Hidden {}\n#Preview { Hidden() }")
        _ = try run(git, ["add", "C.swift"])

        let cli = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("prefire")
        let data = try run(cli, ["lint", "--changed", "--format", "json"], status: 1)
        let issues = try JSONDecoder().decode([PreviewDiagnostic].self, from: data)
        XCTAssertEqual(issues.map(\.rule), ["duplicate-test", "inaccessible-symbol"])
        let elsewhere = root.deletingLastPathComponent()
        try write(".prefire.yml", "test_configuration:\n  - sources:\n      - C.swift\n")
        let config = root.appendingPathComponent(".prefire.yml")
        let external = try run(cli, ["lint", "--config", config.path, "--changed", "--format", "json"], status: 1, cwd: elsewhere)
        XCTAssertEqual(try JSONDecoder().decode([PreviewDiagnostic].self, from: external).map(\.rule), ["inaccessible-symbol"])
        try write(".prefire.yml", "test_configuration:\n  - target: App\n")
        let directory = try run(cli, ["lint", "--config", root.path, "--changed", "--format", "json"], status: 1, cwd: elsewhere)
        XCTAssertEqual(try JSONDecoder().decode([PreviewDiagnostic].self, from: directory), issues)
        XCTAssertEqual(issues.map { URL(fileURLWithPath: $0.file).lastPathComponent }, ["B view.swift", "C.swift"])
    }
}
