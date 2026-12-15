#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
generator="$root/scripts/fhem-changed.pl"

actual=$(perl "$generator" 1.2.3 <<'INPUT'
## 1.2.30 — 2026-12-15
- Wrong version.
## 1.2.3 — 2026-12-14

- **Faster** saves with
  `Cpanel::JSON::XS`.

- See [issue #16](https://example.org/16).
### Tests
- Internal details.
## 1.2.2 — 2026-12-13
- Older change.
INPUT
)
diff -u - <(printf '%s\n' "$actual") <<'EXPECTED'
PresenceSimulation v1.2.3 (2026-12-14)
- Faster saves with Cpanel::JSON::XS.
- See issue #16.
Details: https://github.com/Flachzange/FHEMPresenceSimulation/releases/tag/v1.2.3
EXPECTED

header='## 1.2.3 — 2026-12-14'
for invalid in '## 1.2.30 — 2026-12-14\n- Missing version' "$header" \
    "$header\n### Tests\n- No public notes" "$header\n- Duplicate\n$header\n- Again" \
    "$header\n$(printf -- '- Note %s\n' {1..24})"; do
    if printf '%b\n' "$invalid" | perl "$generator" 1.2.3 >/dev/null 2>&1; then
        echo "Unexpectedly accepted invalid changelog: $invalid" >&2
        exit 1
    fi
done

if [[ $# -eq 1 ]]; then
    mapfile -t lines < "$1"
    (( ${#lines[@]} >= 3 && ${#lines[@]} <= 25 ))
    [[ ${lines[0]} =~ ^PresenceSimulation\ v([0-9]+\.[0-9]+\.[0-9]+)\ \([0-9]{4}-[0-9]{2}-[0-9]{2}\)$ ]]
    version=${BASH_REMATCH[1]}
    [[ ${lines[-1]} == "Details: https://github.com/Flachzange/FHEMPresenceSimulation/releases/tag/v$version" ]]
    for line in "${lines[@]:1:${#lines[@]}-2}"; do
        [[ $line == '- '?* ]]
    done
fi
