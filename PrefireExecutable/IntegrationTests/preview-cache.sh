#!/bin/bash
# Run after make binary. The Xcode fixture additionally requires XcodeGen.
set -euo pipefail
repo=$(cd "$(dirname "$0")/../.." && pwd)
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
cd "$root"
mkdir -p Sources/App Tests/AppTests
cat > Sources/App/Screen.swift <<'SWIFT'
#if false
#Preview("Library") {
    Library().prefireEnabled()
}
#Preview("Development") {
    Development()
}
#endif
SWIFT
touch Tests/AppTests/Smoke.swift
# Add the extra unmarked source before building, keeping Swift inputs fixed.
cat > Sources/App/Dev.swift <<'SWIFT'
#if false
#Preview("OnlyDev") { OnlyDev() }
#endif
SWIFT
cat > Tests/AppTests/tests.stencil <<'STENCIL'
import XCTest
private enum Helper {}
final class {PREVIEW_FILE_NAME}Tests: XCTestCase {
{% for p in argument.previewsMacrosDict %}    func test_{{ p.componentTestName }}() {}
{% endfor %}}
STENCIL
case "$1" in
swiftpm)
    mkdir External
    echo '// no previews yet' > External/Extra.swift
    cp Tests/AppTests/tests.stencil Tests/AppTests/alternate.stencil
    cat > Sources/App/playbook.stencil <<'STENCIL'
enum Gallery {
{% for p in argument.previewsMacrosDict %}    static func show_{{ p.componentTestName }}() {}
{% endfor %}}
STENCIL
    cat > Package.swift <<SWIFT
// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "Smoke", platforms: [.macOS(.v14)],
    dependencies: [.package(path: "$repo")],
    targets: [
        .target(name: "App", exclude: ["playbook.stencil"], plugins: [.plugin(name: "PrefirePlaybookPlugin", package: "Prefire")]),
        .testTarget(name: "AppTests", dependencies: ["App"], exclude: ["tests.stencil", "alternate.stencil"],
                    plugins: [.plugin(name: "PrefireTestsPlugin", package: "Prefire")])
    ])
SWIFT
    build=(swift build --build-tests)
    ;;
xcode)
    cat > project.yml <<YAML
name: Smoke
packages:
  Prefire:
    path: $repo
targets:
  App:
    type: framework
    platform: macOS
    sources: [Sources/App]
  AppTests:
    type: bundle.unit-test
    platform: macOS
    sources: [Tests/AppTests/Smoke.swift]
    dependencies:
      - target: App
    buildToolPlugins:
      - plugin: PrefireTestsPlugin
        package: Prefire
schemes:
  Smoke:
    build:
      targets:
        App: all
    test:
      targets: [AppTests]
YAML
    xcodegen generate
    build=(xcodebuild -project Smoke.xcodeproj -scheme Smoke -destination platform=macOS -derivedDataPath .build build-for-testing GENERATE_INFOPLIST_FILE=YES CODE_SIGNING_ALLOWED=NO)
    ;;
cli)
    build=("$repo"/Binaries/*/*/bin/prefire tests --target App --test-target AppTests
           --config "$PWD" --test-target-path "$PWD/Tests/AppTests"
           --cache-base-path "$PWD/.build/Cache" --output "$PWD/.build/Generated" "$PWD/Sources/App")
    ;;
*) exit 2 ;;
esac
source_config=""
if [[ $1 == swiftpm ]]; then
    source_config="  - sources:
      - $PWD/Sources/App
      - $PWD/External/Extra.swift"
fi
for enabled in false false true true false false; do
    cat > .prefire.yml <<YAML
test_configuration:
$source_config
  - preview_default_enabled: $enabled
  - template_file_path: tests.stencil
  - test_target_path: $PWD/Tests/AppTests
playbook_configuration:
  - preview_default_enabled: $enabled
  - template_file_path: playbook.stencil
