# Declare Prefire timer usage

## Why

Prefire 6.6.3 uses systemUptime to measure wait intervals. Swift package clients need the required reason in the SDK resources when these APIs ship.

## What Changes

- Verify each library target that reads system uptime.
- Package a PrivacyInfo.xcprivacy for each affected target with the timer reason 35F9.1.
- Check the manifests and their inclusion in a build without changing wait behavior.

## Impact

SwiftPM resources for Prefire and PrefireVoiceOver. No new dependencies or runtime behavior.
