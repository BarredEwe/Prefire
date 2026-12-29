import CryptoKit
import Foundation
import PathKit

public enum PrefireGenerator {
    nonisolated(unsafe) static var startTime = Date()

    public static func generate(
        version: String,
        sources: [Path],
        output: Path,
        arguments: [String: NSObject],
        inlineTemplate: String,
        defaultEnabled: Bool,
        cacheDir: Path? = nil,
        useGroupedSnapshots: Bool
    ) async throws {
        _ = try await generateFiles(
            version: version,
            sources: sources,
            output: output,
            arguments: arguments,
            inlineTemplate: inlineTemplate,
            defaultEnabled: defaultEnabled,
            cacheDir: cacheDir,
            useGroupedSnapshots: useGroupedSnapshots
        )
    }

    package static func generateFiles(
        version: String,
        sources: [Path],
        output: Path,
        arguments: [String: NSObject],
        inlineTemplate: String,
        defaultEnabled: Bool,
        cacheDir: Path? = nil,
        useGroupedSnapshots: Bool,
        owner: String = ""
    ) async throws -> [Path] {
        startTime = Date()

        let swiftFiles = try sourceFiles(in: sources)
        let outputs = GeneratedTestOutputs(pattern: output, owner: owner)
        guard !swiftFiles.isEmpty else {
            try outputs?.reconcile([:])
            Logger.info("No Swift sources found to process.")
            return []
        }

        let fileContents: [(Path, String)] = try swiftFiles.map { ($0, try $0.read(.utf8)) }

        let manager = PrefireCacheManager(version: version, cacheBasePath: cacheDir)
        let (types, previews) = try await manager.loadOrGenerate(
            sources: fileContents,
            defaultEnabled: defaultEnabled,
            parseTypes: {
                Logger.info("🧩 Parsing Swift files...")
                return TypeScanner.merge(fileContents.map { TypeScanner.scan(contents: $0.1) })
            },
            parsePreviews: {
                Logger.info("🔍 Extracting #Preview bodies...")
                var result: [String: RawPreviewModel] = [:]
                for (path, content) in fileContents {
                    guard content.contains("#Preview") else { continue }
                    if let models = PreviewLoader.previewModels(
                        from: content,
                        filename: path.lastComponentWithoutExtension,
                        defaultEnabled: defaultEnabled
                    ) {
                        result.merge(models) { current, _ in current }
                    }
                }
                return result
            }
        )

        let previewModels = previews
            .sorted { $0.key > $1.key }
            .compactMap { entry -> [String: Any?]? in
                var dict = entry.value.makeStencilDict()
                // Add the source filename for ungrouped generation
                dict["sourceFileName"] = extractFileNameFromKey(entry.key)
                return dict
            }

        let context = StencilContext(graph: TypeGraph(types: types))

        let generated: [Path]
        if useGroupedSnapshots {
            // Generate one file with all previews
            var arguments = arguments
            arguments["previewsMacrosDict"] = previewModels as NSArray
            
            // For grouped snapshots, replace {PREVIEW_FILE_NAME} with "Preview" to maintain current class name
            let customizedTemplate = inlineTemplate.replacingOccurrences(of: "{PREVIEW_FILE_NAME}", with: "Preview")
            
            let data = try renderAndWrite(context: context, inlineTemplate: customizedTemplate, output: output, arguments: arguments)
            generated = [output]
            try outputs?.reconcile(["Preview": Data(SHA256.hash(data: data))])
        } else {
            // Generate one file per source file containing previews
            let files = try generateUngroupedFiles(
                previewModels: previewModels,
                context: context,
                inlineTemplate: inlineTemplate,
                output: output,
                arguments: arguments
            )
            generated = files.keys.sorted().map { replacePreviewFileName(in: output, with: $0) }
            try outputs?.reconcile(files)
        }

        Logger.info("✅ Generation completed in \(startTime.distance(to: Date()).formatted())")
        return generated
    }
    
    package static func sourceFiles(in sources: [Path]) throws -> [Path] {
        var discovered: Set<Path> = []
        for path in sources {
            if path.isDirectory {
                discovered.formUnion(try path.recursiveChildren().filter { $0.extension == "swift" })
            } else if path.extension == "swift" {
                discovered.insert(path)
            }
        }
        return discovered.sorted { $0.string < $1.string }
    }

