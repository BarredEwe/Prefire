import Foundation
import PackagePlugin

@main
struct PrefireTestsPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let executable = try context.tool(named: "PrefireBinary").url

        let cachePath = context.pluginWorkDirectoryURL.appending(path: "Cache")
        let outputPath = context.pluginWorkDirectoryURL.appending(path: "v4/Generated")

        guard let testedTarget = try TestedTargetFinder.findTestedTarget(for: target) else {
            throw "❌ Prefire error: Cannot find target for testing. Please use `.prefire.yml` and set `target:` field."
        }

        var arguments: [String] = [
            "tests",
            "--target", testedTarget.name,
            "--test-target", target.name,
            "--output", outputPath.path,
            "--test-target-path", String(describing: target.directory),
            "--config", testedTarget.directoryURL.path,
            "--cache-base-path", cachePath.path,
            "--verbose",
        ]

        let sources = testedTarget.sourceFiles.filter { $0.type == .source }.map(\.url)
        arguments.append(contentsOf: sources.map(\.path))

        // SwiftPM can reuse a build plan without running prebuild commands again.
        // Declare a stable compiler input even when the number of per-source tests changes.
        let compiledTests = context.pluginWorkDirectoryURL.appending(path: "CompilerInputs")
        let configFiles = [
            URL(filePath: String(describing: target.directory)),
            testedTarget.directoryURL,
            context.package.directoryURL,
        ].map { $0.appending(path: ".prefire.yml") }.filter { FileManager.default.fileExists(atPath: $0.path) }

        var environment = [
            "PREFIRE_SWIFTPM_TESTS": compiledTests.path(percentEncoded: false),
            "TARGET_DIR": String(describing: target.directory),
            "PACKAGE_DIR": context.package.directoryURL.path(percentEncoded: false),
        ]

        let inputs = try pluginInputs(executable: executable, arguments: arguments, environment: environment)
        // A config edit can enable a custom template without triggering a new plan.
        let count = configFiles.isEmpty ? 1 : max(1, inputs.sources.count)
        environment["PREFIRE_SWIFTPM_FILE_COUNT"] = String(count)
        let outputs = (0..<count).map { compiledTests.appending(path: "PrefireTests_\($0).generated.swift") }

        return [
            .buildCommand(
                displayName: "Running Prefire",
                executable: executable,
                arguments: arguments,
                environment: environment,
                inputFiles: inputs.files + configFiles,
                outputFiles: outputs
            ),
        ]
    }
}

#if canImport(XcodeProjectPlugin)
    import XcodeProjectPlugin

    extension PrefireTestsPlugin: XcodeBuildToolPlugin {
        func createBuildCommands(context: XcodeProjectPlugin.XcodePluginContext, target: XcodeProjectPlugin.XcodeTarget) throws -> [PackagePlugin.Command] {
            let executable = try context.tool(named: "PrefireBinary").url

            let cacheURL = context.pluginWorkDirectoryURL.appending(path: "Cache")
            let outputURL = context.pluginWorkDirectoryURL.appending(path: "v4/Generated")
            let testTargetConfig = TestedTargetFinder.testTargetConfig(for: target, project: context.xcodeProject)
            let testTargetURL = testTargetConfig?.deletingLastPathComponent()
                ?? context.xcodeProject.directoryURL.appending(path: target.displayName)

            guard let testedTarget = try TestedTargetFinder.findTestedTarget(
                for: target,
                testTargetConfig: testTargetConfig,
                project: context.xcodeProject
            ) else {
                throw "Prefire cannot find target for testing. Please, use `.prefire.yml` file, for providing `Target Name`"
            }

            var arguments: [String] = [
                "tests",
                "--target", testedTarget.displayName,
                "--test-target", target.displayName,
                "--output", outputURL.path,
                "--test-target-path", testTargetURL.path,
                "--config", context.xcodeProject.directoryURL.path,
                "--cache-base-path", cacheURL.path,
                "--verbose",
            ]

            let sources = testedTarget.inputFiles.filter { $0.type == .source }.map(\.url.path)
            arguments.append(contentsOf: sources)

            let environment = [
                "PROJECT_DIR": context.xcodeProject.directoryURL.path(percentEncoded: false),
            ]

            return [
                .prebuildCommand(
                    displayName: "Running Prefire Tests",
                    executable: executable,
                    arguments: arguments,
                    environment: environment,
                    outputFilesDirectory: outputURL
                ),
            ]
        }
    }
#endif

extension String: @retroactive LocalizedError {
    public var errorDescription: String? { return self }
}

private struct PluginInputs: Decodable {
    let sources: [String]
    let templates: [String]

    var files: [URL] {
        (sources + templates).map { URL(filePath: $0) }
    }
}

private func pluginInputs(executable: URL, arguments: [String], environment: [String: String]) throws -> PluginInputs {
    let process = Process()
    process.executableURL = executable
    process.arguments = arguments.filter { $0 != "--verbose" }
    process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, value in value }
    process.environment?["PREFIRE_PRINT_INPUTS"] = "1"
    let pipe = Pipe()
    process.standardOutput = pipe
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw NSError(domain: "Prefire", code: Int(process.terminationStatus),
                      userInfo: [NSLocalizedDescriptionKey: "Failed to resolve Prefire build inputs"])
    }
    return try JSONDecoder().decode(PluginInputs.self, from: data)
}
