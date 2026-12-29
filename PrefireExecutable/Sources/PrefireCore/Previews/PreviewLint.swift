import Foundation
import PathKit
import SwiftParser
import SwiftSyntax

public struct PreviewDiagnostic: Codable, Equatable, Sendable {
    public let file: String
    public let line: Int
    public let column: Int
    public let rule: String
    public let message: String
    public var severity = "error"

    public var text: String { "\(file):\(line):\(column): \(severity): \(message) [\(rule)]" }
}

public struct PreviewLintConfiguration: Sendable {
    public var projectDirectory: URL
    public var sources: [String]
    public var previewDefaultEnabled: Bool
    public var useGroupedSnapshots: Bool
    public var testsHaveDefaultNames: Bool

    public init(sources: [String], projectDirectory: URL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
                previewDefaultEnabled: Bool = true,
                useGroupedSnapshots: Bool = true, testsHaveDefaultNames: Bool = true) {
        self.projectDirectory = projectDirectory
        self.sources = sources
        self.previewDefaultEnabled = previewDefaultEnabled
        self.useGroupedSnapshots = useGroupedSnapshots
        self.testsHaveDefaultNames = testsHaveDefaultNames
    }
}

public enum PreviewLint {
    public static func check(_ configuration: PreviewLintConfiguration, changed: Bool = false) throws -> [PreviewDiagnostic] {
        let selection = try changed ? changedFiles(in: configuration.projectDirectory) : nil
        // Git and Foundation can spell the same macOS path /private/var or /var.
        func isSelected(_ path: String) -> Bool {
            guard let selection else { return true }
            return selection.contains(URL(fileURLWithPath: path).resolvingSymlinksInPath().path)
        }
        var files = Set<Path>()
        for source in configuration.sources {
            let path = Path(source).absolute().normalize()
            guard path.exists else { throw Failure("Source does not exist: \(path)") }
            if path.isDirectory {
                files.formUnion(PreviewCatalog.swiftFiles(in: path))
            } else if path.extension == "swift" {
                files.insert(path)
            }
        }

        var diagnostics: [PreviewDiagnostic] = []
        var keys: [String: [PreviewDiagnostic]] = [:]
        var methods: [String: [PreviewDiagnostic]] = [:]
        for file in files.sorted(by: { $0.string < $1.string }) {
            let selected = isSelected(file.string)
            // Even ungrouped previews share generator keys across files.
            let source: String = try file.read(.utf8)
            guard source.contains("#Preview") else { continue }
            let tree = Parser.parse(source: source)
            guard let previews = PreviewLoader.rawPreviews(
                from: source, defaultEnabled: configuration.previewDefaultEnabled, tree: tree
            ) else { continue }
            let locations = SourceLocationConverter(fileName: file.string, tree: tree)
            let symbols = selected ? fileScopedSymbols(tree.statements) : [:]
            for (index, preview) in previews.enumerated() {
                if !symbols.isEmpty {
                    let references = PreviewReferences(viewMode: .sourceAccurate)
                    references.walk(preview.node)
                    for token in references.names {
                        guard let access = symbols[token.text] else { continue }
                        let location = locations.location(for: token.positionAfterSkippingLeadingTrivia)
                        diagnostics.append(PreviewDiagnostic(
                            file: file.string, line: location.line, column: location.column,
                            rule: "inaccessible-symbol",
                            message: "'\(token.text)' is \(access) in this file. Move it into the preview or make it accessible to generated tests."
                        ))
                    }
                }
                let base = file.lastComponentWithoutExtension
                let key = "\(base)_\(index)"
                let start = locations.location(for: preview.node.positionAfterSkippingLeadingTrivia)
                keys[key, default: []].append(PreviewDiagnostic(
                    file: file.string, line: preview.line, column: start.column,
                    rule: "duplicate-preview-key",
                    message: "Files named \(base).swift share the preview key \(key). Rename one source file to avoid losing a preview."
                ))
                guard configuration.testsHaveDefaultNames else { continue }
                let model = preview.model(key: key)
                let type = configuration.useGroupedSnapshots ? "PreviewTests" : "\(base)Tests"
                let method = "\(type).test_\(model.componentTestName)_Preview"
                methods[method, default: []].append(PreviewDiagnostic(
                    file: file.string, line: preview.line, column: start.column,
                    rule: "duplicate-test", message: "Multiple previews generate \(method). Give each preview a distinct name."
                ))
            }
        }
        for group in Array(keys.values) + methods.values where group.count > 1 {
            diagnostics += group.filter { isSelected($0.file) }
        }
        return diagnostics.sorted { ($0.file, $0.line, $0.column, $0.rule) < ($1.file, $1.line, $1.column, $1.rule) }
    }

