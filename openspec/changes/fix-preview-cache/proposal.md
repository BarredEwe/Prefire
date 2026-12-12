# Correct incremental Preview discovery

## Why

Prefire 6.6.2 can generate a successful build with the previous set of tests after a configuration-only change.

## What Changes

- Fingerprint the sorted path and content pairs already read by the generator. Separate versioned type entries from Preview entries keyed by the effective inclusion flag.
- Always render with the current template and arguments. Preserve unchanged output files.
- Verify grouped test rosters with a real config through the packaged CLI and both plugin hosts.

## Impact

CLI tests and Playbook share this mechanism. No public API or YAML changes. The first run ignores v3 files. Existing cache directories remain usable.

## Cache boundaries

- Source discovery uses the effective source list. Swift paths and contents feed both parsers. Only macro discovery consumes the effective Preview inclusion flag. Types and Preview models use separate v4 entries.
- Templates, target and imports, snapshot devices, platform, wait settings, accessibility, grouping and snapshot directories affect rendering. The generator compares output bytes on every invocation. A hidden manifest keyed by the test target and output pattern keeps the digests of generated tests independently of the parse cache. Only matching unedited files can be removed. Legacy files without ownership evidence in shared CLI directories are left alone.
- Xcode runs a prebuild command in a versioned output directory. SwiftPM can skip prebuild commands on an incremental build. Both SwiftPM plugins ask the CLI to resolve sources and templates when planning, then declare build commands with those inputs, config files and predictable outputs.
- The built-in tests use one compiler input. Custom templates get separate compiler inputs with empty inactive slots to retain file-level private declarations. The Playbook has a fixed output. Changes to the set of inputs outside the plan (e.g. moving a template to a new directory) can require SwiftPM to replan.
- PreviewCatalog scans its inputs directly. RenderService caches the location of build products by xcodebuild arguments, not Preview discovery or generated tests.

## Verification

Run `swift test` and `swift test -c release` at the root and in PrefireExecutable. After `make binary`, run `PrefireExecutable/IntegrationTests/preview-cache.sh` with each of `cli`, `swiftpm`, and `xcode` (XcodeGen required for the last fixture).
