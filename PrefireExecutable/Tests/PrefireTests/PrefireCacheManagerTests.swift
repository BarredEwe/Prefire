import XCTest
import Foundation
import PathKit
@testable import PrefireCore

final class PrefireCacheManagerTests: XCTestCase {

    func testCacheManagerPersistsAndReloads() async throws {
        let tmp = Path("/tmp/cache_test/\(UUID().uuidString)")
        try tmp.mkpath()
        defer { try? tmp.delete() }

        let file = tmp + "Example.swift"
        try file.write("""
        struct Example {}
        #Preview {
            Text("Hello")
        }
        """)

        let manager = PrefireCacheManager(version: "test-1", cacheBasePath: tmp)

        var parsed = false
        var previewsParsed = false

        // First parse (generates cache)
        let (firstTypes, firstPreviews) = try await manager.loadOrGenerate(
            sources: [(file, try file.read(.utf8))],
            defaultEnabled: true,
            parseTypes: {
                parsed = true
                return [ParsedType(name: "Example", kind: .struct)]
            },
            parsePreviews: {
                previewsParsed = true
                return PreviewLoader.previewModels(from: try file.read(.utf8), filename: "Example", defaultEnabled: true) ?? [:]
            }
        )

        XCTAssertTrue(parsed)
        XCTAssertTrue(previewsParsed)
        XCTAssertEqual(firstPreviews["Example_0"]?.body, "Text(\"Hello\")")

        parsed = false
        previewsParsed = false

        // Second parse (should use cache)
        let (cachedTypes, cachedPreviews) = try await manager.loadOrGenerate(
            sources: [(file, try file.read(.utf8))],
            defaultEnabled: true,
            parseTypes: {
                XCTFail("Should not re-parse types if cache is valid")
                return []
            },
            parsePreviews: {
                XCTFail("Should not re-parse previews if cache is valid")
                return [:]
            }
        )

        XCTAssertEqual(cachedPreviews, firstPreviews)
        XCTAssertEqual(cachedTypes, firstTypes)
        XCTAssertEqual(cachedTypes.first?.name, "Example")

        let (_, disabled) = try await manager.loadOrGenerate(
            sources: [(file, try file.read(.utf8))],
            defaultEnabled: false,
            parseTypes: {
                XCTFail("Preview inclusion does not affect types")
                return []
            },
            parsePreviews: {
                PreviewLoader.previewModels(from: try file.read(.utf8), filename: "Example", defaultEnabled: false) ?? [:]
            }
        )
        XCTAssertTrue(disabled.isEmpty)

        let (restoredTypes, restoredPreviews) = try await manager.loadOrGenerate(
            sources: [(file, try file.read(.utf8))],
            defaultEnabled: true,
            parseTypes: {
                XCTFail("Should reuse types after restoring the setting")
                return []
            },
            parsePreviews: {
                XCTFail("Should reuse previews after restoring the setting")
                return [:]
            }
        )
        XCTAssertEqual(restoredTypes, firstTypes)
        XCTAssertEqual(restoredPreviews, firstPreviews)

        let stamp = try XCTUnwrap(file.url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
        try file.write(#"#Preview { Text("Updated") }"#)
        try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: file.string)

        let (updatedTypes, updatedPreviews) = try await manager.loadOrGenerate(
            sources: [(file, try file.read(.utf8))],
            defaultEnabled: true,
            parseTypes: {
                []
            },
            parsePreviews: {
                PreviewLoader.previewModels(from: try file.read(.utf8), filename: "Example", defaultEnabled: true) ?? [:]
            }
        )

        XCTAssertEqual(updatedPreviews["Example_0"]?.body, "Text(\"Updated\")")
        XCTAssertTrue(updatedTypes.isEmpty)
    }
}
