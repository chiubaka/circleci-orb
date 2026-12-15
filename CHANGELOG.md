# @chiubaka/circleci-orb

## 0.27.1

### Bug Fixes

- Pass monorepo-root-relative paths to Codecov `--file` so disabled-search uploads find per-package LCOV reports.

## 0.27.0

### Breaking Changes

- Rename CircleCI contexts to `github-read-packages` / `github-write-packages` (replacing `github-packages-read` / `github-packages-publish`) with no dual-name window.
- Require `GITHUB_READ_PACKAGES_TOKEN` / `GITHUB_WRITE_PACKAGES_TOKEN` for GitHub Packages auth; remove `GITHUB_PACKAGES_READ_TOKEN` and `GITHUB_PACKAGES_TOKEN`.

## 0.26.0

### Improvements

- Prefer `GITHUB_PACKAGES_READ_TOKEN` for GitHub Packages install auth; when `registry-access` is `publish`, prefer write-capable `GITHUB_PACKAGES_TOKEN` / `GITHUB_TOKEN` so a read-only install token does not block publish.

  Expose `GITHUB_PACKAGES_READ_TOKEN` from the `github-packages-read` CircleCI context. `mint-github-token` preserves a pre-mint packages-read credential under the new name (and the deprecated alias) so install still works after App mint.

### Bug Fixes

- Keep packages-read `GITHUB_TOKEN` available for `pnpm install` when minting a GitHub App token for release jobs.
- Skip empty, stub, and zero-hit monorepo coverage reports in `upload-monorepo-coverage` so Codecov carryforward flags are not poisoned by stale sibling uploads.

## 0.25.4

### Bug Fixes

- Run verify-release-manifest without a full pnpm install by default, and only validate .releases cycles that changed vs the primary-branch merge base.

### Other Changes

- Isolate parsePromotionTag bats from inherited CIRCLE_TAG on tag pipelines.

## 0.25.3

### Bug Fixes

- Skip git hooks on automation `git push` so consumer pre-push hooks do not run during release jobs.

## 0.25.2

### Bug Fixes

- Keep production GitHub Release notes as a rollup of RC snapshots and only rewrite Published versions to stable semver, so internal workspace packages and nested dependency lines are not added at finalize.

## 0.25.1

### Bug Fixes

- Rebuild production GitHub Release notes from stable changelogs after prerelease exit so Published versions no longer retain RC suffixes.

  `promote-prod-release` now passes post-exit CHANGELOG paths to `finalizeReleaseCycle`, which formats cycle `release-notes.md` from stable package versions instead of rolling up RC snapshots that still list `-rc.*` pins.

## 0.25.0

### Features

- Collate multi-RC cycle release notes into one package-then-category changelog without RC section headings

### Bug Fixes

- Stop finalize commits from re-opening gated publish and promote-prod via split continuation parameters.

  `compute-changesets-publish-parameters` now emits `run-changesets-publish` only for version-packages release merges (path signal + subject) and adds `offer-promote-prod` when that merge’s tip-commit release cycle (same highest `.releases/<cycle-id>/rc<n>` resolution as `promote-prod-release`) still has no non-empty `promotedAt`. Gate `promote-prod` on `offer-promote-prod`, not the publish flag alone.

## 0.24.3

### Bug Fixes

- Configure git user identity in `promote-prod-release` so finalize commits and annotated prod tags succeed on CircleCI Docker executors without a consumer pre-step.

## 0.24.2

### Bug Fixes

- Drop Changesets dependency-bump changelog bullets (`Updated dependencies` and bare `pkg@version`) during category rewrite so `promote-prod-release` no longer fails on internal workspace bumps.

## 0.24.1

### Improvements

- Require sentence-case summary text after category prefixes in verify-changesets.

### Bug Fixes

- default `target-ref` to empty on promote/tag/release commands so pipelines without `pipeline.git.revision` (API/schedule triggers) still compile; scripts already fall back to `CIRCLE_SHA1` or `HEAD`.
- Forward `primary-branch` from `promote-prod-release` into nested `setup` so Turbo SCM base uses the configured primary branch instead of defaulting to `master`.

## 0.24.0

### Features

- Enter Changesets prerelease for application release cycles and cut stable versions at production finalization (ADR 0043)
- Refresh cycle release-notes.md on every RC cut and default to package-then-category note nesting

### Bug Fixes

- Make RC cuts recoverable when cycle release-notes rollup fails, and require cycle rollup files on every validated cycle

## 0.23.0

### Features

- add `tag-target` parameter to `promote-prod-release` so `prod-<cycle-id>` and the GitHub Release can target the pre-finalize validated commit while finalize artifacts still land on the primary branch.

