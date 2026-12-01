# Contributing to dotnet-setversion

Thank you for helping keep `dotnet-setversion` up to date! As .NET evolves, this tool needs a yearly update to support the latest SDKs and features.

## What Is Automated

Most of the yearly update now happens without anyone having to remember it:

* **New .NET versions:** the [`Detect new .NET major`](.github/workflows/dotnet-new-major.yml) workflow runs every Monday. When Microsoft's [release metadata](https://builds.dotnet.microsoft.com/dotnet/release-metadata/releases-index.json) shows a new major .NET version has gone GA and this tool does not target it yet, it has Claude make the changes in the steps below and opens a pull request into `develop` titled `feat: add support for .NET <N>`. It skips the run if an open pull request or issue for that version exists already, so a contributor's PR takes precedence.
* **Package updates:** [Dependabot](.github/dependabot.yml) opens one grouped pull request a month for NuGet packages and one for GitHub Actions, against `develop`. Major updates of the `System.*` packages (such as `System.Text.Json`) are left for the yearly .NET update, because their major version follows the .NET release and may drop older target frameworks.
* **Verification:** every pull request runs the [`Build`](.github/workflows/build.yml) workflow: build, integration tests, and a smoke test of the packed tool in the official `mcr.microsoft.com/dotnet/sdk:<N>.0` container for every targeted framework (see [Smoke tests](#smoke-tests)).

You can still do the update by hand (for example if the automation failed or you want to contribute it yourself). The steps are below.

## The Yearly Update Workflow

When a new version of .NET is released, follow these steps to prepare a Pull Request.

### 1. Update Project Dependencies
Update all `PackageReference` versions in all `.csproj` files to their latest stable releases. This includes:
* `System.Text.Json`
* `Microsoft.NET.Test.Sdk`
* `xunit` and its runners

`dotnet list <project> package --outdated` lists them.

### 2. Target the New Framework
Update the `<TargetFrameworks>` list in both `src/dotnet-setversion/dotnet-setversion.csproj` and `test/integration/integration.csproj`:
* **Add the new version:** Add the latest target (e.g., `net11.0`) to the `<TargetFrameworks>` list.
* **Never drop a target framework as part of this update**, even one that is out of support. If a package's newest version no longer supports an older target framework, keep the framework and use conditional `PackageReference`s instead: the new version for the frameworks it supports, and the newest version that still supports the older ones for the rest. See how `System.Text.Json` is referenced for an example.
* **Note on Versioning:** Adding a new .NET version is a **Minor** change. Dropping support for an older version is a **Major (Breaking)** change, and the owner decides when to do it.

### 3. Update Integration Test Metadata
The integration tests use a hardcoded example project file to verify the tool's behavior.
* Navigate to `test/integration/TestHelper.cs`.
* Update the `ExampleCsprojFile` string to target the newest .NET version.

### 4. CI Needs No Changes
`.github/workflows/build.yml` reads `<TargetFrameworks>` from `src/dotnet-setversion/dotnet-setversion.csproj` and derives everything else from it: the .NET SDKs it installs, the smoke-test matrix, and the SDK used to publish. Adding the framework to the csproj is enough.
* **Do not rename the workflow file:** nuget.org's Trusted Publishing policy refers to it by name (see `docs/MAINTENANCE.md`).

### 5. Leave the Version Alone
Do not edit `.release-please-manifest.json`, `release-please-config.json` or `CHANGELOG.md`. [release-please](https://github.com/googleapis/release-please) works out the next version from the [Conventional Commits](https://www.conventionalcommits.org/) merged since the last release, so the commit (or pull request) title is what matters:
* `feat: add support for .NET <N>` makes the next release a **Minor** version (e.g. `4.1.0` → `4.2.0`).
* `fix: ...` makes it a **Patch** version.
* `feat!: ...`, or a `BREAKING CHANGE:` footer, makes it a **Major** version. Use it only when dropping a target framework, which is the owner's call.
* `build:`, `ci:`, `docs:`, `chore:`, `test:` and `refactor:` do not trigger a release on their own.

### 6. Local Verification
Before submitting, ensure your local environment is clean:
1. **Compile:** Run `dotnet build`. There should be no errors and no new warnings.
2. **Test:** Run `dotnet test`. This will run the suite against all targeted frameworks. All tests must pass.
3. **Smoke test (optional):** see below. CI runs it for you on every pull request.

## Smoke Tests

[`test/smoke/run.sh`](test/smoke/run.sh) installs a packed `.nupkg` as a global tool and runs it on brand-new projects created with `dotnet new` for one target framework: `setversion 1.2.3-beta.4`, `setversion @sem.ver` (plain and JSON), and `setversion -r 2.0.0` across two projects. It builds and runs the generated app and checks the assembly version and informational version it reports.

CI runs it once per targeted framework inside `mcr.microsoft.com/dotnet/sdk:<N>.0`, where only the .NET `<N>` runtime is installed, so each leg proves the package's `tools/net<N>.0` build works. To run it locally with Docker:

```bash
cp README.md src/dotnet-setversion/README.md
dotnet pack src/dotnet-setversion -c Release -o release/smoke -p:Version=0.0.0-local.1
docker run --rm -v "$PWD:/repo:ro" mcr.microsoft.com/dotnet/sdk:10.0 bash /repo/test/smoke/run.sh /repo/release/smoke net10.0
```

## Submitting Your Changes

1. **Branching:** Create a feature branch from `develop` (e.g., `feat/dotnet-11-support`).
2. **Pull Request:** Open your PR against the **`develop`** branch of the main repository. Give it a Conventional Commits title such as `feat: add support for .NET <N>`: PRs are squash-merged, so the title becomes the commit release-please reads. Include ".NET <N>" in the title, so the automation sees it and does not open a second PR for the same version.
3. **Documentation:** In your PR description, clearly state if any older .NET versions were dropped, so the maintainer can mark it as a breaking change.
