import Foundation
import PathKit
import PrefireCore

/// Let SwiftPM plan with the exact same configuration decoder and path expansion as generation.
struct PluginInputs: Encodable {
    let sources: [String]
    let templates: [String]

    static func report(sources: [Path], template: Path?) throws -> Bool {
        guard ProcessInfo.processInfo.environment["PREFIRE_PRINT_INPUTS"] == "1" else { return false }
        let files = try PrefireGenerator.sourceFiles(in: sources)
        // SwiftPM can reuse a plan across a YAML switch between sibling templates.
        // Include the other templates of the same kind without tracking unrelated files.
        var templates: Set<String> = []
        if let template {
            templates.insert(template.absolute().string)
            if template.extension == "stencil" {
                for file in try template.parent().children() where file.extension == "stencil" && !file.isDirectory {
                    templates.insert(file.absolute().string)
                }
            }
        }
        let inputs = PluginInputs(sources: files.map { $0.absolute().string }, templates: templates.sorted())
        FileHandle.standardOutput.write(try JSONEncoder().encode(inputs))
        return true
    }
}
