# Maintainer Standard Operating Procedure (SOP)

This document is for the repository owner. It covers internal maintenance tasks and the release process.

---

## The Yearly .NET Update (Automated)

Each November a new .NET version ships. The update that adds it (described for contributors in `CONTRIBUTING.md`) is automated:

1. The **Detect new .NET major** workflow (`.github/workflows/dotnet-new-major.yml`) runs every Monday. When a new major .NET version has gone GA and `src/dotnet-setversion/dotnet-setversion.csproj` does not target it, it runs Claude to add the target framework, update packages and the integration tests, pushes `automation/dotnet-<N>-support`, opens a PR into `develop` titled `feat: add support for .NET <N>`, requests your review, and starts the **Build** workflow on it.
2. It does not touch the version. Its `feat:` title makes release-please turn the next release into a minor version bump.
3. It never drops a target framework. Frameworks that Microsoft no longer supports are listed in the PR description for you to decide on (dropping one is a major version bump).
4. If it cannot open the PR, it opens an issue titled `Add support for .NET <N> (automation failed)` and assigns it to you. While that issue (or any open PR or issue with ".NET <N>" in its title) exists, later runs do nothing. Close it to let the next run retry.

**Your steps:**
1. Wait for the PR's **Build** checks to finish. They must all be green: `build`, every `smoke (net<N>.0)` leg (the packed tool installed and run in the official `mcr.microsoft.com/dotnet/sdk:<N>.0` image for each targeted framework), and **Smoke tests passed**.
2. Review the diff and the PR description, then squash-merge into `develop`, keeping the `feat: add support for .NET <N>` title.
3. Release to `master` as described in [The Release Ceremony](#the-release-ceremony). Publishing fails loudly if the version is already on nuget.org or cannot be installed from there afterwards.

To check the detector without waiting for Monday, run it from the repository's **Actions** tab → **Detect new .NET major** → **Run workflow**. Tick **dry-run** to only see what it finds (the run's notices say which version it picked and why it did or did not act).

### One-Time Setup
The detector needs these repository settings (**Settings** on GitHub):

| Setting | Where | Why |
| --- | --- | --- |
| Secret `CLAUDE_CODE_OAUTH_TOKEN`: run `claude setup-token` locally (signed in to your Claude subscription) and paste the token it prints | Secrets and variables → Actions → New repository secret | Authenticates Claude on your Claude subscription, so runs are not billed to an API account. `ANTHROPIC_API_KEY` is deliberately not used. The token expires after about a year; if the detector fails at **Check Claude credentials** or at the Claude step with an authentication error, create a new one and replace the secret. |
| **Allow GitHub Actions to create and approve pull requests** (enabled as of December 2026) | Actions → General → Workflow permissions | Lets the detector, and release-please in `build.yml`, open PRs with the built-in `GITHUB_TOKEN`. |

Dependabot needs no setup: it reads `.github/dependabot.yml` from the default branch (`develop`). The detector's weekly schedule likewise runs from the default branch. No other secrets are needed. The PR is pushed and opened with the workflow's own `GITHUB_TOKEN`, so the detector cannot change files under `.github/`; it does not need to, because `build.yml` derives its SDK list and smoke-test matrix from `<TargetFrameworks>`.

If you protect `develop` with required status checks, require **Smoke tests passed** rather than the individual `smoke (net<N>.0)` legs, whose names change every year.

## Dependency Updates (Dependabot)

Dependabot opens a grouped PR each month for NuGet packages and one for GitHub Actions, against `develop`. Merge them when the **Build** checks are green. Major updates of `System.*` packages are ignored there and come with the yearly .NET update instead.

Dependabot's commits are `build(deps):` and `ci(deps):`, which release-please does not release on their own. If you want a release that only ships updated packages, see [Releasing without a feat or fix](#releasing-without-a-feat-or-fix).

---

## The Release Ceremony