    private static func fileScopedSymbols(_ statements: CodeBlockItemListSyntax) -> [String: String] {
        var symbols: [String: String] = [:]
        for statement in statements {
            if let conditional = statement.item.as(IfConfigDeclSyntax.self) {
                for clause in conditional.clauses {
                    if case let .statements(items) = clause.elements {
                        symbols.merge(fileScopedSymbols(items)) { first, _ in first }
                    }
                }
            }
            guard let declaration = statement.item.as(DeclSyntax.self),
                  let modifiers = declaration.asProtocol(WithModifiersSyntax.self)?.modifiers,
                  let access = modifiers.first(where: {
                      $0.detail == nil && ["private", "fileprivate"].contains($0.name.text)
                  }) else { continue }
            if let named = declaration.asProtocol(NamedDeclSyntax.self) {
                symbols[named.name.text] = access.name.text
            } else if let variable = declaration.as(VariableDeclSyntax.self) {
                for binding in variable.bindings {
                    if let name = binding.pattern.as(IdentifierPatternSyntax.self) {
                        symbols[name.identifier.text] = access.name.text
                    }
                }
            }
        }
        return symbols
    }

    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    private static func changedFiles(in directory: URL) throws -> Set<String> {
        func git(_ arguments: [String]) throws -> [String] {
            let process = Process()
            process.currentDirectoryURL = directory
            process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw Failure("--changed requires a Git working tree.") }
            return data.split(separator: 0).map { String(decoding: $0, as: UTF8.self) }
        }
        let root = try git(["rev-parse", "--show-toplevel"]).joined().trimmingCharacters(in: .newlines)
        let staged = try git(["diff", "--cached", "--name-only", "--diff-filter=ACMRT", "-z"])
        let working = try git(["ls-files", "--full-name", "-mo", "--exclude-standard", "-z", "--", ":/"])
        return Set((staged + working).filter { $0.hasSuffix(".swift") }.map {
            URL(fileURLWithPath: (Path(root) + $0).string).resolvingSymlinksInPath().path
        })
    }
}

/// Ignore member names and locally bound identifiers. This is a syntactic check, not type resolution.
private final class PreviewReferences: SyntaxVisitor {
    var names: [TokenSyntax] = []
    private var scopes: [Set<String>] = []

    override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
        scopes.append([])
        return .visitChildren
    }

    override func visitPost(_ node: ClosureExprSyntax) { scopes.removeLast() }

    override func visit(_ node: CodeBlockSyntax) -> SyntaxVisitorContinueKind {
        scopes.append([])
        return .visitChildren
    }

    override func visitPost(_ node: CodeBlockSyntax) { scopes.removeLast() }

    private func bind(_ token: TokenSyntax) {
        guard !scopes.isEmpty else { return }
        scopes[scopes.count - 1].insert(token.text)
    }

    override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
        if node.parent?.as(MemberAccessExprSyntax.self)?.declName.id != node.id,
           !scopes.contains(where: { $0.contains(node.baseName.text) }) {
            names.append(node.baseName)
        }
        return .visitChildren
    }

    override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
        names.append(node.name)
        return .visitChildren
    }

    override func visitPost(_ node: PatternBindingSyntax) {
        if let pattern = node.pattern.as(IdentifierPatternSyntax.self) { bind(pattern.identifier) }
    }

    override func visit(_ node: ClosureShorthandParameterSyntax) -> SyntaxVisitorContinueKind {
        bind(node.name)
        return .visitChildren
    }

    override func visit(_ node: ClosureParameterSyntax) -> SyntaxVisitorContinueKind {
        bind(node.secondName ?? node.firstName)
        return .visitChildren
    }
}
