## ADDED Requirements

### Requirement: Incremental preview generation
The generator SHALL produce the same previews and tests as a clean run for current sources and effective configuration through CLI and build plugins.

#### Scenario: Configuration changes without source edits
- **WHEN** preview_default_enabled changes in either direction or returns to its previous value
- **THEN** discovery and generated tests reflect the current setting even with unchanged Swift timestamps

#### Scenario: Stage-specific reuse
- **WHEN** inputs are unchanged or only rendering inputs change
- **THEN** reuse compatible parsed previews and refresh affected output only

#### Scenario: Cache upgrade
- **WHEN** an incompatible cache exists
- **THEN** rebuild automatically using deterministic stage-specific inputs

#### Scenario: An ungrouped file loses its last included Preview
- **WHEN** a configuration change removes a generated test file from the output set
- **THEN** remove obsolete Prefire output while preserving unrelated and manually edited files

#### Scenario: SwiftPM reuses the build plan
- **WHEN** an existing configuration or its configured template changes
- **THEN** the SwiftPM build command refreshes the compiler input with the current set of tests without a clean build

#### Scenario: Release verification
- **WHEN** independent review and regression checks have completed
- **THEN** merge the reviewed change via PR, publish 6.6.3 through the repository release workflow and verify the tag and downloadable artifacts

#### Scenario: Output ownership and cache loss
- **WHEN** two test targets share an output directory, or the parse cache is lost
- **THEN** remove only unmodified, previously recorded outputs belonging to this generator invocation's target, including nested placeholder paths

#### Scenario: Custom SwiftPM inputs
- **WHEN** templates use file-private declarations, legacy list syntax, or sources outside the tested target
- **THEN** retain file boundaries and track the effective config, template and source inputs
