## Verification

- 171 SwiftPM executable tests passed, including visibility, marker selection, generated names, changed files and MCP.
- A temporary Git repository verified text, JSON, staged/unstaged/untracked paths and matching MCP diagnostics without a scheme. A configured source root with explicit opt-in excluded other previews.
- Example/Shared returned no lint findings. No app build or simulator runs.
- The release executable contains arm64 and x86_64. CLI and MCP ran locally on Apple silicon. The packaged MCPB passed manifest validation and its SHA-256 matches server.json.
- The skill passed quick_validate. No publication or global installation.

The syntax-only rules do not infer module ownership or require previews for every view.

## Independent review

Fixed project selection for CLI and MCP launched outside the project, including macOS Git path aliases. Scoped local bindings to their closures and blocks. Added duplicate generator key detection for same-named files. All 173 executable tests passed. A stdio MCP invocation from an unrelated directory reported the changed project file and rejected a missing explicit configuration.

Release automation owns the version bump, universal binary and final registry checksum.
