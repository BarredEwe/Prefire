import Prefire
import XCTest

final class PrefireSnapshotFailureTests: XCTestCase {
    func testComparisonUsesExactPairAndSurvivesMovingTheReport() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let reference = root.appendingPathComponent("Ref #1/Auth & <Card>.2.png")
        let actual = root.appendingPathComponent("Artifacts/Auth & <Card>.2.png")
        for file in [reference, actual] {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        try Data("before".utf8).write(to: reference)
        try Data("after".utf8).write(to: actual)
        let message = PrefireSnapshotFailure.comparison(reference: reference.path, actual: actual.path)
        let report = actual.appendingPathExtension("html")
        for url in [reference, actual, report] {
            XCTAssertTrue(message.contains(url.absoluteString))
        }
        try FileManager.default.removeItem(at: actual)
        try FileManager.default.removeItem(at: reference)
        let html = try String(contentsOf: report, encoding: .utf8)
        XCTAssertTrue(html.contains("Auth &amp; &lt;Card&gt;.2.png"))
        XCTAssertTrue(html.contains("base64,YmVmb3Jl"))
        XCTAssertTrue(html.contains("base64,YWZ0ZXI="))
        XCTAssertFalse(html.contains(root.path))
    }

    func testMissingInputDoesNotAdvertiseReport() {
        let message = PrefireSnapshotFailure.comparison(reference: "/missing/1.png", actual: "/missing/2.png")
        XCTAssertTrue(message.contains("could not create"))
        XCTAssertFalse(message.contains(".html"))
    }
}
