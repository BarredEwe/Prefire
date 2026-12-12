# Changelog

## 6.6.3

- Fixed stale snapshot tests and Playbook previews after changing `preview_default_enabled` in `.prefire.yml`. The CLI and build plugins automatically ignore incompatible parse caches.
- Reuse parsed types across preview inclusion changes and reuse both parse results when only templates or rendering settings change. Source edits now invalidate cached results even when file modification times are preserved.
- Remove obsolete grouped and per-source test files when the generated set changes, preserving manually modified files.
- SwiftPM now tracks configuration and template edits during incremental builds. Custom test templates retain separate Swift files so private declarations stay isolated.
