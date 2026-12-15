# Testing PresenceSimulation 1.1.13

Expected self-test result for this release: **529/529 PASS**.

## Persistence checks for 1.1.13

From the repository root, run each backend explicitly. The second command
requires Cpanel::JSON::XS. The PP test simulates an unavailable XS module.

```bash
PS_TEST_ENCODER=JSON::PP PERL5LIB=t/lib prove -v t/98_PresenceSimulation.t
PS_TEST_ENCODER=Cpanel::JSON::XS PERL5LIB=t/lib prove -v t/98_PresenceSimulation.t
```

The tests check canonical bytes for two representative schema-3 files, numeric
duration after string use, a second change during the save delay, invalid
weekdays, failed writes, backup contents and reload into fresh instance data.
For latency comparisons, warm up once and measure 30 SaveDirty callbacks with
existing files. Separate state alone from raw plus state. Include validation,
encoding and atomic writes with backup. Report mean and peak on the same host.
Check apptime separately on a running FHEM instance.

## FHEM update distribution

CI builds a release at a fixed UTC time and compares the complete UPD record
against the source byte count and target path. It checks the module byte for
byte and verifies the generated CHANGED header, bullet lines and release link.
Run `bash t/fhem-changed.sh` from the repository root to check version selection,
formatting, section boundaries and invalid inputs. No Pages deployment runs on a PR.

After deployment use an isolated FHEM installation and the README commands.
Confirm that the first check offers only the module, the downloaded file matches
the release asset and the second check offers no change. Restart and verify an
existing definition. Repeat with the next release and verify source removal.

## Automated checks

Run from the package directory:

```bash
perl -I t/lib -c 98_PresenceSimulation.pm
PERL5LIB=t/lib prove -v t/98_PresenceSimulation.t
```

The 529 self-tests use small FHEM stubs and cover parsing, exact day-based model
probabilities, historical start positions, one-time block decisions, persisted
pending plans, factor-adjusted diagnostics, mixed event/DbLog history, manual
imports, event handlers, persistence, backups, permissions, lifecycle cleanup,
managed playback recovery, disabled-state handling, commandref content, and META
data. They additionally verify separate command and observation devices, bounded
OFF retries, automatic release after exhausted confirmation, retained diagnostics,
saved pending stops with preserved confirmation deadlines, strict
`binMinutes`/`maxDuration` validation, secure DbLog parameter files, cancellation
of queued `WAITING:` workers, malformed callback recovery, and orphan result-file
cleanup. They also cover canonical instance/config/raw-day constructors,
canonical import-device serialization, compact managed and dry-run state,
same-schema cleanup of unused 1.1.4 fields, and the absence of redundant model
and configuration copies. The module is compiled with `Time::HiRes::time`
imported into `package main` to verify integer state timestamps plus the internal
FHEMWEB icon default.

## Recommended FHEM integration test

1. Install and load the module:

   ```text
   reload 98_PresenceSimulation.pm
   defmod PresenceSimulation PresenceSimulation
   ```

2. Confirm the safe initial state:

   ```text
   list PresenceSimulation
   ```

   Expected: `mode off`, `state off`, and a configuration error until `device01` is set.

3. Configure one test device and start event training:

   ```text
   attr PresenceSimulation device01 device=<test-device>
   set PresenceSimulation mode training
   ```

4. Verify `on`/`off` events create completed raw sessions.

5. Test a separate observation device, for example:

   ```text
   attr PresenceSimulation device02 device=<command-device> onCommand=<on-command> offCommand=<off-command> reading=<reading> readingDevice=<observation-device> onRegex=<on-regex> offRegex=<off-regex>
   ```

   Confirm that live events and current-state checks come from the observation
   device while commands are sent only to the command device.

6. Test a manual DbLog import:

   ```text
   attr PresenceSimulation dbLogDevice <DbLog-device>
   set PresenceSimulation importDbLog 7
   get PresenceSimulation importInfo
   get PresenceSimulation modelInfo
   ```

7. Run dry-run mode and inspect `simulationEvent`:

   ```text
   set PresenceSimulation mode dryrun
   get PresenceSimulation probability <test-device> <HH:MM>
   ```

   Verify that one block decision creates at most one pending event, that the event
   occurs at a plausible historical minute within the block, and that the event text
   contains `pHistorical`, `pBlock`, `factor`, and `planned`. Reload FHEM while a plan
   is pending and confirm that the decision is not repeated.

8. Test a blocking condition. Verify that the first blocked check emits exactly one
   `action=blocked` event with `pending=1` and `retryUntil=HH:MM`, repeated checks emit
   no duplicate event, a release within the block produces `action=on` with `started`
   and `delayed`, with the waiting time removed from `duration` so the original end
   time remains unchanged. Verify that a plan with less than one minute remaining
   expires without an ON event, and that a continuously blocked plan expires at the
   block boundary without a second blocked event.

