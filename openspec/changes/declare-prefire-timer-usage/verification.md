# Timer declarations in Prefire 6.6.3

SnapshotWaiter uses systemUptime to measure quiet periods and deadlines. PrefireVoiceOver uses it to bound polling and waits on iOS. Both use the value locally. [Apple's system boot time category](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype) covers these timer calculations under 35F9.1.

## Verification

- Both source property lists passed `plutil -lint`.
- `swift build --target PrefireVoiceOver` built the two libraries on macOS. All 54 tests passed with `swift test`.
- `xcodebuild -scheme PrefireVoiceOver -destination 'generic/platform=iOS Simulator' -configuration Release CODE_SIGNING_ALLOWED=NO build` succeeded with Xcode 26.3.
- Parsed the plist in each of Prefire_Prefire.bundle and Prefire_PrefireVoiceOver.bundle for both builds. All four were identical in content to their sources and included a single NSPrivacyAccessedAPICategorySystemBootTime entry with reason 35F9.1.

The build also reported an unhandled resource warning for Binaries/PrefireBinary.artifactbundle. Its CLI target was unchanged. No App Store Connect submission or validation was performed.
