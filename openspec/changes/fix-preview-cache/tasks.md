## 1. Discovery and reuse

- [x] Reproduce stale discovery before changing the implementation.
- [x] Audit the loader, generator, rendering and plugin boundaries.
- [x] Separate parse inputs and version the cache.
- [x] Add coverage for transitions, render-only changes and v3 migration.
- [x] Verify both packages and native integration fixtures.

## 2. Independent review

- [x] Resolve independent review findings and repeat affected checks.

## Release procedure

Open the PR, verify CI and merge through GitHub. Publish 6.6.3 using publish.yml, then verify the release assets and downstream jobs.