    private static func generateUngroupedFiles(
        previewModels: [[String: Any?]],
        context: StencilContext,
        inlineTemplate: String,
        output: Path,
        arguments: [String: NSObject]
    ) throws -> [String: Data] {
        var files: [String: Data] = [:]
        // Group preview models by their source file name
        let groupedByFile = Dictionary(grouping: previewModels) { previewModel -> String in
            return previewModel["sourceFileName"] as? String ?? "Unknown"
        }
        
        Logger.info("📝 Generating \(groupedByFile.count) separate test files...")
        
        for (fileName, models) in groupedByFile {
            guard fileName != "Unknown" else { continue }
            
            // Replace the placeholder in the output path
            let outputPath = replacePreviewFileName(in: output, with: fileName)
            
            var fileArguments = arguments
            fileArguments["previewsMacrosDict"] = models as NSArray

            // Resolve the placeholder in any string-valued arguments so values like the
            // `file` path (used by SnapshotTesting to derive the per-class `__Snapshots__`
            // folder) point at the per-source generated file rather than a literal placeholder.
            for (key, value) in fileArguments {
                guard let stringValue = value as? NSString,
                      stringValue.contains("{PREVIEW_FILE_NAME}") else { continue }
                let resolved = (stringValue as String).replacingOccurrences(of: "{PREVIEW_FILE_NAME}", with: fileName)
                fileArguments[key] = resolved as NSString
            }

            // Replace the placeholder in the template as well
            let customizedTemplate = inlineTemplate.replacingOccurrences(of: "{PREVIEW_FILE_NAME}", with: fileName)
            
            Logger.info("🖋 Rendering template for \(fileName)...")
            let data = try renderAndWrite(
                context: context,
                inlineTemplate: customizedTemplate,
                output: outputPath,
                arguments: fileArguments
            )
            files[fileName] = Data(SHA256.hash(data: data))
        }
        return files
    }
    
    private static func extractFileNameFromKey(_ key: String) -> String {
        // Key format is "FileName_index", extract just the file name part
        let components = key.components(separatedBy: "_")
        guard !components.isEmpty else { return key }
        
        // If the last component is a number, it's likely an index
        if components.count > 1 && Int(components.last!) != nil {
            return components.dropLast().joined(separator: "_")
        }
        
        return key
    }
    
    private static func replacePreviewFileName(in path: Path, with fileName: String) -> Path {
        let pathString = path.string
        let updatedPath = pathString.replacingOccurrences(of: "{PREVIEW_FILE_NAME}", with: fileName)
        return Path(updatedPath)
    }

    private static func renderAndWrite(
        context: StencilContext,
        inlineTemplate: String,
        output: Path,
        arguments: [String: NSObject]
    ) throws -> Data {
        Logger.info("🖋 Rendering template...")
        let rendered = try TemplateRenderer.render(
            template: inlineTemplate,
            context: context.dictionary(arguments: arguments)
        )

        let data = Data(rendered.utf8)
        if output.exists, (try? output.read()) == data {
            Logger.info("✅ Output unchanged, keeping file: \(output)")
            return data
        }

        Logger.info("💾 Writing to file: \(output)")
        try output.parent().mkpath()
        try output.write(rendered)
        return data
    }
}

private extension Path {
    var lastComponentWithoutExtension: String {
        self.lastComponent.components(separatedBy: ".").dropLast().joined(separator: ".")
    }
}

/// Ownership must survive a parse-cache purge. Store only source basenames and
/// reconstruct paths from the current invocation, never from a saved absolute path.
private struct GeneratedTestOutputs {
    let pattern: Path
    let manifest: Path

    init?(pattern: Path, owner: String) {
        let template = "{PREVIEW_FILE_NAME}Tests.generated.swift"
        guard [template, "PreviewTests.generated.swift"].contains(pattern.lastComponent) else { return nil }
        self.pattern = pattern.parent().absolute() + template
        var root = self.pattern.parent()
        while root.string.contains("{PREVIEW_FILE_NAME}") { root = root.parent() }
        let identity = self.pattern.string + "\0" + owner
        let key = SHA256.hash(data: Data(identity.utf8)).map { String(format: "%02x", $0) }.joined()
        manifest = root + ".prefire-outputs-\(key).json"
    }

    func reconcile(_ current: [String: Data]) throws {
        let previous = manifest.exists
            ? try JSONDecoder().decode([String: Data].self, from: Data(contentsOf: manifest.url))
            : [:]
        guard previous != current else { return }

        for (name, digest) in previous where current[name] == nil {
            guard !name.contains("/"), !["", ".", ".."].contains(name) else { continue }
            let file = Path(pattern.string.replacingOccurrences(of: "{PREVIEW_FILE_NAME}", with: name))
            guard file.exists, !file.isSymlink else { continue }
            let root = manifest.parent().url.resolvingSymlinksInPath().path
            guard file.url.resolvingSymlinksInPath().path.hasPrefix(root + "/") else { continue }
            let data = try Data(contentsOf: file.url)
            guard Data(SHA256.hash(data: data)) == digest else { continue }
            try file.delete()
        }

        try JSONEncoder().encode(current).write(to: manifest.url, options: .atomic)
    }
}