9. Test real playback only with a harmless test device. Set the module to `off`
   and verify the device is switched off and `stoppingPlayback` returns to `0`.
   Also suppress the OFF feedback on a test device and confirm that exactly three
   attempts occur, no further commands are sent, `lastErrorSource=playback`, and the
   device is automatically removed from `activePlayback` and `stoppingPlayback`.
   Keep the device reporting `on` or an unknown state and confirm that no later ON
   command is sent. After it reports `off`, confirm that future playback can resume.

10. Test `disable` and `disabledForIntervals` while playback owns a test device.

11. Confirm persistence files below `FHEM/FhemUtils` are mode `0600` and that restart/reload restores current schema-3 state.

A real FHEM/DbLog integration test is still required before changing the release status from `testing`/`experimental`.

## 1.1.12 focused checks

- Save pending OFF state after the third attempt, restart, and keep the observation
  at ON or unknown. Check both an expired and a still-running final grace period.
  The saved deadline must not be reset, and no fourth OFF command may be sent.
- Confirm that an observed OFF after restart releases management and clears the
  expected-feedback entry immediately, even before the final deadline.
- After an exhausted stop is released, confirm that the playback error remains
  visible and both `activePlayback` and `stoppingPlayback` are zero.
- The automated cases write/read real temporary JSON files and use FHEM stubs for
  commands, readings and timers; they do not replace an actual FHEM restart test.

## 1.1.11 focused checks

- Configure a command device with a separate, slow-starting observation device. Start
  playback while the observation reading still matches `offRegex`. Verify that the
  session remains managed and that no manual lock is created.
- Let the observation reading match `onRegex` later. Verify that the existing session
  is confirmed and retains its original planned end time.
- Switch the confirmed observation back to `offRegex` before the planned end. Verify
  that the existing manual-intervention behavior still releases ownership and applies
  `manualLockMinutes`.
- Keep the observation source at `offRegex` for the complete session. Verify that the
  configured OFF command is nevertheless sent at the planned end and that subsequent
  OFF confirmation releases ownership.
- Save and reload while the managed start is still unconfirmed. Verify that the state
  remains managed while OFF is observed, becomes confirmed when ON appears, and is not
  redrawn or duplicated.
- Load an otherwise valid schema-3 state entry without `startConfirmed`. Verify that it
  remains valid and keeps the previous already-confirmed behavior.
- Never confirm ON, then suppress OFF feedback or reject each OFF command. Verify
  that exactly three attempts occur, ownership remains until the final grace period
  ends, and automatic release removes the session from both management readings.
  The final error must survive a later confirmed OFF from another device.

## 1.1.10 automatic failed-OFF release

- Suppress OFF feedback and verify the unchanged timing: immediate attempt, retry
  after one minute, retry after another five minutes, and final failure after the
  last confirmation grace period.
- Confirm that the failed device is then removed from managed state and both
  `activePlayback` and `stoppingPlayback`, while `lastErrorSource=playback` and the
  device-specific error remain visible.
- Confirm that neither `retryOff` nor `forceReleaseManaged` appears in the set list
  or is accepted as a command.
- After automatic release, keep the device reading at `on` and then unknown; no ON
  command may be sent. Change it to a recognized `off` state and verify that future
  playback can start and clears the retained playback error after successful ON.

## 1.1.9 focused checks

- Configure an `eventFn`, set `eventFnEnabled 0`, and trigger dry-run and playback
  events. Verify that `simulationEvent` continues to update while the handler command
  is not executed.
- Set `eventFnEnabled 1` and verify that the unchanged stored handler runs again.
  Delete `eventFnEnabled` and confirm that the effective default is also enabled.
- Toggle the attribute while a real or dry-run plan is pending. Verify that no module
  reinitialization occurs and that the pending plan remains intact.
- Produce an error with `lastErrorSource=eventFn`, disable the handler, and verify that
  the error is cleared. Repeat with a different error source and verify that it is
  preserved.
- Attempt to configure an empty `eventFn` while `eventFnEnabled=0`; validation must
  still reject the empty handler.

## 1.1.8 focused checks

- Complete one session below `minDuration` and verify that
  `rawSessionsTodayDiscarded` increases while `rawSessionsToday` does not.
- Run `get <name> fileInfo` with files above 1000 bytes and verify decimal `kB`/`MB`
  formatting.
- Trigger a normal and an evaluation-error blocking condition with
  `eventFn ... msgText="$EVENT"`; verify that the event contains no configured
  expression or observed value and that only the error case adds
  `reason=evaluationError`.

- Confirm that a delayed start reports the reduced duration and retains the original
  planned end time in both dry-run and playback.
- Confirm that a released plan with less than one minute remaining does not switch and
  emits no event after the initial pending blocked event.
- Reload FHEM while a blocked plan is pending and confirm that the initial blocked
  notification is not repeated.
- Verify the same pending-block behavior in both dry-run and real playback with a
  harmless command device.
