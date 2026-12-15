# PresenceSimulation for FHEM

`98_PresenceSimulation.pm` learns completed device on/off sessions and creates a rolling probabilistic presence model. Training data can come from live FHEM events, manual DbLog imports, or automatic DbLog imports. Command targets and observed reading devices can be configured separately. The model can be tested in dry-run mode or used for real playback.

## Installation

### FHEM update source

After the first successful Pages deployment, enter these commands separately
in the FHEM command line. Register the source once, inspect the proposed
changes, then install or update only PresenceSimulation.

```text
update add https://flachzange.github.io/FHEMPresenceSimulation/controls_presencesimulation.txt
update check presencesimulation
update all presencesimulation
```

The first update can overwrite a manually installed copy. Back up any local
edits first. Follow FHEM's restart advice after updating. Future general
`update check` and `update` commands include this source. To stop tracking it
without removing the installed module, enter:

```text
update delete https://flachzange.github.io/FHEMPresenceSimulation/controls_presencesimulation.txt
```

### Manual installation

Copy the module to the FHEM module directory:

```text
FHEM/98_PresenceSimulation.pm
```

Load it without restarting FHEM:

```text
reload 98_PresenceSimulation.pm
```

Create an instance:

```text
defmod PresenceSimulation PresenceSimulation
```

A new instance starts safely in `mode=off` and requires at least one valid `deviceNN` attribute.

Version 1.1.12 resumes pending OFF cycles from their persisted attempt count and
confirmation deadline using the regular playback workflow. Restarting does not
grant another retry cycle. The obsolete terminal-failure flag and its special
handling have been removed; persistence schema 3 remains unchanged.

FHEMWEB uses a module-owned default state-icon mapping without creating an
attribute:

```text
off:rc_STOP training:rc_REC dryrun:rc_PLAY playback:rc_PLAYgreen
```

A normal device-specific `devStateIcon` attribute can override this mapping.

## Minimal event-training setup

```text
attr PresenceSimulation device01 device=Light_Kitchen
set PresenceSimulation mode training
```

The compact device definition uses these defaults:

```text
onCommand=on
offCommand=off
reading=state
readingDevice=<device>
onRegex=^on$
offRegex=^off$
minDuration=1
maxDuration=240  # allowed range: minDuration through 1440
```

`device` is the logical model key and receives the two commands. The optional
`readingDevice` supplies live events, current playback feedback, and DbLog history;
it defaults to `device`.

Example with a separate command and observation device:

```text
attr PresenceSimulation device17 device=DOIF_PresenceSimulation_TV onCommand=cmd_1 offCommand=cmd_2 reading=state readingDevice=KODI onRegex=(?i:^(opened|connected)$) offRegex=(?i:^disconnected$) minDuration=1 maxDuration=240
```

PresenceSimulation sends `cmd_1`/`cmd_2` to `DOIF_PresenceSimulation_TV`, but learns
and imports `KODI:state`. The reconstructed sessions remain stored under the logical
name `DOIF_PresenceSimulation_TV`.

## Quick start with DbLog history

```text
attr PresenceSimulation device01 device=Light_Kitchen
attr PresenceSimulation dbLogDevice DbLog
set PresenceSimulation importDbLog 30
get PresenceSimulation importInfo
get PresenceSimulation modelInfo
set PresenceSimulation mode dryrun
```

For each configured logical device, the import queries `readingDevice:reading` and
assigns the reconstructed sessions to `device`. This also makes existing history
from a separate observation device directly usable. Database credentials are
passed to the nonblocking worker through a randomized mode-0600 parameter file and
do not appear in FHEM's visible `BlockingCall` argument.

For daily automatic imports, set the DbLog device first and then use:

```text
attr PresenceSimulation trainingSource dblog
```

## Optional simulation event handler

A FHEM command, command chain, or Perl block can be executed for every
`simulationEvent`:

```text
attr PresenceSimulation eventFn msg @Bewohner msgPrio="" msgText="$EVENT"
```

Temporarily disable only the handler while retaining its complete configuration:

```text
attr PresenceSimulation eventFnEnabled 0
```

Set the value to `1` or delete `eventFnEnabled` to enable execution again. The
effective default is `1`. Disabling the handler does not suppress `simulationEvent`,
restart the module, rebuild the model, or discard pending plans.

## Probability model

For every configured device and time block, the historical block probability is
calculated as:

```text
usable days with at least one start in the block / all usable days
```

`probabilityFactor` is applied once to this block probability and the result is
limited to 100 %. Dry-run and playback then make exactly one decision for each
device/time-block pair. A miss consumes the block. A hit creates one pending plan
whose start minute is sampled from historical positions inside the block and whose
duration is sampled from historical durations. Pending plans are stored in runtime
state, so a save or reload does not repeat the decision. If a blocking condition is
active at the planned start, one `action=blocked` event is emitted with `pending=1`
and `retryUntil=HH:MM`. The plan is checked again on every simulation tick until the
block ends. If the condition clears, `action=on` includes `started=HH:MM` and
`delayed=Nmin`. The delay is subtracted from `duration`, so the originally planned
end time remains unchanged. If less than one full minute remains, the plan expires
without switching or another event. A plan still blocked at the boundary expires
without a second blocked event.

Use this command to inspect the historical and effective values:

```text
get PresenceSimulation probability <device> <HH:MM> [weekday]
```

The current block model intentionally allows at most one simulated start per device
and time block. It does not preserve the complete daily number or order of sessions.

## Safe playback workflow

Check the model and test dry-run output before sending real commands:

```text
get PresenceSimulation modelInfo
set PresenceSimulation mode dryrun
set PresenceSimulation mode playback
```

To stop real playback safely:

```text
set PresenceSimulation mode off
```

