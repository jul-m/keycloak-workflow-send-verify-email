# Contributing

**English** | [Français](fr/CONTRIBUTING.FR.md)

Thank you for considering a contribution to this project. This document covers the local setup, the test structure, coding conventions, versioning, and the pull request process.

## Prerequisites

- Java 17 (JDK)
- Maven 3.9 or later

Docker is not required for local development. Integration tests default to Keycloak's `distribution` mode, which downloads and unpacks a real Keycloak release and runs it as a plain external process — no container involved, and none is used in CI either (see "Adding support for a new Keycloak version" below).

## Project layout

- `src/main/java` — the workflow step provider and its factory (`SendVerifyEmailStepProvider`, `SendVerifyEmailStepProviderFactory`)
- `src/main/resources/META-INF/services` — SPI registration file discovered by Keycloak at startup
- `src/test/java` — unit tests (step metadata) and integration tests (`*IT.java`) built on Keycloak's official test-framework
- `scripts/build-tests.sh` — builds and tests the provider. Without an argument or with one version, it compiles and tests the sources against it; with `all`, it builds one JAR and tests that same file on every supported version; `--jar <file>` tests an existing JAR. Accepts versions not yet listed in `kc-versions.sh` too (prints a warning), which is how `new-keycloak-version.yml` tests candidate versions.
- `scripts/kc-versions.sh` — single source of truth for the supported Keycloak version range
- `scripts/compute-next-version.sh` — prints the extension's next semver version from the latest published release plus a `minor`/`patch` bump; used by `ci.yml` on `feat/*`/`fix/*`/`kc-fix/*` branches (see "Versioning and releases" below)
- `scripts/render-readme-compat-table.sh` — regenerates the compatibility table in `README.md`/`README.fr.md` from `scripts/kc-versions.sh`
- `scripts/date-changelog.sh` — moves the `[Unreleased]` entries of `CHANGELOG.md` into a dated section for the next version; used by `ci.yml` on branches with a ready pull request
- `scripts/check-pom-kc-versions-sync.sh` — fails if `pom.xml`'s build version drifts from `scripts/kc-versions.sh`'s max supported version
- `docs/` — contributor and security documentation (English in `docs/`, French in `docs/fr/`)
- `docs/examples/` — ready-to-post workflow definitions referenced from the README
- `.github/workflows/` — CI, release, CodeQL, `pr-ready.yml` (starts CI to date the changelog when a pull request becomes ready) and `new-keycloak-version.yml` (scheduled detection of new Keycloak releases)

## Building and testing

