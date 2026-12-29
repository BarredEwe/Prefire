## ADDED Requirements
### Requirement: Preview lint
Prefire SHALL inspect selected macro previews using generation settings, report file-scoped references and duplicate generated names with source locations, and support text, JSON and changed files.
#### Scenario: An ignored preview uses a private helper
- **WHEN** generation excludes the macro
- **THEN** lint skips it too
#### Scenario: CI checks a changed file
- **WHEN** an active preview references a private file-level type
- **THEN** lint reports the reference and exits nonzero
### Requirement: Agent support
Prefire SHALL expose the same diagnostics over MCP and document the workflow in a portable skill.
#### Scenario: An agent checks previews
- **WHEN** the agent calls the lint tool
- **THEN** it receives structured diagnostics without building or recording snapshots

### Requirement: Release verification
Prefire 6.7.0 SHALL ship reviewed lint behavior in the CLI and MCP bundle with the official skill in the repository.
#### Scenario: Release after review
- **WHEN** independent review and regression tests finish
- **THEN** the tagged release provides matching versioned artifacts and the MCP checksum is verified
