@preconcurrency import ArgumentParser
import Foundation
import PrefireCore

extension Prefire {
    struct Lint: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Check #Preview declarations before generating snapshot tests."
        )

        enum Format: String, ExpressibleByArgument { case text, json }

        @Option(help: "Path to .prefire.yml.")
        var config: String?
        @Option(name: .customLong("source"), help: "Swift file or directory. Repeat to override configured test sources.")
        var sources: [String] = []
        @Option(help: "Diagnostic output format.")
        var format: Format = .text
        @Flag(help: "Report only staged, modified and untracked files in the current Git repository.")
        var changed = false

        func run() throws {
            Logger.output = .standardError
            Logger.level = .warnings
            let (_, configuration) = try PreviewLintConfiguration.load(path: config, sources: sources)
            let diagnostics = try PreviewLint.check(configuration, changed: changed)
            switch format {
            case .text:
                for diagnostic in diagnostics { print(diagnostic.text) }
            case .json:
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
                print(String(decoding: try encoder.encode(diagnostics), as: UTF8.self))
            }
            if !diagnostics.isEmpty { throw ExitCode.failure }
        }
    }
}

extension PreviewLintConfiguration {
    static func load(path: String?, sources: [String]) throws -> (Config?, Self) {
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        let file = path.map { path -> URL in
            let url = URL(fileURLWithPath: path.removingPercentEncoding ?? path)
            return url.hasDirectoryPath ? url.appendingPathComponent(".prefire.yml") : url
        }
        let root = file?.deletingLastPathComponent() ?? cwd
        let environment = RenderSetupOptions.environment(config: file?.path)
        let config: Config?
        if let file {
            let contents = try String(contentsOf: file, encoding: .utf8)
            config = ConfigDecoder().decode(from: contents, env: environment)
        } else {
            config = Config.load(from: nil, testTargetPath: nil, env: environment)
        }
        let configured = config?.tests.sources?.map { URL(fileURLWithPath: $0, relativeTo: root).standardizedFileURL.path }
        let settings = Self(
            sources: sources.isEmpty ? configured ?? [root.path] : sources,
            projectDirectory: root,
            previewDefaultEnabled: config?.tests.previewDefaultEnabled ?? true,
            useGroupedSnapshots: config?.tests.useGroupedSnapshots ?? true,
            testsHaveDefaultNames: config?.tests.template == nil
        )
        return (config, settings)
    }
}
