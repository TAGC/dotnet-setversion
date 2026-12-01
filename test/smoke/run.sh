#!/usr/bin/env bash
# End-to-end smoke test for a packed dotnet-setversion .nupkg.
#
# Installs the package as a global tool and exercises it on brand-new projects
# created by `dotnet new` for one target framework, then builds and runs them
# to check the versions that end up in the compiled assembly.
#
# CI runs this inside the official mcr.microsoft.com/dotnet/sdk:<N>.0 image,
# where only the .NET <N> runtime exists, so the tool has to run its own
# tools/net<N>.0 build. That is the point: it proves each targeted framework
# ships a working tool.
#
# Usage: test/smoke/run.sh <directory containing the .nupkg> <tfm, e.g. net10.0>

set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "usage: $0 <package-dir> <tfm>" >&2
  exit 2
fi

package_dir="$(cd "$1" && pwd)"
tfm="$2"
major="${tfm#net}"
major="${major%%.*}"

export DOTNET_NOLOGO=1
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export DOTNET_SKIP_FIRST_TIME_EXPERIENCE=1

failures=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; failures=$((failures + 1)); }
section() { echo; echo "=== $* ==="; }

# expect_equal <description> <expected> <actual>
expect_equal() {
  if [ "$2" = "$3" ]; then
    pass "$1 ($3)"
  else
    fail "$1: expected '$2', got '$3'"
  fi
}

# expect_version_element <csproj> <version>
expect_version_element() {
  if grep -q "<Version>$2</Version>" "$1"; then
    pass "$1 has <Version>$2</Version>"
  else
    fail "$1 does not contain <Version>$2</Version>:"
    cat "$1" >&2
  fi
}

# Replaces the generated Program.cs with one that prints
# "<AssemblyVersion>|<AssemblyInformationalVersion>".
write_version_printer() {
  cat > "$1/Program.cs" <<'EOF'
using System;
using System.Reflection;

var assembly = Assembly.GetEntryAssembly()!;
var informational = assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()!.InformationalVersion;
Console.WriteLine($"{assembly.GetName().Version}|{informational}");
EOF
}

# run_app <project dir>: builds and runs the app, printing its version line.
# IncludeSourceRevisionInInformationalVersion=false stops the SDK appending
# "+<commit sha>" when the working directory happens to be inside a git repo.
run_app() {
  dotnet run --project "$1" -c Release -p:IncludeSourceRevisionInInformationalVersion=false | tail -n 1 | tr -d '\r'
}

section "Environment"
dotnet --info | sed -n '1,/^$/p'
echo "Installed runtimes:"
dotnet --list-runtimes
if dotnet --list-runtimes | grep '^Microsoft.NETCore.App ' | grep -v "^Microsoft.NETCore.App $major\." >/dev/null; then
  echo "NOTE: runtimes other than .NET $major are installed; the tool may not be running its $tfm build."
fi

section "Install the tool from $package_dir"
shopt -s nullglob
packages=("$package_dir"/dotnet-setversion.*.nupkg)
shopt -u nullglob
if [ "${#packages[@]}" -ne 1 ]; then
  echo "Expected exactly one dotnet-setversion.*.nupkg in $package_dir, found ${#packages[@]}" >&2
  exit 1
fi
package_file="$(basename "${packages[0]}")"
package_version="${package_file#dotnet-setversion.}"
package_version="${package_version%.nupkg}"
echo "Package version: $package_version"

dotnet tool install --global dotnet-setversion --version "$package_version" --add-source "$package_dir"
export PATH="$PATH:$HOME/.dotnet/tools"
command -v setversion

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cd "$work"

section "setversion 1.2.3-beta.4 on a new $tfm console app"
dotnet new console -n App -f "$tfm" -o app
write_version_printer app
(cd app && setversion 1.2.3-beta.4)
expect_version_element app/App.csproj 1.2.3-beta.4
output="$(run_app app)"
expect_equal "assembly version" "1.2.3.0" "${output%%|*}"
expect_equal "informational version" "1.2.3-beta.4" "${output#*|}"

section "setversion @sem.ver (plain version string)"
echo "3.4.5-rc.1" > app/sem.ver
(cd app && setversion @sem.ver)
expect_version_element app/App.csproj 3.4.5-rc.1
output="$(run_app app)"
expect_equal "assembly version" "3.4.5.0" "${output%%|*}"
expect_equal "informational version" "3.4.5-rc.1" "${output#*|}"

section "setversion @sem.ver (JSON)"
cat > app/sem.ver <<'EOF'
{
  "Version": {
    "Major": 6,
    "Minor": 7,
    "Patch": 8
  }
}
EOF
(cd app && setversion @sem.ver)
expect_version_element app/App.csproj 6.7.8
output="$(run_app app)"
expect_equal "assembly version" "6.7.8.0" "${output%%|*}"
expect_equal "informational version" "6.7.8" "${output#*|}"

section "setversion -r 2.0.0 across two projects"
mkdir multi
dotnet new console -n Cli -f "$tfm" -o multi/Cli
dotnet new classlib -n Lib -f "$tfm" -o multi/src/Lib
write_version_printer multi/Cli
(cd multi && setversion -r 2.0.0)
expect_version_element multi/Cli/Cli.csproj 2.0.0
expect_version_element multi/src/Lib/Lib.csproj 2.0.0
output="$(run_app multi/Cli)"
expect_equal "assembly version" "2.0.0.0" "${output%%|*}"
expect_equal "informational version" "2.0.0" "${output#*|}"
dotnet build multi/src/Lib -c Release
lib_version="$(dotnet msbuild multi/src/Lib -getProperty:Version)"
expect_equal "Lib Version property" "2.0.0" "$lib_version"

section "Result"
if [ "$failures" -ne 0 ]; then
  echo "$failures check(s) failed for $tfm" >&2
  exit 1
fi
echo "All smoke checks passed for $tfm with dotnet-setversion $package_version"
