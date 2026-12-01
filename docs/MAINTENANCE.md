# Maintainer Standard Operating Procedure (SOP)

This document is for the repository owner. It covers internal maintenance tasks and the release process using GitKraken GitFlow.

---

## The Release Ceremony

Follow these steps to release a new version of `dotnet-setversion`.

### 1. Maintain the Version on Develop
Whenever changes are merged into `develop`, determine if a version bump is required:
- **First merge since last release:** Always required.
- **Escalation:** Bump from Patch to Minor if new features were added, or to Major if breaking changes (like dropping .NET versions) were introduced.
- **Action:** Update `GitVersion.yml` on the `develop` branch immediately after merging.
- **Commit:** Commit and push this change.

### 2. Start the Release
- Open GitKraken and ensure you are on the updated `develop` branch.
- Click the **GitFlow** button and select **Start Release**.
- Enter the version number (e.g., `4.0.0`). 
- *Note: Since GitVersion.yml is already updated, this branch is ready for final verification.*

### 3. Finish the Release
- In GitKraken, click the **GitFlow** button and select **Finish Release**.
- Ensure the following are checked:
  - Merge into master
  - Merge into develop
  - Tag the release (e.g., `v4.0.0`)
- Click **Finish Release**.

### 4. Push to GitHub
GitKraken performs merges and tagging locally. You must manually push the updates:
- Push the `master` branch.
- Push the `develop` branch.
- Push the new **Tag**.

---

## Publishing to NuGet (Trusted Publishing)

Releases are published to nuget.org by the `publish` job of the GitHub Actions workflow `.github/workflows/build.yml`. It runs only on pushes to `master` (i.e. after you push `master` in step 4 above), after the `build` job has versioned, packed and tested the package.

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
- **The push reports that the version already exists:** the job uses `--skip-duplicate`, so re-running a release is harmless. Bump `GitVersion.yml` if you meant to ship a new version.
