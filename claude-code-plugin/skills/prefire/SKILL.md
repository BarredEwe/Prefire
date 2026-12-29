---
name: prefire
description: Write and lint SwiftUI #Preview fixtures for Prefire snapshot tests, diagnose generated test visibility and naming failures, and select deterministic visual states. Use for projects with Prefire, .prefire.yml or Prefire-generated tests. For rendering alone use swiftui-preview.
---

# Prefire snapshot previews

## Establish scope

Read the project's `.prefire.yml` and nearby tests. Follow its source roots, opt-in mode, test target, template and recording policy. Check the installed CLI version or the server's tools. Lint requires Prefire 6.7.0 or later.

## Design fixtures

- Give reusable components their own previews when their states vary independently. Keep a screen preview for composition. For a sheet or menu, preview its content directly when that represents the state faithfully.
- Name each fixture by component and state, such as `#Preview("ProfileBadge Empty")`. Spaces and punctuation disappear from generated method names. Keep the remaining characters distinct within the test class.
- Supply stable dates, locale, time zone, data and image fixtures through the project's existing dependencies. Avoid live requests and random values. Preserve the production view hierarchy.
- Generated tests compile in another file. Keep fixture data local to the preview where supported. For shared helpers, use the narrowest access available to the test target. Check module membership and testable imports before changing access. Never expose a private implementation publicly just to pass lint.
- Respect `.prefireEnabled()` and `.prefireIgnored()`. Do not hide a failure by excluding a preview, removing a state or moving UI out of the tested view.

## Verify

1. From the project root call `lint_previews` with `{}` or run `prefire lint --format json`. For local edits use `{"changed":true}` or `prefire lint --changed`. Use a full scan for committed changes. Read the diagnostics even when MCP reports a successful call.
2. Follow file, line and column. For `inaccessible-symbol`, inspect shadowing and conditional compilation before editing. For `duplicate-preview-key`, check same-named source files and their target membership before renaming a file. For `duplicate-test`, find the other generated method with a full scan. Rename the fixture intentionally and check affected baseline paths. Edit source, never generated tests.
3. Rerun lint. For a request to verify behavior, use the project's generation and test commands. Lint cannot prove module access or visual correctness. Use `list_previews` and `render_previews` for focused visual inspection when configured.
4. Review diffs against the intended change. Record or replace baselines only when requested. Report checks run, unresolved diagnostics and any visual states left unverified.