Versions come from [release-please](https://github.com/googleapis/release-please). Nobody edits a version file: the next version is worked out from the [Conventional Commits](https://www.conventionalcommits.org/) that reached `master` since the last release.

| Commits since the last release | Next version |
| --- | --- |
| any `feat!:`, `fix!:` or `BREAKING CHANGE:` footer (e.g. dropping a .NET version) | Major |
| any `feat:` (e.g. the yearly .NET update) | Minor |
| any `fix:`, `perf:` or `revert:` | Patch |
| only `build:`, `ci:`, `docs:`, `chore:`, `test:`, `refactor:` | no release |

The last released version is kept in `.release-please-manifest.json`, and `release-please-config.json` configures release-please. It runs as the `release-please` job of `.github/workflows/build.yml`, on `master` only, after the smoke tests pass.

Work lands on `develop` through squash-merged PRs. A release is a PR from `develop` into `master` that you merge with a merge commit; there are no release branches.

### 1. Test Publishing with a Prerelease (Optional)
Do this before a release when publishing has changed or not been used for a while. It pushes a release candidate to nuget.org through the same `publish` job, so a broken policy or package shows up before the real release.
- On GitHub, open **Actions → Build → Run workflow**, choose `develop`, tick **Publish a prerelease**, and run it.
- The package is published as `<last release with patch + 1>-rc.<run number>` (e.g. `4.1.1-rc.27`), whatever the next release turns out to be: it only proves publishing works. The run's **Wait until installable from nuget.org** step names it. Each run gets a new number, so you can retry.
- Check it installs and runs:
  ```bash
  dotnet tool install -g dotnet-setversion --version 4.1.1-rc.27
  setversion --help
  dotnet tool uninstall -g dotnet-setversion
  ```
- Users don't get it unless they ask for it, as `dotnet tool install` and `dotnet tool update` skip prereleases by default. To also hide it from nuget.org search, unlist it on the package's **Manage** page. nuget.org never deletes a version, so an unlisted one can still be installed by its exact number.

### 2. Merge Develop into Master
- Open a PR from `develop` into `master` (e.g. titled `chore: release`).
- Wait for its **Build** checks to go green, then merge it with **Create a merge commit**. Do not squash: `develop` and `master` must share history, and release-please reads the individual commits. The `master` ruleset allows only merge commits, so the other buttons are greyed out.

### 3. Merge the Release Pull Request
- The push to `master` runs **Build**. Once the smoke tests pass, release-please opens (or updates) a pull request titled `chore: release X.Y.Z` that sets the version in `.release-please-manifest.json` and adds the release notes to `CHANGELOG.md`. It also starts **Build** on that pull request.
- Check the version and the notes. To get a different version, see [Choosing the version yourself](#choosing-the-version-yourself).
- Merge it. That push to `master` runs **Build** again; this time release-please tags `vX.Y.Z` and creates the GitHub release, the `publish` job pushes `X.Y.Z` to nuget.org, and the `sync-develop` job merges `master` back into `develop`. Nothing is published until you merge the release pull request.

### Choosing the version yourself
Add a `Release-As: X.Y.Z` footer to any commit that reaches `master` (for example in the squash-merge message of a PR into `develop`), and release-please uses that version instead.

### Releasing without a feat or fix
When only `build:`/`ci:` commits (such as Dependabot's) have landed, release-please opens no release pull request. To release anyway, merge a commit with a `fix:` title (for example, squash-merge the Dependabot PR as `fix(deps): ...`) or use a `Release-As:` footer.

### Repository Settings for Releases
| Setting | Where | Why |
| --- | --- | --- |
| **Allow merge commits** and **Allow squash merging** both on | General → Pull Requests | Merge commits for `develop` → `master`; squash for everything into `develop`. |
| Ruleset `master`: require a pull request, allowed merge method **Merge** only; repository admins may bypass | Rules → Rulesets | Stops `master` being squashed or pushed to directly. The admin bypass is for emergencies. |
| No pull request rule on `develop` | | The `sync-develop` job pushes the release commit to `develop` directly with `GITHUB_TOKEN`. |

When merging feature or Dependabot PRs into `develop`, pick **Squash and merge**: GitHub remembers the last method you used per repository.

---

## Publishing to NuGet (Trusted Publishing)

Releases are published to nuget.org by the `publish` job of the GitHub Actions workflow `.github/workflows/build.yml`. It runs when release-please creates a release on `master` (i.e. after you merge the release pull request in step 3 above), and when you run the workflow by hand on `develop` to publish a prerelease (step 1). Either way it runs only after the `build` and smoke-test jobs have versioned, packed and tested the package. Other pushes to `master` publish nothing.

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
- **`Check version is not yet on nuget.org` fails:** the package's version is already published, or does not match the release release-please just created. Check `.release-please-manifest.json` and the `vX.Y.Z` tags on `master` against nuget.org. To move on, delete the GitHub release and tag release-please created and release again with a `Release-As:` footer. Nothing was published by the failed run.
- **The smoke tests fail on the release pull request's merge:** release-please creates no release and nothing is published. Fix the cause, then re-run the failed jobs (or push the fix to `master`); release-please creates the release on the next successful run.
- **`sync-develop` fails:** `master` does not merge cleanly into `develop`. Merge it by hand and push `develop`. The release itself is unaffected.
- **`Wait until installable from nuget.org` fails:** the push was accepted but the version could not be installed within 30 minutes. Check the package page on nuget.org and the package owner's email for validation errors. If it shows up later, the release is fine; re-running the job would now fail at the version check, which is expected.
