## 🤖 Letting AI agents see SwiftUI

An agent that changes a SwiftUI view can't see the result. Xcode Previews can render it, but
through Xcode only, on whatever device the canvas has, and a canvas that is stale or crashed shows
the old code. Prefire already renders every preview in its snapshot tests, built anew and on the
devices you name, so it can show them to an agent, or to you, as plain PNG files:

- `prefire render` builds the app and writes previews as images, with a JSON record of each one.
- `prefire mcp` serves the same as an [MCP](https://modelcontextprotocol.io) server, so an agent
  renders previews and gets the images back in the conversation.
- `prefire board` lays the last render out as an HTML flow board, grouped by `previewUserStory`.

Rendering runs the generated snapshot tests (`prefire tests`) in render mode: instead of comparing
each preview with its reference image, the tests write it into a directory. Reference images are
neither compared nor changed.

### Setup

Generate the snapshot tests as usual, then tell Prefire how to run them in `.prefire.yml`:

```yaml
test_configuration:
  target: MyApp
  sources:
    - ${PROJECT_DIR}/Sources/

render_configuration:
  scheme: MyApp                    # scheme that runs the snapshot tests (required)
  workspace: MyApp.xcworkspace     # or `project: MyApp.xcodeproj`
  destination: platform=iOS Simulator,name=iPhone 16
  test_target: MyAppSnapshotTests  # lets only the tests of the previews asked for run
  output_dir: .prefire/render
```

| Key           | Description                                                                                                                                                         |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `scheme`      | Scheme whose test action includes the generated snapshot tests. Required.                                                                                           |
| `workspace`   | `.xcworkspace` to build. Optional.                                                                                                                                  |
| `project`     | `.xcodeproj` to build, when there is no workspace. Optional.                                                                                                        |
| `destination` | `-destination` of `xcodebuild`. Default: `platform=iOS Simulator,name=iPhone 16`                                                                                    |
| `test_target` | Target of the generated tests. With it, `xcodebuild` runs only the tests of the previews asked for, and never the other tests of the scheme. Recommended. With a `template_file_path` of your own, the whole target runs and the tests pick the previews. |
| `output_dir`  | Directory of the images, their records, `manifest.json` and `board.html`. Default: `.prefire/render`. Add it to `.gitignore`.                                       |
| `sources`     | Files or folders the previews are looked for in. Default: `sources` of `test_configuration`, or the current directory.                                             |
| `xcodebuild_args` | Arguments passed on to `xcodebuild` after Prefire's own, like `-derivedDataPath` and its value, or `-skipPackagePluginValidation`. Optional.                   |
| `own_derived_data` | `true` builds renders into derived data of their own, `.derived-data` in the output directory, without an index and with implicit modules. Default: `false`, Xcode's derived data with Xcode's settings. |
| `direct_launch` | `false` runs the tests with plain `xcodebuild test`. Default: `true`, see [How a render runs](#how-a-render-runs).                                        |

Outside of Xcode `${PROJECT_DIR}` is the folder of the config given with `--config`, or the current
directory, so `sources` written for `prefire tests` work as they are.

Every key can be given on the command line too (`--scheme`, `--workspace`, `--project`,
`--destination`, `--test-target`, `--output`, `--source`, `--xcodebuild-arg`), which wins over the
file. `--xcodebuild-arg` values add to `xcodebuild_args`.

### `prefire render`

```bash
# All previews
prefire render

# Some previews, on two devices, dark, with large text
prefire render "Sign in" "Cart" --device "iPhone 16 Pro" --device iPad --color-scheme dark --dynamic-type accessibility2

# The previews Prefire knows, with their source location
prefire render --list
```

- Previews are named as their snapshots are: the name of the `#Preview`, or `<File>_<index>` for an
  unnamed one. A name also selects the snapshots that add a suffix to it, like those of
  `#Preview(..., arguments:)` or of each of `snapshot_devices`.
- `--device` renders screen previews (components keep their canvas) on the devices named, with their real safe area and scale,
  instead of `snapshot_devices`. The names are those of `snapshot_devices`; an unknown one gets a
  record with the error and the names Prefire knows. Devices are ignored on macOS.
- A `PreviewProvider` marked `PrefireProvider` is asked for by its type name, like `Card_Previews`,
  and renders all its previews.
- `--color-scheme`: `light` or `dark`. `--dynamic-type`: `xSmall` … `xxxLarge`, `accessibility1` …
  `accessibility5`.
- Each preview is written as `<name>.png` next to `<name>.json` (name, device, size, scale,
  user story, state, and an error when it could not be rendered). `manifest.json` lists the
  previews of the last run in source order, with the file and line each is declared on. Files of
  earlier runs are removed once a run renders, so a build that fails keeps the last render.
- Names that match no preview, and devices asked for on macOS, are reported as warnings.
- One render at a time writes to an output directory: another, like one of `prefire mcp`, waits.
- The output of `xcodebuild` goes to `xcodebuild.log` in the output directory. `--json` prints the
  manifest; otherwise a line per preview is printed.
- The command exits with the status of `xcodebuild`, which is not 0 when a preview failed to render.
- When `xcodebuild` succeeds but no snapshot test ran in render mode, the command fails and says so.
  It happens when the scheme or `test_target` don't run the generated tests, or when they were
  generated by a Prefire without render mode: update the Prefire package and its plugin.

### `prefire mcp`

Runs an MCP server over standard input and output. Add it to your agent from the folder with
`.prefire.yml`:

| Agent       | Install |
| ----------- | ------- |
| Claude Code | `claude mcp add prefire -- prefire mcp` |
| Claude Code, with a skill that tells Claude when and how to render | `/plugin marketplace add BarredEwe/Prefire`, then `/plugin install prefire@prefire` |
| Cursor      | [Add to Cursor](https://cursor.com/en/install-mcp?name=prefire&config=eyJjb21tYW5kIjoicHJlZmlyZSIsImFyZ3MiOlsibWNwIl19) |
| Codex       | `codex mcp add prefire -- prefire mcp` |
| VS Code     | `code --add-mcp '{"name":"prefire","command":"prefire","args":["mcp"]}'` |

A client that does not start servers in the project folder needs `--config` with the path of
`.prefire.yml`, or any other MCP client:

```json
{
  "mcpServers": {
    "prefire": { "command": "prefire", "args": ["mcp", "--config", "/path/to/.prefire.yml"] }
  }
}
```

Each release also attaches `prefire-mcp-<version>.mcpb`, an [MCP Bundle](https://github.com/modelcontextprotocol/mcpb)
with the macOS `prefire` binary, and lists the server in the
[MCP Registry](https://registry.modelcontextprotocol.io) as `io.github.BarredEwe/prefire`. Clients
that install bundles, like Claude Desktop, open the file and ask for the `.prefire.yml` of the
project. `make mcpb` packs one from the bundled binary (it needs Node) and writes its address and
SHA-256 into `server.json`, which the release workflow publishes.

| Tool              | Arguments                                                                                         | Returns                                                                                  |
| ----------------- | ------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------- |
| `lint_previews` | `changed` (optional Boolean, default false) | JSON diagnostics and `structuredContent.diagnostics`. No build or scheme required. |
| `list_previews`   | —                                                                                                 | The previews: name, kind, file, line, and whether it is a screen.                       |
| `render_previews` | `previews`, `devices`, `color_scheme`, `dynamic_type`, `max_images` (default 6)                  | A JSON summary with the path of every image, then up to `max_images` images.            |
| `build_board`     | `embed_images`                                                                                    | Path of the board of the last render.                                                    |

A render builds the project, so the first one takes as long as a build; later ones take seconds,
see [How a render runs](#how-a-render-runs). Raise the tool timeout of your
client if it gives up sooner (Claude Code: `MCP_TOOL_TIMEOUT`, in milliseconds). Ask for the
previews you need rather than all of them: with `test_target` set, only their tests run.

The Claude Code plugin includes the [Prefire skill](../claude-code-plugin/skills/prefire/SKILL.md) for writing and linting snapshot fixtures. With the `swiftui-preview` skill, Claude lists the previews, renders the ones
it changed on a few devices and in dark mode, and reads the errors, before it calls a UI change done.

### `prefire board`

```bash
prefire render && prefire board
open .prefire/render/board.html
```

Writes `board.html` next to `manifest.json`: a row for each `previewUserStory`, its previews in the
order they are declared, each with its `previewState`, device and source location. Previews
without a user story come last. The page follows the light or dark appearance of the system.
`--embed-images` puts the images into the page, so it can be shared as one file.

```swift
#Preview("Sign in") {
    SignInView()
        .previewUserStory(.auth)
        .previewState(.empty)
}

#Preview("Sign in, error") {
    SignInView(error: .wrongPassword)
        .previewUserStory(.auth)
        .previewState(.error)
}
```

### How a render runs

With `test_target` set, a render builds the tests once with `xcodebuild build-for-testing`, then runs
them from the `.xctestrun` file it writes, skipping the test session `xcodebuild test` sets up around
them, which takes most of the time of a small render:

- On a simulator, the host app is installed with `simctl` (after the first time, only the files the
  build changed are copied into it) and launched with the test bundle injected, the way `xcodebuild`
  launches it. A render after a one-line change of the Prefire example takes about 8 s instead of
  about 38 s.
- Elsewhere, like on a Mac, the tests run with `xcodebuild test-without-building`.
- The build skips resolving packages again (`-disableAutomaticPackageResolution`), and does it only
  when `Package.resolved` is out of date.
- Renders share Xcode's derived data and build with Xcode's settings, so a render reuses what Xcode
  built. With `own_derived_data: true`, they build into `.derived-data` in the output directory,
  without an index and with implicit modules: they never wait for a build of Xcode, and a first
  render of a small project builds about a third faster, but it builds the whole project once and
  takes as much disk as Xcode's derived data. On a large macOS app (Mewmori) the settings made no
  difference. `-derivedDataPath` in `xcodebuild_args` wins over both.

Without `test_target`, with `direct_launch: false`, or when the tests can't be launched that way,
the render runs `xcodebuild test` as before.

### Notes

- Render mode is turned on by the `PREFIRE_RENDER` environment variable (`TEST_RUNNER_PREFIRE_RENDER`
  for `xcodebuild`), which holds the options as JSON. The tests run as usual without it. With it
  they compare nothing and pass, and say so in their output: don't set it in a scheme.
- Images are rendered the way the snapshot tests render them. Previews that wait, with
  `.snapshot(delay:)`, `.snapshot(waitForIdle:)` or `.snapshot(waitUntil:)`, are rendered once they
  settled. `SKView`, `SCNView` and `WKWebView` are drawn as images, as SnapshotTesting
  draws them.
- Snapshots of a `PreviewProvider` marked `PrefireProvider` are named by its previews, and found by
  its type name or by those names.
- macOS previews are rendered too, with the color scheme and Dynamic Type asked for; `--device`
  applies to iOS and tvOS.

## Linting previews

From the project root, run `prefire lint`. It reads `test_configuration.sources` from
`.prefire.yml` or scans the project directory when no roots are configured. Pass
`--config path/to/.prefire.yml` or repeat `--source` to replace the roots with files or directories.
With an explicit config, Git and relative configuration paths use its directory even when
the MCP client starts elsewhere. Explicit `--source` paths use the launch directory.
No Xcode build, simulator, test generation or baseline recording is involved.

```sh
prefire lint --source Features --source Shared
prefire lint --changed
prefire lint --format json
```

Text diagnostics use Xcode's file, line and column format. JSON is an array of objects with
`file`, `line`, `column`, `severity`, `rule` and `message`. A clean check prints `[]` in JSON
and exits 0. Findings exit 1. Treat invocation and I/O errors on stderr as failures too.
MCP returns findings as data. Check `structuredContent.diagnostics` even if `isError` is false.

- `inaccessible-symbol` flags references to top-level private or fileprivate declarations in
  the same file. Generated code lives in another file. Keep fixtures inside the preview
  or give shared helpers appropriate test visibility.
- `duplicate-preview-key` reports files with the same base name. Rename one file so
  the generator can keep both previews even if their display names already differ.
- `duplicate-test` flags names like “Sign in” and “Sign-in” that both generate
  `test_Signin_Preview` in one test class. It respects grouping and skips custom test templates.

Only selected `#Preview` macros are checked, following the generator's `preview_default_enabled`,
`.prefireEnabled()` and `.prefireIgnored()` rules. SwiftSyntax cannot resolve overloads,
all nested scopes, active compilation conditions or module membership. Check imports and
`PreviewProvider` types in a build. Lint runs only when requested.

`--changed` reports staged, unstaged and untracked Swift files in the current Git working tree.
Cross-file checks still read preview names from unchanged files. Use the full scan on a clean CI checkout.

The Claude Code plugin ships both skills. For Codex, copy the
[`prefire` directory](../claude-code-plugin/skills/prefire) into your project's
`.agents/skills/` and invoke `$prefire` to review SwiftUI snapshot fixtures.