## 0.22.1

### Bug Fixes

- Materialize release-cycle scripts via embedded heredocs in `stageReleaseCycleWriter.sh` so CircleCI consumers no longer fail with `cp: cannot stat '/bin/lib/releaseCycle.mjs'` when orb commands inline the staging step. Stage manifest validator scripts for `coordinated-deploy` and inline promotion-tag parsing so commit-primary deploy workflows work without sibling files on disk.

## 0.22.0

### Breaking Changes

- Replace flat `.releases/<id>.yml` manifests with ADR 0042 release cycle directories, per-RC notes, staging `staging-<cycle-id>-rc<n>` promotion tags, and `promote-prod-release` for production GitHub Releases.

### Bug Fixes

- Skip category-prefix validation for empty changesets created with `changeset add --empty`.

## 0.21.0

### Features

- Add mint-github-token command to export GITHUB_TOKEN from a GitHub App or an existing PAT.

  When `GITHUB_APP_ID`, `GITHUB_APP_PRIVATE_KEY`, and `GITHUB_APP_INSTALLATION_ID` are set, mints a short-lived installation access token and exports it as `GITHUB_TOKEN` and `GH_TOKEN` (including via `BASH_ENV` for later steps). When those app variables are unset and `GITHUB_TOKEN` is already provided, passes it through unchanged.

### Bug Fixes

- Emit markdownlint-compliant blank lines around changelog headings after category rewrite.

  `rewriteChangelogCategories` now joins rewritten version blocks with blank lines before and after `##` and `###` headings so generated `CHANGELOG.md` files pass `markdown/blanks-around-headings` (MD022) under `@chiubaka/eslint-config`.

## 0.20.1

### Bug Fixes

- Stage lib/trainId.sh for github-release-train and unblock push-promotion-tag in CircleCI consumers.

  Stage UTC train id bash helpers to /tmp (TRAIN_ID_SCRIPT) for github-release-train, and remove an unused fatal trainId source from push-promotion-tag so promotion-tag-prefix works when orb scripts are inlined without lib/ on disk.

- Stage writeReleaseManifest.mjs for changesets-release-pr when create-release-manifest is enabled.

  CircleCI consumers no longer fail with "writeReleaseManifest.mjs not found" because the orb materializes the manifest writer to /tmp and sets WRITE_RELEASE_MANIFEST_SCRIPT, matching the verify-release-manifest staging pattern.

## 0.20.0

### Features

- Add optional `include-pr-metadata` for PR continuation parameters.

  CircleCI setup workflows do not propagate `CIRCLE_PULL_REQUEST` / `CIRCLE_PR_NUMBER` into continuation pipelines; opt in when downstream jobs (for example Codecov PR association) need that context.

### Bug Fixes

- Recognize category prefixes on changelog bullets that include Changesets commit annotations (`<shortSha>:` prefixes).
- Trust category section headings in batch release note formatting when `rewriteChangelogCategories` has already stripped prefix tokens from changelog bullets.
- Stage `validateReleaseManifest.mjs` for `verify-release-manifest` in CircleCI consumers so sibling `.mjs` files are not required on disk. Repos without `.releases/` manifests skip cleanly; repos with manifests validate via `VALIDATE_RELEASE_MANIFEST_SCRIPT`.

## 0.19.0

### Minor Changes

- adb86a6: Feature: Add category-based release note grouping with expanded prefix taxonomy for all Changesets monorepos.

  Introduces `release-notes-grouping: category` (now the default) on changesets release PR and GitHub release train commands, a post-version changelog rewriter, and category-aware batch note formatting under Breaking Changes / Security / Features / Improvements / Bug Fixes / Deprecations / Other Changes. Adds `require-changeset-category-prefix: true` (now the default) on verify-changesets. Set `release-notes-grouping: bump-type` and `require-changeset-category-prefix: false` to retain legacy Major / Minor / Patch behavior.

## 0.18.0

### Minor Changes

- c5cba08: Add release manifest support and coordinated deploy for application monorepos.

  Introduces a shared UTC train id module, opt-in `create-release-manifest` on the changesets release PR job, `verify-release-manifest`, commit-primary `coordinated-deploy`, and optional `promotion-tag-prefix` on gated publish. Library consumers keep prior defaults with no required config changes.

### Patch Changes

- 82d7f77: Fix Codecov CLI GPG verification by importing the PGP key from the current keybase account (`codecovsecops`).

  The previous keybase account was retired and returned no key, which caused the `test` job coverage upload step to fail GPG signature verification.

## 0.17.1

### Patch Changes