YAML
    "${build[@]}" >build.log 2>&1 || { tail -40 build.log; exit 1; }
    file=$(find .build -path '*/Generated/PreviewTests.generated.swift' -print -quit)
    test -n "$file" || { tail -20 build.log; exit 1; }
    echo "$1 $enabled $file"
    grep 'func test_' "$file"
    grep -q 'func test_Library' "$file"
    count=1
    if [[ $enabled == true ]]; then
        grep -q 'func test_Development' "$file"
        grep -q 'func test_OnlyDev' "$file"
        count=3
    fi
    test "$(grep -c 'func test_' "$file")" = "$count"
    if [[ $1 == swiftpm ]]; then
        compiled="$(dirname "$(dirname "$(dirname "$file")")")/CompilerInputs"
        cmp "$file" "$compiled/PrefireTests_0.generated.swift"
        models=$(find .build -path '*/Generated/PreviewModels.generated.swift' -print -quit)
        grep -q 'func show_Library' "$models"
        test "$(grep -c 'func show_' "$models")" = "$count"
    fi
done

# A per-source file with no remaining enabled Preview must leave the build.
for enabled in true false true; do
    cat > .prefire.yml <<YAML
test_configuration:
$source_config
  - preview_default_enabled: $enabled
  - use_grouped_snapshots: false
  - template_file_path: tests.stencil
  - test_target_path: $PWD/Tests/AppTests
playbook_configuration:
  - preview_default_enabled: $enabled
  - template_file_path: playbook.stencil
YAML
    "${build[@]}" >build.log 2>&1 || { tail -40 build.log; exit 1; }
    test ! -f "$file"
    screen="$(dirname "$file")/ScreenTests.generated.swift"
    grep -q 'func test_Library' "$screen"
    dev="$(dirname "$file")/DevTests.generated.swift"
    if [[ $enabled == true ]]; then
        grep -q 'func test_OnlyDev' "$dev"
        grep -q 'func test_Development' "$screen"
    else
        test ! -f "$dev"
        test "$(grep -c 'func test_' "$screen")" = 1
    fi
    if [[ $1 == swiftpm ]]; then
        cat "$compiled"/*.swift >compiled.txt
        grep -q 'func test_Library' compiled.txt
        if [[ $enabled == true ]]; then
            grep -q 'func test_OnlyDev' compiled.txt
            grep -q 'func test_Development' compiled.txt
        else
            test "$(grep -c 'func test_' compiled.txt)" = 1
        fi
    fi
    echo "$1 ungrouped $enabled passed"
done

# Change only the template, without touching YAML or Swift inputs.
echo '// template revision' >> Tests/AppTests/tests.stencil
if [[ $1 == swiftpm ]]; then
    echo '// gallery revision' >> Sources/App/playbook.stencil
fi
"${build[@]}" >build.log 2>&1 || { tail -40 build.log; exit 1; }
grep -q 'template revision' "$screen"
if [[ $1 == swiftpm ]]; then
    grep -q 'template revision' "$compiled"/*.swift
    grep -q 'gallery revision' "$models"
fi
echo "$1 template passed"

if [[ $1 == swiftpm ]]; then
    echo '#Preview("External") { External() }' > External/Extra.swift
    "${build[@]}" >build.log 2>&1 || { tail -40 build.log; exit 1; }
    grep -q 'func test_External' "$compiled"/*.swift
    echo "swiftpm external source passed"

    sed -i '' 's/tests.stencil/alternate.stencil/' .prefire.yml
    "${build[@]}" >build.log 2>&1 || { tail -40 build.log; exit 1; }
    echo '// alternate revision' >> Tests/AppTests/alternate.stencil
    "${build[@]}" >build.log 2>&1 || { tail -40 build.log; exit 1; }
    grep -q 'alternate revision' "$compiled"/*.swift
    echo "swiftpm template switch passed"
fi