The extension ships as a single JAR with its own semver (see `scripts/kc-versions.sh` for the Keycloak versions it supports — never encoded in the artifact's own version). `pom.xml` on `main` always compiles against the most recent supported Keycloak version.

Build and fully validate against a specific Keycloak version (unit + integration tests):

```bash
bash scripts/build-tests.sh 26.7
```

Without an argument, it validates against whatever `pom.xml` already declares (the current build version):

```bash
bash scripts/build-tests.sh
```

The extension ships as a single JAR, so that file is what has to work everywhere. Pass `all` to build it once and test it on every Keycloak version listed in `scripts/kc-versions.sh`, stopping at the first failure:

```bash
bash scripts/build-tests.sh all
```

To test a JAR that is already built, a released one for instance, run the tests of the matching sources on it:

```bash
bash scripts/build-tests.sh --jar path/to/extension.jar 26.8
```

Every run covers both unit and integration tests (`mvn verify`) and starts a real Keycloak server through Keycloak's [official test-framework](https://github.com/keycloak/keycloak/tree/main/test-framework) (Admin API, realms/users/workflows, a fake SMTP server to capture emails). The server mode is controlled by the `KC_TEST_SERVER` environment variable and defaults to `distribution` (a real, unpacked Keycloak release run as an external process — see "Prerequisites" above). You can also invoke Maven directly and select `embedded` mode, which boots Keycloak inside the same JVM as the tests — useful for local debugging (see "VS Code" below):

```bash
KC_TEST_SERVER=embedded mvn verify
```

Before opening a pull request, make sure `mvn verify` passes locally. CI then runs `scripts/build-tests.sh all` on every push, so a change must pass on every supported Keycloak version, not only the most recent one.

The `revision` property in `pom.xml` must stay a plain literal (no `${...}` placeholder) — the test-framework's own Maven resolver requires it; the release workflow passes `-Dproject-version=...`/`-Drevision=...` explicitly instead.

### Test structure

All scenarios for the `send-verify-email` step live under `src/test/java/.../sendverifyemail/`:

- `SendVerifyEmailStep*Scenario.java` — one `abstract` class per scenario (default mode, custom message, client/redirect URI, reset-email-verification, link actions, user eligibility, scheduling), holding the actual `@Test` methods and assertions.
- `SendVerifyEmailStepIT.java` — the only class Maven/an IDE actually run. It wraps each scenario as a `@Nested @KeycloakIntegrationTest` subclass, with every `@Test` method redeclared as a one-line `@Override` calling `super.xxx()`.

Follow this pattern for new scenarios: add a `*Scenario.java` file, then wire it into `SendVerifyEmailStepIT.java`. Two rules matter and are easy to get wrong:
- The `@Override` redeclaration (not an empty `@Nested` body) is required for VS Code's Testing panel to see the test — it doesn't resolve `@Test` methods inherited from another file, even though Maven runs them fine either way.
- This structure is also what makes running the whole `SendVerifyEmailStepIT.java` file boot a **single** shared Keycloak server for every scenario (`LifeCycle.GLOBAL` needs one JVM, and VS Code's Test Runner launches one JVM per top-level class) instead of one per scenario.

### VS Code

The versioned `.vscode/settings.json` provides two `java.test.config` profiles for the Testing panel: `tests-fast` (`distribution` mode) and `tests-with-debug` (`embedded` mode, for stepping through provider code with a debugger). Three pitfalls to be aware of:

- **Orphaned Keycloak process**: if a `tests-fast` run is killed mid-way (Stop button, debugger disconnect), the external Keycloak process can be left holding port 8080. Fix: `lsof -nP -iTCP:8080 -sTCP:LISTEN` then `kill <pid>`.
- **`KC_TEST_SERVER_REUSE` is broken on macOS** — don't use it. macOS's built-in `fuser` doesn't support the `-n tcp` syntax the test-framework relies on to check for a reusable server.
- **`tests-with-debug` (embedded) fails with `ERROR: The ForkJoinPool has been initialized with the wrong thread factory`**: this can start happening reproducibly (not just occasionally) after several file renames/reloads in the same VS Code session, even with no change to `pom.xml` or `.vscode/settings.json`. It's not a stale `bin/` output folder or a wrong JDK (check those first, they're quick to rule out — `rm -rf bin/`, and Java Projects panel → project → Classpath → JDK Runtime should show `JavaSE-17`). If both check out and the error persists, run **"Java: Clean Workspace Cache"** from the command palette and reload the window — this clears the Java Language Server's stale workspace state, which is the actual fix in that case.

## Coding conventions

- Keep the code in English, including comments, log messages, and commit messages.
- Favor small, focused changes. Avoid speculative abstractions or configuration options that aren't needed by the change at hand.
- Only add comments where the *why* isn't obvious from the code itself (a workaround, a non-obvious constraint, a subtle invariant). Don't restate what the code already says.
- New behavior should be covered by a new scenario (see "Test structure" above), following the existing test structure (see `support/AbstractSendVerifyEmailWorkflowTest.java`).
- Keep the step's config parameters and defaults aligned with the native Admin API (`UserResource.verifySendEmailParams`) wherever applicable, as documented in the README.

## Documentation

The documentation is bilingual, and each page has a counterpart that must be updated in the same pull request:

| English | French |
| --- | --- |
| `README.md` | `README.fr.md` |
| `docs/CONTRIBUTING.md` | `docs/fr/CONTRIBUTING.FR.md` |
| `docs/SECURITY.md` | `docs/fr/SECURITY.FR.md` |
| `docs/examples/*.yml` | `docs/examples/*.fr.yml` |

`CHANGELOG.md` is English-only. Two more rules:

- The compatibility table in both READMEs sits between `<!-- kc-compat:start -->` / `<!-- kc-compat:end -->` markers and is generated — edit `scripts/kc-versions.sh` and run `bash scripts/render-readme-compat-table.sh` instead of editing it by hand.
- Any change to the step's config parameters, template variables, defaults or behavior must be reflected in both READMEs and in `CHANGELOG.md` under `[Unreleased]`.

## Versioning and releases

Releases are triggered by merging a pull request from a branch with one of these prefixes — there is no separate manual release step for a normal change:

| Branch prefix | Bump | Use for |
| --- | --- | --- |
| `feat/*` | minor (`X.Y.0`) | New functionality |
| `fix/*` | patch (`X.Y.Z`) | Bug fixes |
| `kc-fix/*` | patch (`X.Y.Z`) | Fixing a Keycloak compatibility issue (see "Adding support for a new Keycloak version" below) |

On each push to such a branch, `ci.yml` computes the next version from the latest published release (`scripts/compute-next-version.sh`) and commits it into `pom.xml`'s `project-version`/`revision` — you don't need to bump the version yourself. When the pull request is not a draft, `ci.yml` also dates the changelog (`scripts/date-changelog.sh`) and pushes it only if the tests pass; `pr-ready.yml` starts that run when a pull request is opened or marked ready. So keep writing under `[Unreleased]`, and later pushes merge new entries into that version's section. Each of these runs also sets the section to the current UTC date: it is the date of the last run, not of the publication. For a pull request from a fork, this happens on your next push after the pull request is ready. Merging the PR then triggers `release.yml`, which builds, tags and publishes the release automatically, using whatever version `ci.yml` already committed. The release notes start with that version's `CHANGELOG.md` section, followed by GitHub's generated notes.

A `kc-support/*` branch (opened automatically by `new-keycloak-version.yml`, see below) is different: it doesn't bump the extension's version or trigger a release, since no code changed — the JAR of the *already-published* latest release was tested on the new versions, and merging it only extends that release's documented compatibility range.

### If you're contributing from a fork

`ci.yml` runs on `push`, in the repository that owns the branch: a branch pushed to a fork is built, tested and version-bumped by the fork's own Actions, not by this repository. Enable Actions on your fork if it isn't already (**Settings → Actions**, or the banner offered the first time you open the Actions tab). Each push to your `feat/*` or `fix/*` branch then triggers `ci.yml` there, which commits the version bump onto your branch and runs the full test suite. Pull the bump commit before pushing again, and only `ci.yml` needs to run on your fork: the repository's other workflows don't apply to it.

## Adding support for a new Keycloak version

`scripts/kc-versions.sh`'s `SUPPORTED_KC_VERSIONS` array is the single source of truth for the extension's Keycloak compatibility. It holds one entry per supported minor, as a full version: the latest patch of that minor that passed the tests (a patch release can break things, so each one is tested). The minors must stay contiguous (no gaps), and the last entry must equal `keycloak.version` in `pom.xml` (`scripts/check-pom-kc-versions-sync.sh` enforces this in CI). The README shows the range of minors.

To extend the range with a newer minor, or to move a minor to a newer patch:

1. Add the full version to `SUPPORTED_KC_VERSIONS` in `scripts/kc-versions.sh` (e.g. `26.9.0`), replacing the entry of the same minor if there is one.
2. Set `keycloak.version` in `pom.xml` to the last entry of that list.
3. Run `bash scripts/build-tests.sh all` to validate every version now listed in `scripts/kc-versions.sh`, including the new one, and fix any API incompatibility.
4. Run `bash scripts/render-readme-compat-table.sh` to refresh the compatibility table in `README.md`/`README.fr.md`.

If a listed version becomes incompatible and can't be fixed with a change that still works across the whole range, remove it from `scripts/kc-versions.sh` instead — removing anything other than the lowest version means removing everything below it too, to keep the list gap-free. Users on a removed version need to stay on a previous extension release or upgrade Keycloak.

New Keycloak releases are normally detected automatically by `.github/workflows/new-keycloak-version.yml` (scheduled daily, or triggered manually via `workflow_dispatch`, optionally forcing `keycloak_version` to a minor or a full version). The candidates are the latest patch of each supported minor when it is newer than the tested one, and the latest patch of each newer minor. It runs the real integration-test suite against each candidate — not a smoke test — twice: on the JAR of the latest release, with the tests of its tag, then on the `main` sources. Testing continues after a failure, with per-version results in the run summary. It opens one pull request for the whole batch rather than pushing to `main` directly:

- **All tests pass** — opens a PR from a `kc-support/<candidates>` branch that records the candidates in `scripts/kc-versions.sh`, sets `pom.xml` to its last entry and refreshes both READMEs; no code changes. Merging it only updates the compatibility range on the *already-published* latest release's notes — no rebuild, no new release, since the published JAR passed on those versions.
- **Any test fails** — opens a draft PR from a `kc-fix/<candidates>` branch with the same version-list update, plus a tracking issue listing all failing versions that the PR closes on merge. The check on that branch stays red until CI passes on it: fix the incompatibilities (a runtime-reflection workaround if only a method signature changed, or narrowing the supported range while keeping it contiguous — see "If a listed version becomes incompatible" above), or, if only the published JAR failed, just run CI on the branch so that a new release is prepared. Because merging it is a real code change, it's versioned and released exactly like a `fix/*` branch (see "Versioning and releases" above) — no bespoke version math.

The passing path has been exercised for real (Keycloak 26.8 was added this way). The failing path (`kc-fix/*` branch and tracking issue) has not yet run against an actual incompatible release: review its output carefully the first time it does.

## Pull requests

1. Fork the repository and create a branch from `main`, named `feat/<short-description>` or `fix/<short-description>` depending on the change (see "Versioning and releases" above).
2. Make your change, with tests covering new behavior.
3. Make sure `mvn verify` passes (covers both unit and integration tests), and that CI is green on your branch.
4. Update the documentation in both languages and `CHANGELOG.md` if the change is user-visible (see "Documentation" above).
5. Open a pull request describing the change and its motivation. Link any related issue.
6. Be responsive to review feedback — small, incremental follow-up commits are preferred over force-pushed rewrites during review.

## Reporting bugs and requesting features

Use the GitHub issue templates. Search existing issues first to avoid duplicates.

## Security issues

Do not open a public issue for a security vulnerability. See [SECURITY.md](SECURITY.md).