- c45aabd: Group GitHub Release train and release PR bodies by Changesets bump category with published versions.

  Release notes and PR bodies now use Major / Minor / Patch sections, one package bullet per section with nested change bullets, and a Published versions list. Consumer CircleCI jobs stage the formatter via a dedicated script because orb `include` must be the entire command string.

  A Bats test asserts the staged formatter body stays byte-identical to `formatChangesetsBatchReleaseNotes.mjs`. Package metadata used by the formatter exposes only `name` and `published`.

## 0.17.0

### Minor Changes

- e16d1b2: `changesets-gated-publish` now defaults to creating a GitHub Release after publish: UTC train id `YYYY.MM.DD.N` as the release title, git tag `release/YYYY.MM.DD.N` by default, and notes from merged `CHANGELOG.md` diffs. Repos can set `create-github-release: false` to opt out.

## 0.16.2

### Patch Changes

- 97feada: Fix monorepo Codecov CLI install and upload invocation on minimal CI images.

  Replaces pip with the official `codecov` binary from `https://cli.codecov.io`, matching codecov/wrapper download and validate behavior (GPG + SHA256 unless `CODECOV_SKIP_VALIDATION` is set). `upload-monorepo-coverage` adds `codecov-version`, `skip-codecov-cli-validation`, and `codecov-cli-base-url`; `fail-on-error` defaults to `true`.

  Fixes two regressions encountered after switching to the binary: `sha256sum`/`shasum -c` printed `codecov: OK` to stdout, which Bash command substitution mixed into the resolved CLI path so the shell tried to run `codecov: OK`; checksum verification now silences stdout. Also passes verbosity as global `codecov -v` because `upload-coverage` on that binary does not accept `--verbose` (unlike older `codecovcli` usage).

- 90a926d: Skip git hooks for Changesets release PR commits so CI can commit without system tools like yamllint.

  Release automation runs `git commit` on a minimal Node image; Husky pre-commit previously invoked `pnpm lint`, which failed when `yamllint` was not installed.

## 0.16.1

### Patch Changes

- 164958d: Normalize monorepo package-derived Codecov flags to valid Codecov flag names.

  Scoped package names now default to the post-scope segment for Codecov flags (for example `@chiubaka/lint` becomes `lint`) so monorepo coverage uploads align with package identities. When unscoped names collide, uploads fall back to a scope-prefixed flag only if it resolves the collision; unresolved collisions now fail loudly so you can fix naming deterministically.

- 626eef6: Fail Codecov monorepo uploads loudly by default when uploads fail or do not happen.

  `upload-monorepo-coverage` now defaults `fail-on-error` and `verbose` to `true`, and adds `require-uploads` (default `true`) so CI fails when no per-package coverage uploads occur. Set `require-uploads: false` only for workflows where empty uploads are expected.

## 0.16.0

### Minor Changes

- ab4752f: Switch monorepo coverage upload to direct Codecov CLI v5 mechanics while preserving per-package monorepo uploads.

  **BREAKING CHANGE**: Replace legacy passthrough parameters with explicit Codecov options (`fail-on-error`, `verbose`, `disable-search`, `files`, `flags`) for per-package uploads. Tokenless mode is supported when `CODECOV_TOKEN` is unset.
  See `README.md` Migration Notes (`v0.16.0`) for parameter mapping and before/after examples.

### Patch Changes

- 0b7fbd9: Skip pnpm workspace root in `upload_monorepo_coverage` Codecov uploads

  The `uploadMonorepoCoverageWithCodecovCli` script no longer passes the entire coverage
  root to Codecov under the workspace root package name, avoiding duplicate per-package
  uploads and collisions with path-scoped Codecov `flags` that reuse that name. Each leaf
  package still uploads when `reports/coverage/<relpath>` exists. Tests and the orb command
  description were updated to match.

## 0.15.0

### Minor Changes

- 76ca761: Add reusable Changesets changelog CI workflow.

  Includes dynamic CircleCI continuation and the
  `compute-changesets-publish-parameters` command for reuse across repositories.

### Patch Changes

- 343d1fa: Fix release PR push when branch lease is stale.

  Updates the release PR script to recover from stale
  `--force-with-lease` push failures by re-fetching and retrying safely.
  Adds Bats coverage for lease argument construction when remote release
  branches exist or are absent.

- d63f6a1: Include excerpts from newly added CHANGELOG files in release PR bodies.

  Fixes release PR body generation so changelog excerpts are collected from both tracked diffs and untracked files created by `changeset version`.

- 0442bd4: Require verify-changesets PR branches to touch a changeset markdown file.

  The default `verify-changesets` path now checks for `.changeset/*.md` changes against
  the configured primary branch before running `changeset status`, preventing false
  passes on branches that only inherit pending changesets from their base.