Wait until `stoppingPlayback` is `0` before changing device or model attributes.

After PresenceSimulation sends an ON command, an observed OFF state is ignored until
the configured ON state has been seen once. The first ON observation confirms the
managed start. A later OFF observation is then handled as before as an early/manual
shutdown. The planned end time is not extended while confirmation is pending, and the
configured OFF command is still attempted at that time even if ON was never confirmed.
This is especially relevant when `device` and `readingDevice` are different and the
observation source needs time to start.

Once a module-owned OFF command has been sent successfully, an observed OFF can
confirm that stop even if ON was never observed. If the bounded OFF cycle fails,
automatic release and retained failure diagnostics also apply to unconfirmed starts.

An unresolved OFF state is attempted at most three times: immediately, after one
minute, and after another five minutes. If the state is still not confirmed after
the final grace period, PresenceSimulation sends no more automatic OFF commands and
releases the device from managed state without claiming that it is physically off.
The existing `lastError*` readings and the FHEM log report the problem; no additional
failure reading is created. The error remains visible until a later successful
playback ON action clears it or another error supersedes it.

Future playback remains safe after the release: the module sends another ON command
only when the configured observation reading is unambiguously classified as `off`.
Devices that still report `on` or an unknown state are not switched on.

After a restart, the saved attempt count and confirmation deadline remain in
effect. An already confirmed OFF ends management immediately. Otherwise, a cycle
with three attempts waits for any remaining final grace period before automatic
release; no fourth OFF command is sent.

## Diagnostics and blocked-plan behavior

`rawSessionsTodayDiscarded` counts event-training sessions assigned to the current
raw-data calendar day whose rounded duration was outside the configured
`minDuration`/`maxDuration` range. Such sessions remain excluded from
`rawSessionsToday`.

`get PresenceSimulation fileInfo` uses decimal units: values through 1000 bytes are
shown in `B`, then `kB`, `MB`, or `GB` with one decimal place.

Blocked `simulationEvent` values contain the matching `condition` only. A static
`reason=evaluationError` is added only when evaluation itself failed. Configured
expressions and observed values remain in the FHEM log instead of being inserted into
the event text, which keeps `$EVENT` safe for quoted command parameters such as
`msgText="$EVENT"`.

## Persistence

The module stores only raw data and runtime state below `FHEM/FhemUtils`:

```text
PresenceSimulation_Raw_<name>.json
PresenceSimulation_State_<name>.json
```

Starting with 1.1.13, the module uses `Cpanel::JSON::XS` for raw and state
file encoding if it loads successfully. Otherwise the existing `JSON::PP`
encoder is used. On Debian the optional package is `libcpanel-json-xs-perl`.
Reload the module after installation. Reading files, computing configuration
fingerprints and exchanging DbLog worker messages still use `JSON::PP`.
Save timing, validation, backups and the synchronous write path are unchanged.

The probability model is rebuilt in memory. Persistent files and backups are
written with permissions `0600`. Schema version 3 is required. No schema migration
or special legacy-state handling is performed. Unused additional metadata does not
invalidate an otherwise valid schema-3 state and does not control playback.

Version 1.1.1 introduced explicit integer `CORE::time()` values for persisted epoch
timestamps. This avoids fractional `lastCoverageTick` values in FHEM environments
that expose `Time::HiRes::time` in `package main`.

## Documentation

The full English and German command reference is embedded in the module and becomes available through the FHEM command reference after installation.

## Repository development workflow

`98_PresenceSimulation.pm` in the repository root is the only authoritative module
source. Versioned module copies, release ZIP files, MANIFEST files, test transcripts,
and SHA-256 files are generated and are not edited or committed.

Run all source checks locally with:

```bash
scripts/ci.sh
```

Build and independently verify a complete release with:

```bash
scripts/build-release.sh
```

Generated files are written to `dist/`. GitHub Actions runs the same checks for every
push and pull request. A tag matching the embedded module version, for example
`v1.1.13`, builds the release and publishes the verified artifacts through GitHub
Releases.

### Release notes in FHEM

Start each release in `CHANGELOG.md` with `## X.Y.Z — YYYY-MM-DD` and a short
list of user-facing changes. Use `- ` bullets and indent wrapped lines. Put
CI, tests and implementation details under a subheading such as `### Tests`.
The build uses only the introductory bullets of the matching version for
`CHANGED`. Keep them concise. Up to 23 bullets fit alongside the version and
release link. Code spans, bold text and inline links are rendered as plain text.
FHEM shows this summary for the published version even if you skipped releases.

For the update source, select **Settings → Pages → Build and deployment →
Source → GitHub Actions** and allow release tags in the `github-pages`
environment. The deployment replaces the project Pages site. Only the contents
of `dist/pages/` are served. A successful tagged GitHub release triggers
deployment in the same workflow. Branch builds do not deploy. Publish tags in
ascending order because FHEM compares timestamps and sizes, not version numbers.

Reusable FHEM engineering instructions are maintained in [AGENTS.md](AGENTS.md);
project-specific invariants are in [AGENTS-PresenceSimulation.md](AGENTS-PresenceSimulation.md).
Read and apply both files. Changes should be made on focused `codex/<description>`
branches and submitted as draft pull requests. Real FHEM, DbLog, device, playback,
shutdown, and restart tests remain a
separate manual release requirement and must be reported honestly.

The generic [AGENTS.md](AGENTS.md) is a synchronized copy from
[Flachzange/FHEM_Agent_Rules](https://github.com/Flachzange/FHEM_Agent_Rules).
The adopted commit is recorded in [.github/agent-rules.json](.github/agent-rules.json).
Propose generic discoveries centrally; keep project-only rules in the supplement.
CI verifies the accepted revision and exact copy. Configure its status check as
required in repository settings to enforce it before merging.
