@testable import Prefire
import ImageIO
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
        XCTAssertEqual(message, "Compare     \(report.absoluteString)")
        try FileManager.default.removeItem(at: actual)
        try FileManager.default.removeItem(at: reference)
        let html = try String(contentsOf: report, encoding: .utf8)
        XCTAssertTrue(html.contains("Auth &amp; &lt;Card&gt;.2.png"))
        XCTAssertTrue(html.contains("base64,YmVmb3Jl"))
        XCTAssertTrue(html.contains("base64,YWZ0ZXI="))
        XCTAssertFalse(html.contains(root.path))
    }

    func testPreviewPreservesSharedScaleAndLimitsLargeSnapshots() throws {
        func png(width: Int, height: Int) throws -> Data {
            let context = try XCTUnwrap(CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ))
            let data = NSMutableData()
            let output = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
            CGImageDestinationAddImage(output, try XCTUnwrap(context.makeImage()), nil)
            XCTAssertTrue(CGImageDestinationFinalize(output))
            return data as Data
        }
        let left = try png(width: 2160, height: 20)
        let right = try png(width: 300, height: 400)
        let pngData = try XCTUnwrap(PrefireSnapshotFailure.preview(original: left, result: right))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(pngData as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.width, 2232)
        XCTAssertEqual(image.height, 308)
        XCTAssertNil(PrefireSnapshotFailure.preview(original: left, result: Data()))
    }

    func testMissingInputDoesNotAdvertiseReport() {
        let message = PrefireSnapshotFailure.comparison(reference: "/missing/1.png", actual: "/missing/2.png")
        XCTAssertTrue(message.contains("could not create"))
        XCTAssertFalse(message.contains(".html"))
    }
}
