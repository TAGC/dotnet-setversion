# Maintainer Standard Operating Procedure (SOP)

This document is for the repository owner. It covers internal maintenance tasks and the release process using GitKraken GitFlow.

---

## The Yearly .NET Update (Automated)

Each November a new .NET version ships. The update that adds it (described for contributors in `CONTRIBUTING.md`) is automated:

1. The **Detect new .NET major** workflow (`.github/workflows/dotnet-new-major.yml`) runs every Monday. When a new major .NET version has gone GA and `src/dotnet-setversion/dotnet-setversion.csproj` does not target it, it runs Claude to add the target framework, update packages and the integration tests, sets `next-version` in `GitVersion.yml` to the next minor version, pushes `automation/dotnet-<N>-support`, opens a PR into `develop` titled `feat: add support for .NET <N>`, requests your review, and starts the **Build** workflow on it.
2. It never drops a target framework. Frameworks that Microsoft no longer supports are listed in the PR description for you to decide on (dropping one is a major version bump).
3. If it cannot open the PR, it opens an issue titled `Add support for .NET <N> (automation failed)` and assigns it to you. While that issue (or any open PR or issue with ".NET <N>" in its title) exists, later runs do nothing. Close it to let the next run retry.

**Your steps:**
1. Wait for the PR's **Build** checks to finish. They must all be green: `build`, every `smoke (net<N>.0)` leg (the packed tool installed and run in the official `mcr.microsoft.com/dotnet/sdk:<N>.0` image for each targeted framework), and **Smoke tests passed**.
2. Review the diff and the PR description, then merge into `develop`.
3. Release to `master` as described in [The Release Ceremony](#the-release-ceremony). Publishing fails loudly if the version is already on nuget.org or cannot be installed from there afterwards.

To check the detector without waiting for Monday, run it from the repository's **Actions** tab → **Detect new .NET major** → **Run workflow**. Tick **dry-run** to only see what it finds (the run's notices say which version it picked and why it did or did not act).

### One-Time Setup
The detector needs these repository settings (**Settings** on GitHub):

| Setting | Where | Why |
| --- | --- | --- |
| Secret `CLAUDE_CODE_OAUTH_TOKEN`: run `claude setup-token` locally (signed in to your Claude subscription) and paste the token it prints | Secrets and variables → Actions → New repository secret | Authenticates Claude on your Claude subscription, so runs are not billed to an API account. `ANTHROPIC_API_KEY` is deliberately not used. The token expires after about a year; if the detector fails at **Check Claude credentials** or at the Claude step with an authentication error, create a new one and replace the secret. |
| **Allow GitHub Actions to create and approve pull requests** (enabled as of December 2026) | Actions → General → Workflow permissions | Lets the workflow open the PR with the built-in `GITHUB_TOKEN`. |

Dependabot needs no setup: it reads `.github/dependabot.yml` from the default branch (`develop`). The detector's weekly schedule likewise runs from the default branch. No other secrets are needed. The PR is pushed and opened with the workflow's own `GITHUB_TOKEN`, so the detector cannot change files under `.github/`; it does not need to, because `build.yml` derives its SDK list and smoke-test matrix from `<TargetFrameworks>`.

If you protect `develop` with required status checks, require **Smoke tests passed** rather than the individual `smoke (net<N>.0)` legs, whose names change every year.

## Dependency Updates (Dependabot)

Dependabot opens a grouped PR each month for NuGet packages and one for GitHub Actions, against `develop`. Merge them when the **Build** checks are green. Major updates of `System.*` packages are ignored there and come with the yearly .NET update instead.

Merging a Dependabot PR does not bump `GitVersion.yml`; do that yourself before the next release (see below).

---

## The Release Ceremony

Follow these steps to release a new version of `dotnet-setversion`.

### 1. Maintain the Version on Develop
`GitVersion.yml` sets every branch's `increment` to `None` (under `calculation:`, GitVersion 7's nested layout), so GitVersion never bumps the version by itself: `next-version` is the version that gets released. The yearly .NET PR bumps it for you. For any other change merged into `develop`, determine if a version bump is required:
- **First merge since last release:** Always required.
- **Escalation:** Bump from Patch to Minor if new features were added, or to Major if breaking changes (like dropping .NET versions) were introduced.
- **Action:** Update `GitVersion.yml` on the `develop` branch immediately after merging.
- **Commit:** Commit and push this change.

