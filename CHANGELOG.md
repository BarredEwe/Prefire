# Changelog

## 6.7.0

- Check SwiftUI preview references and duplicate generated test methods with `prefire lint`, `--changed` and `--format json`.
- Use the new `lint_previews` MCP tool without a render scheme and the official `prefire` skill for snapshot fixtures.

## 6.6.4

- Prefire and PrefireVoiceOver now include SwiftPM privacy manifests declaring `systemUptime` for local timers and timeouts (reason `35F9.1`). Snapshot and VoiceOver wait behavior is unchanged.

## 6.6.3

- Fixed stale snapshot tests and Playbook previews after changing `preview_default_enabled` in `.prefire.yml`. The CLI and build plugins automatically ignore incompatible parse caches.
- Reuse parsed types across preview inclusion changes and reuse both parse results when only templates or rendering settings change. Source edits now invalidate cached results even when file modification times are preserved.
- Remove obsolete grouped and per-source test files when the generated set changes, preserving manually modified files.
- SwiftPM now tracks configuration and template edits during incremental builds. Custom test templates retain separate Swift files so private declarations stay isolated.
