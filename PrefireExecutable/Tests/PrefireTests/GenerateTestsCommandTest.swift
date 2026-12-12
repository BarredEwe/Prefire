import Foundation
@testable import prefire
import XCTest
import PathKit

class GenerateTestsCommandTests: XCTestCase {
    var options: GeneratedTestsOptions!

    override func setUp() {
        super.setUp()
        options = try? GeneratedTestsOptions(
            target: "GenerateTestsCommand",
            testTarget: "GenerateTestsCommandTests",
            template: nil,
            sources: [],
            output: "User/Tests/PreviewTests.generated.swift",
            testTargetPath: "User/Tests",
            cacheBasePath: nil,
            device: nil,
            osVersion: nil,
            config: nil
        )
    }

    func testCompilerInputsWhenTemplateAndSourceCountChange() throws {
        let root = Path(NSTemporaryDirectory()) + UUID().uuidString
        try root.mkpath()
        defer { try? root.delete() }
        let files = try ["First", "Second", "Third"].map { name in
            let file = root + "\(name).swift"
            try file.write("func test_\(name)() {}")
            return file
        }
        let first = root + "PrefireTests_0.generated.swift"
        let second = root + "PrefireTests_1.generated.swift"
        try GenerateTestsCommand.writeCompilerInputs(files: Array(files.prefix(2)), root: root, count: 2, custom: true)
        XCTAssertEqual(try first.read(.utf8), "func test_First() {}")
        XCTAssertEqual(try second.read(.utf8), "func test_Second() {}")

        try GenerateTestsCommand.writeCompilerInputs(files: files, root: root, count: 2, custom: false)
        XCTAssertEqual(try first.read(.utf8), "func test_First() {}\nfunc test_Second() {}\nfunc test_Third() {}")
        XCTAssertEqual(try second.read(.utf8), "")
        XCTAssertThrowsError(try GenerateTestsCommand.writeCompilerInputs(files: files, root: root, count: 2, custom: true))
    }

    func test_makeArguments_sources() async {
        options.sources = ["some/sources"]
        let expectedArguments = [
            "mainTarget": options.target! as NSString,
            "file": options.testTargetPath.flatMap({ $0 + "PreviewTests.generated.swift"})!.string as NSString,
        ] as [String: NSObject]

        let arguments = await GenerateTestsCommand.makeArguments(for: options)

        XCTAssertEqual(YAMLParser().string(from: arguments), YAMLParser().string(from: expectedArguments))
    }
    
    func test_makeArguments_snapshot_devices() async {
        options.snapshotDevices = ["iPhone 15", "iPad"]
        options.sources = ["some/sources", "some/other/sources"]

        let expectedArguments = [
            "mainTarget": "\(options.target ?? "")" as NSString,
            "file": options.testTargetPath.flatMap({ $0 + "PreviewTests.generated.swift"})!.string as NSString,
            "snapshotDevices": "iPhone 15|iPad" as NSString,
        ] as [String: NSObject]

        let arguments = await GenerateTestsCommand.makeArguments(for: options)

        XCTAssertEqual(YAMLParser().string(from: arguments), YAMLParser().string(from: expectedArguments))
    }
    
    func test_makeArguments_split_snapshot_directories_uses_templated_file_name() async {
        options.useGroupedSnapshots = false
        options.splitSnapshotDirectories = true

        let expectedArguments = [
            "mainTarget": "\(options.target ?? "")" as NSString,
            "file": options.testTargetPath.flatMap({ $0 + "{PREVIEW_FILE_NAME}Tests.generated.swift" })!.string as NSString,
        ] as [String: NSObject]

        let arguments = await GenerateTestsCommand.makeArguments(for: options)

        XCTAssertEqual(YAMLParser().string(from: arguments), YAMLParser().string(from: expectedArguments))
    }

    func test_makeArguments_ungrouped_without_split_keeps_legacy_file_name() async {
        options.useGroupedSnapshots = false
        options.splitSnapshotDirectories = false

        let expectedArguments = [
            "mainTarget": "\(options.target ?? "")" as NSString,
            "file": options.testTargetPath.flatMap({ $0 + "PreviewTests.generated.swift" })!.string as NSString,
        ] as [String: NSObject]

        let arguments = await GenerateTestsCommand.makeArguments(for: options)

        XCTAssertEqual(YAMLParser().string(from: arguments), YAMLParser().string(from: expectedArguments))
    }

    func test_makeArguments_snapshot_wait() async {
        options.snapshotWaitForIdle = true
        options.snapshotWaitTimeout = 2.5

        let expectedArguments = [
            "mainTarget": "\(options.target ?? "")" as NSString,
            "file": options.testTargetPath.flatMap({ $0 + "PreviewTests.generated.swift"})!.string as NSString,
            "snapshotWaitForIdle": "true" as NSString,
            "snapshotWaitTimeout": "2.5" as NSString,
        ] as [String: NSObject]

        let arguments = await GenerateTestsCommand.makeArguments(for: options)

        XCTAssertEqual(YAMLParser().string(from: arguments), YAMLParser().string(from: expectedArguments))
    }

    func test_makeArguments_drawHierarchyInKeyWindowDefaultEnabled() async {
        options.drawHierarchyInKeyWindowDefaultEnabled = true

        let expectedArguments = [
            "mainTarget": "\(options.target ?? "")" as NSString,
            "file": options.testTargetPath.flatMap({ $0 + "PreviewTests.generated.swift"})!.string as NSString,
            "drawHierarchyInKeyWindowDefaultEnabled": "true" as NSString,
        ] as [String: NSObject]

        let arguments = await GenerateTestsCommand.makeArguments(for: options)

        XCTAssertEqual(YAMLParser().string(from: arguments), YAMLParser().string(from: expectedArguments))
    }

    func test_makeArguments_fullPageSnapshots() async {
        options.fullPageSnapshots = true

        let expectedArguments = [
            "mainTarget": "\(options.target ?? "")" as NSString,
            "file": options.testTargetPath.flatMap({ $0 + "PreviewTests.generated.swift"})!.string as NSString,
            "fullPageSnapshots": "true" as NSString,
        ] as [String: NSObject]

        let arguments = await GenerateTestsCommand.makeArguments(for: options)

        XCTAssertEqual(YAMLParser().string(from: arguments), YAMLParser().string(from: expectedArguments))
    }

    func test_makeArguments_voiceOverSnapshots() async {
        let file = options.testTargetPath.flatMap({ $0 + "PreviewTests.generated.swift"})!.string as NSString

        for (strategies, argument) in [(["image", "text"], "image|text"), ([], "none")] {
            options.voiceOverSnapshots = strategies

            let expectedArguments = [
                "mainTarget": "\(options.target ?? "")" as NSString,
                "file": file,
                "voiceOverSnapshots": argument as NSString
            ] as [String: NSObject]

            let arguments = await GenerateTestsCommand.makeArguments(for: options)

            XCTAssertEqual(YAMLParser().string(from: arguments), YAMLParser().string(from: expectedArguments))
        }
    }
}
