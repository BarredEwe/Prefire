import Foundation
import PackagePlugin

@main
struct PrefirePlaybookPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        let executable = try context.tool(named: "PrefireBinary").url

        let cachePath = context.pluginWorkDirectoryURL.appending(path: "Cache")
        let outputPath = context.pluginWorkDirectoryURL.appending(path: "Generated")
        let targetPath = String(describing: target.directory)

        var arguments: [String] = [
            "playbook",
            "--output", outputPath.path,
            "--target-path", targetPath,
            "--config", targetPath,
            "--cache-base-path", cachePath.path,
            "--verbose",
        ]

        let sources = (target as? SwiftSourceModuleTarget)?.sourceFiles.filter { $0.type == .source }.map(\.url.path)
        arguments.append(contentsOf: sources ?? [targetPath])

        let configFiles = [URL(filePath: targetPath), context.package.directoryURL]
            .map { $0.appending(path: ".prefire.yml") }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        let environment = ["PACKAGE_DIR": context.package.directoryURL.path(percentEncoded: false)]
        let inputs = try pluginInputs(executable: executable, arguments: arguments, environment: environment)
        return [
            .buildCommand(
                displayName: "Running Prefire",
                executable: executable,
                arguments: arguments,
                environment: environment,
                inputFiles: inputs.files + configFiles,
                outputFiles: [outputPath.appending(path: "PreviewModels.generated.swift")]
            ),
        ]
    }
}

#if canImport(XcodeProjectPlugin)
    import XcodeProjectPlugin

    extension PrefirePlaybookPlugin: XcodeBuildToolPlugin {
        func createBuildCommands(context: XcodeProjectPlugin.XcodePluginContext, target: XcodeProjectPlugin.XcodeTarget) throws -> [PackagePlugin.Command] {
            let executable = try context.tool(named: "PrefireBinary").url

            let cachePath = context.pluginWorkDirectoryURL.appending(path: "Cache")
            let outputPath = context.pluginWorkDirectoryURL.appending(path: "Generated")
            let targetPath = context.xcodeProject.directoryURL.appending(path: target.displayName)

            var arguments: [String] = [
                "playbook",
                "--output", outputPath.path,
                "--target-path", targetPath.path,
                "--config", context.xcodeProject.directoryURL.path,
                "--cache-base-path", cachePath.path,
                "--verbose",
            ]

            let sources = target.inputFiles.filter { $0.type == .source }.map { $0.url.path }
            arguments.append(contentsOf: sources)

            return [
                .prebuildCommand(
                    displayName: "Running Prefire Playbook",
                    executable: executable,
                    arguments: arguments,
                    outputFilesDirectory: outputPath
                ),
            ]
        }
    }
#endif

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
