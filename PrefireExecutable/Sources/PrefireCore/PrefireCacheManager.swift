import Foundation
import CryptoKit
import PathKit

struct PrefireCacheManager {
    private let version: String
    private let cacheBasePath: Path?

    init(version: String, cacheBasePath: Path? = nil) {
        self.version = version
        self.cacheBasePath = cacheBasePath
    }

    func loadOrGenerate(
        sources: [(Path, String)],
        defaultEnabled: Bool,
        parseTypes: () throws -> [ParsedType],
        parsePreviews: () async throws -> [String: RawPreviewModel]
    ) async throws -> (types: [ParsedType], previews: [String: RawPreviewModel]) {
        // PrefireGenerator supplies the same sorted, immutable inputs to both parsers.
        let dir = Path.cachesDir(sourcePath: sources.first?.0 ?? .current, basePath: cacheBasePath)
        let key = "\(version)-v4-\(fingerprint(for: sources))"
        let types = try await cached(at: dir + "\(key).types.json", generate: parseTypes)
        let previews = try await cached(at: dir + "\(key)-\(defaultEnabled).previews.json", generate: parsePreviews)
        return (types, previews)
    }

    private func cached<Value: Codable>(at file: Path, generate: () async throws -> Value) async throws -> Value {
        if file.exists {
            do {
                let value = try JSONDecoder().decode(Value.self, from: Data(contentsOf: file.url))
                Logger.info("✅ Loaded from cache: \(file.lastComponent)")
                return value
            } catch {
                Logger.warning("⚠️ Failed to read \(file.lastComponent): \(error)")
            }
        }

        let value = try await generate()
        try file.parent().mkpath()
        try JSONEncoder().encode(value).write(to: file.url, options: .atomic)
        return value
    }

    private func fingerprint(for sources: [(Path, String)]) -> String {
        var hasher = SHA256()
        for (path, contents) in sources {
            // Hash the bytes already read for parsing, even if an edit preserved the mtime.
            hasher.update(field: path.string)
            hasher.update(field: contents)
        }
        return hasher.finalize().hexString
    }
}

private extension SHA256 {
    mutating func update(field: String) {
        let bytes = field.utf8
        withUnsafeBytes(of: UInt64(bytes.count).bigEndian) { update(bufferPointer: $0) }
        update(data: Data(bytes))
    }
}

private extension Digest {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined()
    }
}

extension Path {
    /// User caches directory, the root Prefire writes its parse cache into.
    static var defaultBaseCachePath: Path {
        let paths = NSSearchPathForDirectoriesInDomains(.cachesDirectory, .userDomainMask, true)
        return Path(paths[0])
    }

    static func cachesDir(
        sourcePath: Path,
        basePath: Path? = nil,
        createIfMissing: Bool = true
    ) -> Path {
        let root = (basePath ?? defaultBaseCachePath) + "PrefireCache"
        let dir = root + sourcePath.absolute().sha256prefix(8)
        if createIfMissing, !dir.exists { try? dir.mkpath() }
        return dir
    }

    fileprivate func sha256prefix(_ length: Int) -> String {
        let digest = SHA256.hash(data: Data(string.utf8))
        return digest.hexString.prefix(length).description
    }
}
