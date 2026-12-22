#!/usr/bin/env bash
# The Renovate configuration of this repository, as its acceptance criteria.
#
# ONN-24  AC-1: renovate.json exists at the repository root and matches the
#               configuration the board approved (compared as JSON, so key
#               order and whitespace do not matter).
# ONN-24  AC-2: renovate-config-validator accepts it, exit code 0. The same
#               command runs in all seven OnnoH repositories (ONN-627 AC-6).
# ONN-627 AC-1: a package rule puts every GitHub Actions update in one pull
#               request, majors included.
# ONN-627 AC-2: Renovate opens pull requests on a weekly schedule, read in
#               Europe/Amsterdam; a security update does not wait for it.
# ONN-627 AC-3: the Dependency Dashboard is off, so Renovate files no issue.
# ONN-627 AC-4: automerge appears nowhere: the ruleset on main wants QA's
#               approval, so Renovate could never merge anything itself.
#
# Run from the dependency gate (ci/dependency-audit.py): renovate.json decides
# how this repository's dependencies are updated, so it is checked where the
# dependencies are.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${repo_root}"

# The configuration of ONN-24 as ONN-627 rewrote it, verbatim.
read -r -d '' expected <<'JSON' || true
{
  "$schema": "https://docs.renovatebot.com/renovate-schema.json",
  "extends": ["config:recommended"],
  "timezone": "Europe/Amsterdam",
  "schedule": ["before 6am on monday"],
  "dependencyDashboard": false,
  "vulnerabilityAlerts": {
    "description": "A security update does not wait for the weekly window.",
    "schedule": ["at any time"]
  },
  "packageRules": [
    {
      "description": "Every GitHub Actions update in one pull request, majors included.",
      "matchManagers": ["github-actions"],
      "groupName": "github-actions",
      "separateMajorMinor": false
    }
  ]
}
JSON

if [[ ! -f renovate.json ]]; then
  echo "ONN-24 AC-1 FAIL: no renovate.json at the repository root." >&2
  exit 1
fi

if ! jq -e . renovate.json >/dev/null; then
  echo "ONN-24 AC-1 FAIL: renovate.json is not valid JSON." >&2
  exit 1
fi

if ! diff -u --label 'expected (ONN-24, ONN-627)' <(jq -S . <<<"${expected}") \
  --label 'renovate.json' <(jq -S . renovate.json); then
  echo "ONN-24 AC-1 FAIL: renovate.json differs from the approved configuration." >&2
  exit 1
fi

echo "ONN-24 AC-1 OK: renovate.json matches the approved configuration."

# The ONN-627 criteria one by one, so a red check names the criterion it broke
# instead of only the diff above.
fail() {
  echo "$1 FAIL: $2" >&2
  exit 1
}

jq -e '
  [.packageRules[]?
   | select(.matchManagers == ["github-actions"]
            and (.groupName // "") != ""
            and .separateMajorMinor == false)]
  | length == 1' renovate.json >/dev/null ||
  fail "ONN-627 AC-1" "no package rule groups every GitHub Actions update (matchManagers, groupName, separateMajorMinor false)."
echo "ONN-627 AC-1 OK: every GitHub Actions update comes as one pull request."

jq -e '(.schedule | length) > 0 and .timezone == "Europe/Amsterdam"' renovate.json >/dev/null ||
  fail "ONN-627 AC-2" "renovate.json has no schedule in Europe/Amsterdam."
jq -e '.vulnerabilityAlerts.schedule == ["at any time"]' renovate.json >/dev/null ||
  fail "ONN-627 AC-2" "a security update would wait for the weekly window."
echo "ONN-627 AC-2 OK: weekly pull requests, security updates at any time."

jq -e '.dependencyDashboard == false' renovate.json >/dev/null ||
  fail "ONN-627 AC-3" "the Dependency Dashboard is not off."
echo "ONN-627 AC-3 OK: no Dependency Dashboard issue."

if grep -qi 'automerge' renovate.json; then
  fail "ONN-627 AC-4" "renovate.json still mentions automerge; the ruleset on main wants QA's approval."
fi
echo "ONN-627 AC-4 OK: nothing automerges."

# Unpinned on purpose: validating against the current Renovate is what catches
# an option this repository uses being deprecated or renamed.
if ! command -v npx >/dev/null; then
  echo "ONN-24 AC-2 FAIL: npx is not available, cannot run renovate-config-validator." >&2
  exit 1
fi

if ! npx --yes --package renovate renovate-config-validator renovate.json; then
  echo "ONN-24 AC-2 FAIL: renovate-config-validator rejected renovate.json." >&2
  exit 1
fi

echo "ONN-24 AC-2 OK: renovate-config-validator exited 0."