### 2. Start the Release
- Open GitKraken and ensure you are on the updated `develop` branch.
- Click the **GitFlow** button and select **Start Release**.
- Enter the version number (e.g., `4.0.0`). 
- *Note: Since GitVersion.yml is already updated, this branch is ready for final verification.*

### 3. Test Publishing with a Prerelease (Optional)
Do this before a release when publishing has changed or not been used for a while (for example, the first release after setting up Trusted Publishing). It pushes a release candidate to nuget.org through the same `publish` job, so a broken policy or package shows up before the real release.
- Push the release branch (e.g. `release/4.1.0`) to GitHub.
- On GitHub, open **Actions → Build → Run workflow**, choose the release branch, tick **Publish a prerelease**, and run it.
- The package is published as `<version>-rc.<run number>` (e.g. `4.1.0-rc.27`); the run's **Wait until installable from nuget.org** step names it. Each run gets a new number, so you can retry.
- Check it installs and runs:
  ```bash
  dotnet tool install -g dotnet-setversion --version 4.1.0-rc.27
  setversion --help
  dotnet tool uninstall -g dotnet-setversion
  ```
- Users don't get it unless they ask for it, as `dotnet tool install` and `dotnet tool update` skip prereleases by default. To also hide it from nuget.org search, unlist it on the package's **Manage** page. nuget.org never deletes a version, so an unlisted one can still be installed by its exact number.

### 4. Finish the Release
- In GitKraken, click the **GitFlow** button and select **Finish Release**.
- Ensure the following are checked:
  - Merge into master
  - Merge into develop
  - Tag the release (e.g., `v4.0.0`)
- Click **Finish Release**.

### 5. Push to GitHub
GitKraken performs merges and tagging locally. You must manually push the updates:
- Push the `master` branch.
- Push the `develop` branch.
- Push the new **Tag**.

---

## Publishing to NuGet (Trusted Publishing)

Releases are published to nuget.org by the `publish` job of the GitHub Actions workflow `.github/workflows/build.yml`. It runs on pushes to `master` (i.e. after you push `master` in step 5 above), and when you run the workflow by hand on a `release/*` branch to publish a prerelease (step 3). Either way it runs only after the `build` and smoke-test jobs have versioned, packed and tested the package.

No NuGet API key is stored anywhere. The job uses [NuGet Trusted Publishing](https://learn.microsoft.com/en-us/nuget/nuget-org/trusted-publishing): the `NuGet/login` action swaps a GitHub OIDC token for a temporary API key that is valid for one hour, and `dotnet nuget push` uses it. There is nothing to rotate.

### The Trusted Publishing Policy
Publishing works only while a matching policy exists on nuget.org. To view or recreate it, log in to [NuGet.org](https://www.nuget.org) as `davidfallah`, click your username, and choose **Trusted Publishing**. The policy must have:

| Field | Value |
| --- | --- |
| Policy Name | `dotnet-setversion GitHub Actions` (any name works) |
| Package Owner | `davidfallah` |
| CI/CD Provider | GitHub Actions |
| Repository Owner | `TAGC` |
| Repository | `dotnet-setversion` |
| Workflow File | `build.yml` (file name only, without `.github/workflows/`) |
| Environment | *(leave empty)* |
| Scopes | Push → *Push only new package versions* |
| Glob Patterns and Packages | `dotnet-setversion` |

Notes:
- The workflow's `NuGet/login` step passes `user: davidfallah`. If package ownership moves to another account or organisation, update both the policy owner and that `user` input.
- Renaming `build.yml`, moving the repository, or renaming the `TAGC` owner breaks publishing until the policy is updated.
- A new policy may show as **temporarily active for 7 days**. It becomes permanently active after the first successful publish. If it lapses before that, restart the 7-day window from the Trusted Publishing page.

### If Publishing Fails
- **`NuGet/login` fails, or the push returns `401 Unauthorized` / `403 Forbidden`:** check that the policy above exists, is active, and that its values match the repository and workflow file exactly.
- **`Check version is not yet on nuget.org` fails:** the version GitVersion produced is already published, almost always because `next-version` in `GitVersion.yml` was not bumped before the release. Bump it on `develop`, merge into `master` (a new release), and push. Nothing was published by the failed run.
- **`Wait until installable from nuget.org` fails:** the push was accepted but the version could not be installed within 30 minutes. Check the package page on nuget.org and the package owner's email for validation errors. If it shows up later, the release is fine; re-running the job would now fail at the version check, which is expected.
