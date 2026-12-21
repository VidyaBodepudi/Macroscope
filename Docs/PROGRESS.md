# Progress log

This log replaces version-control history (DESIGN.md §0 item 2). Add one entry per finished (or parked, or **BLOCKED**) task, newest first, with: task ID and title, date, summary, files created or changed, acceptance evidence (commands and results), and findings or follow-ups. Snapshots live in `../Macroscope-snapshots/` (`scripts/snapshot.sh --list`).

---

## T1.7 · nettop reader · 2026-12-21 · done
**Summary.** Added `NettopReader` and `NettopParser`.
- **Running:** `request()` starts a `nettop` run on a private utility queue and never blocks the tick. A run is killed after 5 s (`timeout`). A non-zero exit is `callFailed`.
- **Delivering:** `deliver(processes:)` takes the mailbox, resolving pids to `ProcessKey`s, and returns `.notDue` until the next run finishes. It also reports when the run finished, for `net_window_ms`.
- **Parsing:** the parser reads lines from the right, so names with dots or commas work.
- **Other changes:** `ShellCommand` accepts `/bin/` tools (needed for the `/bin/sleep` seam) and returns the child pid. `CapabilityMatrix` now uses the new parser.
**Files.**
- New: `Sources/MacroscopeSources/Readers/{NettopReader,NettopParser}.swift`, `Tests/MacroscopeSourcesTests/NettopReaderTests.swift`.
- Changed: `Sources/MacroscopeSources/Shell/ShellCommand.swift`, `Sources/MacroscopeSources/Probe/CapabilityMatrix.swift`, `Sources/MacroscopeSources/Readers/ReaderDefaults.swift` (`nettopTimeout`), `Docs/DESIGN.md` (§4.1 tree, §7.6 as built, T1.7), `Docs/spikes/FINDINGS.md`, `README.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T233208Z-T1.7.tar.gz`.
- **Parser tests:**
  - names with dots; names with commas; a line with no trailing comma;
  - empty output in 3 forms;
  - 10 malformed lines skipped while the good lines around them parse.
- **Reader tests:**
  - **acceptance:** the timeout kills a hung child. `/bin/sleep 30` with a 300 ms timeout is delivered as `.timeout` in well under 2.5 s, a second request while it runs is ignored, and a direct `ShellCommand` run confirms the killed pid no longer exists (`ESRCH`);
  - a non-zero exit → `callFailed`;
  - the mailbox delivers once, then `.notDue`.
- **Hardware (`MACROSCOPE_HW=1`):** some process shows bytes > 0, with more than 5 processes resolved. One run takes 14 ms and lists 36 processes.
- `scripts/ci.sh --no-xcode` and `scripts/hw.sh`: see below.

## T1.6 · ANE client reader · 2026-12-21 · done
**Summary.** Added `ANEClientReader`, which reports the set of processes holding an ANE client, keyed by `ProcessKey`.
- **Cached providers:** the first read walks the IOService plane and caches the ANE providers by registry ID. Later reads list only the providers' children.
- **Lost providers:** a provider that no longer resolves is dropped. When none are left, the same read walks again.
- **No provider:** if a walk finds none, the reader fails closed and retries at most every 60 s.
- **Test seam:** `ANEClientCalls`.
- **`scripts/hw.sh`:** it now builds the probe and exports `MACROSCOPE_PROBE`, so the test can run `ane-burn` in its own process.
**Files.**
- New: `Sources/MacroscopeSources/Readers/{ANEClientReader,ANEClientCalls}.swift`, `Tests/MacroscopeSourcesTests/ANEClientReaderTests.swift`.
- Changed: `Sources/MacroscopeSources/Readers/ReaderDefaults.swift` (`aneRewalkNs`), `scripts/hw.sh`, `Docs/DESIGN.md` (§7.5 as built, §25.8, T1.6), `Docs/spikes/FINDINGS.md`, `README.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T230857Z-T1.6.tar.gz`.
- Unit tests (fake registry), 5:
  - the first read walks and the second uses the cached provider;
  - a provider without clients is cached too;
  - a lost provider triggers a walk in the same read, and the new provider is cached;
  - no provider fails closed with no re-walk within 60 s;
  - unknown pids and missing creators are dropped.
- Hardware tests (`MACROSCOPE_HW=1`), 2:
  - the provider is found by one walk and then read cached;
  - **acceptance:** an `ane-burn` child process is in the set while it runs. After it exits, it is gone within 2 reads, checked against the stale table that still lists it. Every read after the first used the cached provider.
- Timing (release): walk 10.5 ms, cached read 0.10 ms.
- `scripts/ci.sh --no-xcode`: OK. `scripts/hw.sh`: OK in 2 runs out of 2, with the `ane-burn` test running in both.
**Not checked.** The M1 class names (no such Mac here).

## T1.5 · GPU client reader · 2026-12-21 · done
**Summary.** Added `GPUClientReader`. It walks the AGX user clients under every `IOAccelerator` and matches them by class prefix or by conformance. It sums `accumulatedGPUTime` per creator pid and resolves the pids to `ProcessKey`s against the same tick's process table.
- Each client's class and creator are cached by registry ID, so a known client costs one property read.
- It fails closed when there is no accelerator or no matching client.
- `GPUClientCalls` is the test seam.
**Files.**
- New: `Sources/MacroscopeSources/Readers/{GPUClientReader,GPUClientCalls}.swift`, `Tests/MacroscopeSourcesTests/GPUClientReaderTests.swift`.
- Changed: `Docs/DESIGN.md` (§7.4 as built, T1.5), `Docs/spikes/FINDINGS.md`, `README.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T224222Z-T1.5.tar.gz`.
- Unit tests (fake registry), 6 tests with 12 cases:
  - per-process sums, with a non-GPU client ignored;
  - the conformance match;
  - the cache (50 clients: 100 metadata reads on the first read, 0 on the second, 2 for one new client);
  - a pid missing from the table is dropped and counted;
  - fail-closed for no accelerator and for no matching client;
  - creator parsing (7 cases).
- Hardware tests (`MACROSCOPE_HW=1`), 2 cases:
  - WindowServer has GPU time > 0, with more than 10 clients, all `AGX…` classes;
  - our own GPU time grows during an in-process Metal burn, by 0.45–0.79 of Metal's GPU span (asserted between 0.25 and 1.05).
- Timing (release): cached read 0.53 ms, uncached reference walk 1.04 ms, first read 1.6 ms.
- `scripts/ci.sh --no-xcode`: OK. `scripts/hw.sh`: OK in 2 runs out of 2, and the GPU hardware suite alone passed 3 out of 3.
**Deviations.** The burn runs in the test process, not as the probe's `gpu-burn`. It is the same kernel, so no prebuilt probe binary is needed. The M1 conformance check cannot be done here.
**Findings.** FINDINGS T1.5: client classes; AGX time is 0.45–0.79 of Metal's GPU span (VERIFY, may make absolute GPU ms/s read low).
**Follow-ups.** The §25.4 accuracy suite should settle whether AGX time or Metal's span is the GPU's real busy time before A-6 shows absolute GPU ms/s.

## T1.4 · Coalition reader plus lifecycle · 2026-12-21 · done
**Summary.** Added `CoalitionReader`. It reads every live coalition, from the process table's IDs, every tick.
- **Lingering:** a coalition whose last member left keeps being read for 60 s, so its final delta is captured. It is finalized at 60 s, on its first failed read, or (for a live ID) when the read returns `ESRCH`.
- **Errors:** any other failure on a live coalition is reported as `error`, and the rest are still returned.
- **Normalization:** `CoalitionUsage(raw:timebase:)` through the new `TimebaseConverter` (128-bit, saturating).
- **Test seam:** `CoalitionCalls`.
**Files.**
- New: `Sources/MacroscopeSources/Readers/{CoalitionReader,CoalitionCalls,CoalitionUsage+Raw}.swift`, `Sources/MacroscopeSources/Sys/TimebaseConverter.swift`, `Tests/MacroscopeSourcesTests/CoalitionReaderTests.swift`.
- Changed: `Sources/MacroscopeSources/Readers/ReaderDefaults.swift` (`coalitionLingerNs`), `scripts/hw.sh` (isolated step), `Docs/DESIGN.md` (§7.2 as built, §25.8 `hw.sh`, T1.4), `Docs/spikes/FINDINGS.md`, `README.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T223120Z-T1.4.tar.gz`.
- Unit tests (fake kernel), 10 cases:
  - all live coalitions read;
  - lingering through 59 s with the final delta captured, finalized at 60 s, and not read again;
  - finalized on a failed lingering read;
  - a lingering coalition that gets members again becomes live, and its 60 s restart;
  - `ESRCH` on a live ID is finalized, not an error;
  - `EINVAL`, `ENOMEM` and `EPERM` on a live ID are errors, with the other coalitions still read and the failing one kept;
  - live IDs come from the process table;
  - `TimebaseConverter` (125/3, 1/1, saturation).
- Hardware tests (`MACROSCOPE_HW=1`), 3 cases:
  - every one of the 634 live coalitions is read, with no error;
  - a missing coalition is `ESRCH`;
  - over a 4-thread, 1.5 s burn, our coalition's `cpuTimeNs` grew 6.028 s against 6.026 s of member rusage (ours 6.011 s). Three runs agreed within 0.05%; the test asserts ±10%.
- Timing (release): a full read of 634 coalitions takes 0.57 ms median.
- `scripts/ci.sh --no-xcode`: OK.
- **The first `scripts/hw.sh` run failed the own-coalition check:** the coalition grew 7.63 s against 6.71 s of member rusage. The extra 0.9 s came from processes that parallel tests spawned into our coalition during the window (`ps`, `nettop`, `/bin/sleep` children); they were not in the member list taken before it. The check now lives in `CoalitionIsolatedTests`, gated on `MACROSCOPE_ISOLATED=1`. `hw.sh` runs it alone in a third step (§25.8). After that, `hw.sh` passed 3 runs out of 3, with the isolated test running and passing in its own step.
**Deviation.** The acceptance item "grows by approximately the test's CPU time" is checked against the test's CPU time **plus** the other members' measured CPU time. The test shares the launching app's coalition (24 members), so the coalition can legitimately grow by more than the test's own CPU time.
**Findings.** FINDINGS T1.4: missing coalition → `ESRCH`; the real core read is under 1 ms, so the S9 process-scan split may be unnecessary (T1.13 decides).
**Follow-ups.** T1.13: re-measure the core read under launchd Adaptive and decide whether to keep the §9.2 process-scan row. The leader start time for the new-coalition rule (§9.4) comes from the app identity resolver (T1.14).

## T1.3 · Process table reader · 2026-12-21 · done
**Summary.** Added `ProcessTableReader`, the first §7 reader.
- Each process is read once, when its pid first appears: `kinfo_proc`, path, coalition and (same uid only) responsible pid. After that a read costs one `proc_listallpids`.
- Entries are keyed by `ProcessKey` and evicted when their pid leaves the list.
- A refresh every 10 s re-reads `kinfo_proc` for every cached pid. It updates `ppid` and catches a pid reused within one interval.
- `invalidate(_:)` lets other readers force a re-read.
- A failed list read returns `.failed(.callFailed)`.
- `ProcessTableCalls` is the test seam, and `ProcessTableStats` counts every call (including `vanished` pids).
**Files.**
- New: `Sources/MacroscopeSources/Readers/{ProcessTableReader,ProcessTableCalls,ReaderDefaults}.swift`, `Tests/MacroscopeSourcesTests/ProcessTableReaderTests.swift`.
- Changed: `Sources/MacroscopeSources/Sys/ProcessCalls.swift` (`listAllPIDs()`, which throws and includes pid 0), `Docs/DESIGN.md` (§7.1 as-built, T1.3), `Docs/spikes/FINDINGS.md`, `README.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T221844Z-T1.3.tar.gz`.
- Unit tests (fake calls), 10 cases:
  - a new process is read fully (name from path, else `p_comm`; Rosetta flag; responsibility for our uid only);
  - a cached tick with 300 processes makes 0 per-process calls, and one new process makes exactly its own;
  - eviction on exit;
  - reuse after a gap, reuse within an interval caught at the refresh, and `invalidate`;
  - `ppid` refreshed at 10 s and not before;
  - a list failure, and a process exiting before its first read (counted as `vanished`).
- Hardware tests (`MACROSCOPE_HW=1`), 6 cases:
  - ≥ 95% of `ps -A` (a timing run saw 959 of 960; the missing pid was `ps` itself), and `kernel_task` is present;
  - start times equal across two independent readers for more than 100 shared pids, with no false reuse on a refresh;
  - on a cached tick, kinfo calls = new + vanished pids, and path and coalition calls = new pids;
  - our own process has the right uid, ppid, coalition and path;
  - a `/bin/sleep` child appears with `ppid` = us, and is evicted after it exits;
  - a reused pid is detected against the kernel's real start time.
- Timing (release, 960 processes): first read 14.6 ms, cached read 0.12 ms median, refresh 8.2 ms.
- **The first `hw.sh` run failed once in `MacroscopeSourcesTests`.** The likely cause was the call-count test: a pid listed and gone before `kinfo` was counted as a kinfo call without an added process. The `vanished` counter now covers this. After the fix, `MACROSCOPE_HW=1 scripts/test.sh` passed 3 runs out of 3 (5 out of 5 before the fix as well, so the failure is rare), and `scripts/hw.sh` passed twice before the fix and once after. That run's log was not kept, so the cause is inferred, not confirmed.
- `scripts/ci.sh --no-xcode`: OK.
**Deviation.** The "fork/exit loop" reuse test is replaced by the wrapper test, because macOS pids are sequential up to 99,999 (FINDINGS T1.3).
**Follow-ups.**
- T1.4 builds the coalition reader on the table's coalition IDs.
- The rusage reader should call `invalidate(_:)` when `ri_proc_start_abstime` disagrees.
- The 10 s refresh can be slowed if the battery budget needs it.

## T1.2 · Raw readings, identities, `DeltaMath`, rates · 2026-12-21 · done
**Summary.** Added the §6.3–§6.5 types to `MacroscopeCore`:
- identities (`ProcessKey`, `CoalitionID`, `AppKey`, `AppCategory`, `ProcessIdentity`, `AppIdentity`);
- raw readings (`CoalitionUsage`, `RusageReading`, `NetCounters`, `RailReading`, `SensorsReading`, `GPUPerfReading`, `MemoryReading`, `BatteryReading`, the level and mode enums, `SourceReading`, `SourceReadError`, `RawSnapshot`);
- attributed output (`AttributedTick`, `AppTick`, `ProcessTick`, `SoCTick`, `ClusterTick`) and the health value types (`SourceState`, `SourceHealth`);
- `DeltaMath` (deltas, reset → nil, the new-process and new-coalition baselines, `Outcome` → `Labeled`) and `Rate` (W = nJ/ns, ms/s, CPU %, B/s, plain and labeled).

Three design changes, all in DESIGN.md:
1. `RawSnapshot`'s GPU, ANE and network readings are keyed by `ProcessKey`, not pid (invariant 7). The readers resolve pids against the same tick's process table. The helper's `rusage` response is keyed the same way (§21).
2. The coalition rule drops "`tasks_started` is small": it had no threshold, and a coalition cannot predate its leader, so the leader-start test is enough. "Started after the previous tick" compares wall-clock start time with the previous snapshot's `wallMs`, since `p_starttime` is not monotonic.
3. `check-invariants.sh` now enforces item 7 by grep: no `[Int32: …]`, `[pid_t: …]`, `Set<Int32>` or `Dictionary<Int32, …>` outside `MacroscopeSources` and the probe. It may flag a non-pid `Int32` key; use a named type there.
**Files.**
- New: `Sources/MacroscopeCore/Model/{ProcessKey,CoalitionID,AppKey,AppCategory,ProcessIdentity,AppIdentity}.swift`, `Sources/MacroscopeCore/Readings/*.swift` (14 files), `Sources/MacroscopeCore/Attributed/*.swift` (5), `Sources/MacroscopeCore/Health/{SourceState,SourceHealth}.swift`, `Sources/MacroscopeCore/Math/{DeltaMath,Rate}.swift`, `Tests/MacroscopeCoreTests/DeltaMathTests.swift`.
- Changed: `scripts/check-invariants.sh` (item 7), `Docs/DESIGN.md` (§5.6 enforcement line, §6.4 keys and note, §6.5 `ClusterTick` and rates, §9.4 rules and API, §21 helper response, T1.2), `README.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T215836Z-T1.2.tar.gz`.
- `scripts/test.sh --filter MacroscopeCoreTests`: 39 tests in 8 suites pass (17 new). They cover deltas and resets (5 cases), a reset affecting only its field and interval, the new-process rule (after, at, before the previous tick; first tick; negative wall time), a short-lived process counted in full, the coalition rule (known, new leader, old leader, no leader), `Outcome` → `Labeled`, snapshot intervals, W = nJ/ns, CPU % = ms/s ÷ 10 (including 200% for two busy CPUs), labeled rates keeping the label, a zero interval → `insufficient_data`, a reused pid being a different `ProcessKey`, level ordering, and a full `RawSnapshot` JSON round-trip.
- The item-7 grep was checked with a temporary file holding all three forms (all flagged), then removed.
- `scripts/ci.sh --no-xcode`: OK.
**Follow-ups.** T1.3 (process table reader) produces `ProcessIdentity`, and T1.4 produces `CoalitionUsage`. The AGX, ANE and nettop readers (T1.5–T1.7) need the pid → `ProcessKey` resolution step described in §6.4.

## T1.1 · Core enums and `Labeled<T>` · 2026-12-21 · done
**Summary.** Added the honesty types to `MacroscopeCore/Model/`: `Confidence` (ordered weakest-first for propagation), `UnavailableReason` (the 17 PRD §7.2 codes), `Scope`, `SourceID`, `MetricUnit`, `MethodID` with its 45-entry catalog, and `Labeled<Value>` with the five factories, `map`, `capped(at:method:basis:)` and the contract Codable. The decoder rejects any object that breaks the §6.6 rule. The unit enum is `MetricUnit`, because `Unit` collides with Foundation's `Unit`. The compile-fail check is enforced rather than a disabled file: `scripts/check-compile-fail.sh` is a new `ci.sh` step, and `check-invariants.sh` now greps `Labeled.swift` for extra initializers (item 3).
**Files.**
- New: `Sources/MacroscopeCore/Model/{Confidence,UnavailableReason,Scope,SourceID,MetricUnit,MethodID,MethodID+Catalog,Labeled}.swift`, `Tests/MacroscopeCoreTests/{LabeledTests,CoreEnumTests}.swift`, `Tests/CompileFail/{LabeledMemberwiseInit,LabeledUnavailableNeedsReason}.swift`, `scripts/check-compile-fail.sh`.
- Changed: `scripts/ci.sh` (compile-fail step), `scripts/check-invariants.sh` (item 3), `Docs/DESIGN.md` (§6.1 `MetricUnit` note, §6.2 `capped` signature, Codable and enforcement paragraphs, §25.8 step 1b, T1.1), `Docs/spikes/FINDINGS.md`, `README.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T201644Z-T1.1.tar.gz`.
- `scripts/test.sh --filter MacroscopeCoreTests`: 22 tests in 5 suites pass. They cover the label relations for every factory, JSON round-trips (`Double`, `Bool`, `UInt64`), `"value": null` plus `reason` for unavailable, the optional keys, the two §6.6 examples verbatim, 10 contract-breaking objects rejected, `map`, `capped` never raising confidence (24 cases), and an exit test for `capped(at: .unavailable)`. `UnavailableReason` equals a hard-coded copy of PRD §7.2, and the `MethodID` catalog equals the §6.2 list.
- `scripts/check-compile-fail.sh`: both files are rejected with the expected errors. The item-3 grep was checked by adding a public initializer, which it flagged, then removing it.
- `scripts/ci.sh --no-xcode`: OK (build, compile-fail, test, invariants, identity, format-lint, kb-schema).
**Findings.** FINDINGS T1.1: the `Unit` ambiguity, and the cross-module error text for a private initializer.
**Follow-ups.** T1.2 builds the identities and raw readings on these types. Formatting (`LabeledFormatter`, PRD §7.2 user text) is T1.15.

## T0.11 · Spike S9: agent cost baseline · 2026-12-21 · done (budget not met by stand-in readers; reachable)
**Summary.** Added `macroscope-probe spike s9`, which runs the §9.2 cadence for one mode over a window and reports the agent's coalition energy plus per-source wall time and thread CPU. Added `TickBench` (the stand-in readers, in naive and lean forms), a kept-open HID temperature client, and a registry-ID path for the ANE provider. `Tools/spikes/run-s9.sh` runs 20 scenarios as transient launchd jobs (`ProcessType Adaptive`).
**Files.**
- New: `Sources/MacroscopeSources/Probe/TickBench.swift`, `Sources/macroscope-probe/Spikes/S9Command.swift`, `Tools/spikes/run-s9.sh`, `Tools/spikes/s9-table.py`, `Docs/spikes/S9.md`, `Docs/spikes/s9/*.json`.
- Changed: `Sources/MacroscopeSources/Sys/IORegistry.swift` (registry IDs, `withService`), `Sources/MacroscopeSources/Sys/HIDSensors.swift` (`HIDTemperatureClient`), `Sources/macroscope-probe/Spikes/SpikeCommand.swift`, `Tests/MacroscopeSourcesTests/CapabilityMatrixTests.swift`, `Docs/DESIGN.md` (V25, §7.2, §7.5, §7.6, §7.8, §7.9, §9.2, §9.3, T1.13, §25.6, §29, T0.11, §C), `Docs/METRICS_MODEL.md`, `README.md`, `Docs/spikes/FINDINGS.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T095049Z-T0.11.tar.gz`.
- `scripts/ci.sh` and `scripts/hw.sh` results are in the closing entry of this task's final message.
- Hardware tests `tickBenchReadsEverySource(lean:)` (both forms) and `tickBenchCoreVariantsStayConsistent` pass.
**Findings.** See `Docs/spikes/FINDINGS.md` (T0.11, 9 entries). Coalition mW against budget: AC 7.4 naive, 4.2–4.6 lean, 3.19 with the discovery split (budget 3.0); battery-active 3.3, 1.8–2.0, 1.50 (budget 1.0); battery-idle 0.40 and Low Power 0.32 pass.
**Decisions.** Lean readers are mandatory. Process discovery runs every 5th core tick on AC and every 3rd on battery-active. `nettop` is 30 s on AC. Slow sources run off-tick. A core read p95 above 50 ms raises the alarm. D-21 (Adaptive) is confirmed.
**Follow-ups.** T1.13 must re-measure with the real readers and apply the levers held in reserve (§29). S5 (NetworkStatistics in place of `nettop`) can remove the remaining `nettop` cost.

## T0.13 · Threat model draft · 2026-12-21 · done
**Summary.** Wrote `Docs/THREAT_MODEL.md` from DESIGN.md §5.6, §16, §18–§21, §24 and §26 and the M0 results. It has:
- 12 assets, 9 trust boundaries and 9 attackers;
- 54 threats, each with a control, a status (Designed, Add, TBD-T5.1 or Accepted), and the task that builds it;
- a data-sensitivity table, a mitigation-to-test map and 9 residual risks;
- 3 open questions for the owner.

The helper section lists its threats and candidate controls; the controls marked TBD-T5.1 are decided in T5.1 after S4.
**Files.** New: `Docs/THREAT_MODEL.md`. Changed: `Docs/DESIGN.md` (§14.4, §15.4, §16.4, §18.2, §19.2, §20.1–§20.2, §21.2, §26, T0.13), `Docs/spikes/FINDINGS.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T095049Z-T0.11.tar.gz` was taken before T0.11 (T0.13 changes only documents).
- Required sections per §21.3 are all present: assets, trust boundaries, attacker models, data sensitivity, mitigations, residual risks.
- Every control that this model adds is named in DESIGN.md at the task that builds it.
**Findings.** The threats that change the design, in order of severity:
1. **Helper install location (T-HLP-2).** If the app sits in a user-writable folder, a same-user attacker could swap the helper binary that runs as root. The app must register the helper only from a non-user-writable location. TBD-T5.1, VERIFY what `SMAppService` already enforces.
2. **Cross-user leak through the helper (T-HLP-4).** `rusage(pids:)` returns counters for any user's process. The helper should answer only for system accounts and the connecting user. TBD-T5.1.
3. **The `hello.client` field is self-declared (T-IPC-3).** The agent must enforce read-only for the MCP and widget clients by the peer's signing identifier, so a compromised MCP server cannot purge or reconfigure. Applied to §16.4.
4. **Hostile strings (T-MCP-2, T-STR-1…4).** Process and model names are attacker-controlled. They reach terminals (escape sequences), MCP clients (prompt injection) and the on-device model. A sanitizer at every boundary, plus validator rules against URLs and imperative words. Applied to §15.4 and §18.2.
5. **Knowledge-base spoofing (T-STR-3).** A rogue binary named `syspolicyd` must not get the "normal macOS process" card; cards require a system path and an Apple signature. Applied to §14.4.
6. **Receipt argv holds secrets (T-DATA-4).** Stored redacted by default. Applied to §20.2; owner decision 1.
7. `dataExport(path)` is a confused deputy; it is App-only with path rules (T-IPC-5).
**Follow-ups.** T2.1 (capability table), T1.15 (sanitizer), T4.2 and T4.5, T5.1 (helper sections final), T6.3 and T6.6 (key hygiene and secret greps). Owner questions: receipt argv, helper on multi-user Macs, backup exclusion (`THREAT_MODEL.md` §11).

## T0.9 · Spike S7: GPU split · 2026-12-21 · done (passed)
**Summary.** Added `macroscope-probe spike s7`. Over a window it records:
- each coalition's GPU energy and `gpu_time`;
- every process's AGX GPU time, keyed by (pid, start time) and mapped to its coalition;
- the GPU rail.

Moved the AGX walk into `CapabilityMatrix.gpuClientTimes()`, which `matrix` now shares. `gpu-burn` now also reports Metal GPU execution time and the median dispatch time. Wrote `Tools/spikes/run-s7.sh`, which runs 9 scenarios. Its workloads run as launchd jobs with `ProcessType Interactive`, in separate coalitions, in one coalition, or from the terminal. Wrote `Tools/spikes/s7-table.py` to build the tables.
**Files.**
- New: `Sources/macroscope-probe/Spikes/S7Command.swift`, `Tools/spikes/run-s7.sh`, `Tools/spikes/s7-table.py`, `Docs/spikes/S7.md`, `Docs/spikes/s7/*/{s7,A,B}.json`.
- Changed: `Sources/MacroscopeSources/Probe/CapabilityMatrix.swift`, `Sources/macroscope-probe/Workloads/GPUBurn.swift`, `Sources/macroscope-probe/Spikes/SpikeCommand.swift`, `Tests/MacroscopeSourcesTests/CapabilityMatrixTests.swift` (`gpuClientWalkWorks`), `Docs/DESIGN.md`, `Docs/METRICS_MODEL.md`, `Docs/spikes/S2.md` (correction), `Docs/spikes/FINDINGS.md`, `README.md`.
- DESIGN.md sections: V11, V24, §6.2 methods, §7.4, §10.1, §10.3, §25.4, §29, T0.9, T1.10.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T080531Z-T0.9.tar.gz`.
- 9 windows of 60 s on the M5, on battery (tables in `S7.md`). Inside one coalition, AGX time share matched the dispatch share within 0.4–3.2 points in 4 cases; the bar is ±15%. Σ coalition GPU ÷ rail was 0.98–1.00.
- No launchd job was left behind (`launchctl list | grep spike.s7` is empty).
- `scripts/ci.sh --no-xcode`: OK. `scripts/hw.sh`: exit 0 (18 tests in 4 suites, then the 2 leak tests alone). `macroscope-probe matrix`: `gpu_clients` is live, with 86 clients in 1.3 ms.
**Decision.**
- S7 passes. §10.3 is unchanged: AGX time share, Estimated; a single client stays Modeled.
- A-6 app GPU time comes from Σ member AGX. When AGX was not read, it falls back to coalition `gpu_time` with the note `includes_queue_wait`.
- A-2 stays Modeled, with a `gpu_saturated` note when Σ AGX ≥ 0.9 × wall time.
- The §25.4 GPU share check runs at `--intensity 0.5`.
**Findings.** See `Docs/spikes/FINDINGS.md` (T0.9 entries 1–6):
- coalition `gpu_time` counts queue wait;
- under saturation, the kernel's per-coalition GPU energy is biased (a light app was billed 7% for 15% of the work), and bystanders gain energy;
- S2's "MTLCompilerService" was WindowServer's coalition.
**Follow-ups.**
- T1.10: P-4 fixtures (85/15, 50/50, 77/23), the A-6 GPU time source, the `gpu_saturated` note.
- T35.3 (S10): re-check the "MTLCompilerService billed to others" figure by coalition leader.
- The cause of the saturation bias is unknown; this is recorded, not chased.

## T0.8 · Spike S3: ANE ground truth · 2026-12-20 · done (passed)
**Summary.** Added `macroscope-probe spike s3`, which records each coalition's ANE energy and time, every ANE client process (keyed by pid and start time) with its coalition, and the ANE rail. Added `--intensity` to `ane-burn`. Wrote `Tools/spikes/run-s3.sh`, which runs ane-burn instances as transient launchd jobs in the user's GUI domain (no sudo) so each gets its own coalition, and boots them out on exit. Ran 7 scenarios of 60 s. S3 passes. The per-process ANE split inside one coalition changes from equal split to CPU-time share.
**Files.** New: `Sources/macroscope-probe/Spikes/S3Command.swift`, `Tools/spikes/run-s3.sh`, `Docs/spikes/S3.md`, `Docs/spikes/s3/*/{s3,A,B}.json`. Changed: `Sources/macroscope-probe/Workloads/ANEBurn.swift` (`--intensity`, `busy_s`), `Sources/macroscope-probe/Spikes/{SpikeCommand,S2Command}.swift` (subcommand; tracker records ANE time), `Sources/MacroscopeSources/Probe/CapabilityMatrix.swift` (`aneClientPIDs`, shared by `matrix` and `spike s3`), `Tests/MacroscopeSourcesTests/CapabilityMatrixTests.swift` (`aneClientWalkWorks`), DESIGN.md (V23, §7.5, §10.4, §20.1, §25.3, §25.4, §29, T0.8), METRICS_MODEL.md (§4.2, §4.5, §8 S3), `Docs/spikes/FINDINGS.md`, `README.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261221T060611Z-T0.8.tar.gz`.
- 7 scenarios on the M5, on battery (table in `S3.md`). Each workload's ANE energy was in its own coalition; separate coalitions were additive; a symmetric pair split 49.9/50.1; source D saw both clients in 100% of scans with the right coalitions.
- Inside one coalition: truth about 93/7, CPU-time share 91.8/8.2, equal split 50/50.
- No launchd job left behind (`launchctl list | grep spike.s3` is empty).
- `scripts/ci.sh --no-xcode`: OK. `scripts/hw.sh`: exit 0 (17 tests in 4 suites, then the 2 leak tests alone).
**Decision.** S3 passes: app-level ANE stays Modeled, a single client stays Modeled. P-6 with ≥ 2 clients uses CPU-time share (Estimated); if a client's CPU time is unavailable, those values are `unavailable(needs_helper)`. Owner inference never treats client presence as proof of use.
**Findings.** See `Docs/spikes/FINDINGS.md` (T0.8 entries 1–8): launchd gives a fresh coalition without sudo (use `ProcessType Interactive`); ANE energy per request falls at low duty; presence is not activity; the shell's coalition can be deprioritized.
**Follow-ups.** T1.10: implement CPU-time share for P-6, with fixtures of the 92/8 and 79/21 cases. T5.6 (S6): the launchd path creates coalitions, but stdio, signals and exit status are still open. The CPU-time-share method is validated only on Vision workloads.

## T0.7 · Spike S2: coalition vs IOReport accuracy · 2026-12-18 · done
**Summary.** Added `macroscope-probe spike s2`, which sums every coalition's CPU, GPU and ANE energy over a window (rescanning each second, pid 0 included) and compares the sums with the IOReport Energy Model rails. Ran idle, cpu-burn ×4, cpu-burn ×10, gpu-burn and ane-burn for 60 s each, then a second round of idle, gpu-burn ×2 and ane-burn with GPU time per coalition. Wrote `Docs/spikes/S2.md` with the decision. Fixed a GPU double count in the T0.4 matrix rail mapping.
**Files.** New: `Sources/macroscope-probe/Spikes/{SpikeCommand,S2Command}.swift`, `Tools/spikes/run-s2.sh`, `Docs/spikes/S2.md`, `Docs/spikes/s2/run{1,2}/*.json`. Changed: `Sources/macroscope-probe/ProbeCommand.swift`, `Sources/MacroscopeSources/Probe/CapabilityMatrix.swift` (`railsNj` replaces `railKey`; `njPerUnit` is now `package`), `Tests/MacroscopeSourcesTests/CapabilityMatrixTests.swift` (`railNames` tests the M5 channel set and the GPU de-duplication), DESIGN.md (V20 correction, V22, §7.7, §10.1, §10.5, §10.7, §29, T0.7), METRICS_MODEL.md (§4.3, §4.4, §8 S2), PRD.md (coverage warning), `Docs/spikes/FINDINGS.md`, `README.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261218T092525Z-T0.7.tar.gz`.
- 9 windows of 60 s on the M5 on battery (table in `S2.md`): Σ coalition / rail = GPU 0.99–1.01, CPU 0.60–0.94, ANE 0.84 and 0.84.
- `scripts/ci.sh --no-xcode`: OK. `scripts/hw.sh`: exit 0 (16 tests in 4 suites, then the 2 leak tests alone).
- `macroscope-probe matrix` after the fix: the GPU rail is counted once (117 mW near idle).
**Decision** (recorded in `S2.md`, applied in DESIGN.md):
- Label: per-app A-1 to A-3 stay **Modeled**. The SoC `coalition_sum` for CPU and ANE becomes **Estimated** (`undercounts_rail`); GPU stays Modeled.
- A-4: unchanged (no double count).
- Plausibility bounds: unchanged. Coverage warning: only below 0.80 **and** ≥ 1 W unattributed.
- This departs from the old §29 fail branch (all of A-1 to A-4 Estimated). That branch assumed S2 measures per-app accuracy, while S2 measures the sum, and "Estimated" means Macroscope's own apportioning. §29 is rewritten. The owner can reverse this.
**Findings.** See `Docs/spikes/FINDINGS.md` (T0.7 entries 1–7). The most important for later work: GPU energy leaks to bystander GPU clients under a saturating load (52–79% to the load).
**Follow-ups.** T0.9 (S7): test the bystander GPU-time hypothesis. T0.8 (S3): confirm that ANE energy is outside `energy`. T1.8: the package total hierarchy (ECPM, PCPM, SRAM). §25.4: the gpu-burn share check is at risk under contention.

## T0.6 · Workload generators · 2026-12-17 · done
**Summary.** Added `macroscope-probe workload <kind>` with six generators (`cpu-burn`, `gpu-burn`, `ane-burn`, `disk-burn`, `net-burn`, `mem-grow`). Each one reads its own coalition and rusage before and after and reports the deltas (`--json` for machine output). `gpu-burn` has `--intensity` for the S7 split test; `net-burn` has `--close-first` to test nettop on closed sockets. All in safe Swift: the probe executable contains no unsafe code. Also isolated the CF leak suite in `scripts/hw.sh` (finding 6).
**Files.** New: `Sources/macroscope-probe/Workloads/{WorkloadCommand,CostMeter,CPUBurn,GPUBurn,ANEBurn,DiskBurn,NetBurn,MemGrow}.swift`. Changed: `Sources/macroscope-probe/ProbeCommand.swift` (subcommand), `Tests/MacroscopeSourcesTests/CapabilityMatrixTests.swift` (leak suite gating), `scripts/hw.sh`, DESIGN.md (§2.2 V21, §25.3, §25.4, §25.8, T0.6), `Docs/spikes/FINDINGS.md`, `README.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261217T221514Z-T0.6.tar.gz`.
- Release build on the M5; each generator ran for its duration (results in DESIGN.md §2.2 V21): cpu-burn 10.0 W CPU; gpu-burn 11.7 W and 10.06 GPU-s; ane-burn 1.72 W ANE, with GPU 0.05 W; disk-burn 1,024 MB each way attributed to coalition and process; net-burn 512 MB each way in nettop; mem-grow 300 MB at 302 MB footprint.
- Accept criteria: ANE energy and GPU time appear in the probe's coalition (read by the generators themselves from `coalition_info_resource_usage`, the same source `matrix` uses).
- `scripts/ci.sh --no-xcode`: OK (there is no Xcode project yet). `scripts/hw.sh`: exit 0 (16 tests in 4 suites, then the 2 leak tests alone).
**Findings.** nettop counts loopback only while sockets are open; workloads inherit the shell's coalition; CoreImage hides GPU work; leak tests need their own process. Details in `Docs/spikes/FINDINGS.md`.
**Follow-ups.** T0.8 and the §25.4 accuracy suite must launch workloads through launchd for a coalition of their own (**VERIFY** the method in T0.8). T1.7 must handle short-lived connections. No unit tests for the generators themselves: they live in an executable target and are checked by running them on hardware.

## T0.4 · `macroscope-probe matrix` · 2026-12-17 · done
**Summary.** Added minimal readers for every source (process table and sources A–K, plus power events and pmset) in `MacroscopeSources`, all on safe wrappers, and the `macroscope-probe matrix` command, which prints a table, or JSON with `--json`, and writes `--out <file>`. It also reports system info (§7.16).
**Files.** New: `Sources/MacroscopeSources/Sys/{Sysctl,ProcessCalls,MachCalls,IORegistry,IOReportSession,HIDSensors,PowerCalls}.swift`, `Sources/MacroscopeSources/Shell/ShellCommand.swift`, `Sources/MacroscopeSources/Probe/{SourceProbe,CapabilityMatrix}.swift`, `Sources/macroscope-probe/{ProbeCommand,MatrixCommand,MatrixTable}.swift` (replacing `main.swift`), `Tests/MacroscopeSourcesTests/CapabilityMatrixTests.swift`, `Docs/spikes/matrix-M5-26.7.3.json`. Changed: `CMacroscopeSys.h` and `shim.c` (bridged CF types, 3 new shims), DESIGN.md (§2.2 V20, §4.1, §7.4, §7.5, §7.8, §8), `Docs/spikes/FINDINGS.md`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261217T215650Z-T0.4.tar.gz`.
- `macroscope-probe matrix` on the M5: every source A–K reports a state; 16 of 17 sources are live, and `smc.fans` is `unavailable(no_hardware)` (fanless). JSON saved as `Docs/spikes/matrix-M5-26.7.3.json`.
- Unit tests (everywhere): nettop parsing (last-dot split), creator-PID parsing, rail-name mapping, energy units, little-endian decoding.
- Hardware tests (`scripts/hw.sh`): `everySourceReportsAState` (letters A–K present, valid states, coalition live, JSON round-trip), and the CF ownership tests (10,000 IOReport reads and 500 HID+registry reads, footprint growth under 1 MB).
- `scripts/ci.sh`: OK. Strict memory safety: all unsafe calls are marked and confined to `MacroscopeSources`; the probe executable and the tests contain none.
**Findings.** The GPU-client class prefix is the working test on M5, ANE conformance holds, there is no GPU temperature sensor, the naive HID read is expensive, and the SPI handles are CF objects. Details in `Docs/spikes/FINDINGS.md`.
**Follow-ups.** T1.5 (check GPU clients on M1), T1.9 (cache the HID client), T3.10 (incremental pmset parsing).

## D-23 · Strict memory safety for every Swift target · 2026-12-17 · done
**Summary.** At the owner's request, turned on Swift's strict memory safety (SE-0458) for all 27 Swift targets, tests included. Moved the C-module calls the T0.3 tests made directly into safe wrappers in `Sources/MacroscopeSources/Sys/`: `Syscalls` (coalition ID and usage, responsible PID, IOReport channel count, HID client), `SMCConnection` (a `~Copyable`, read-only SMC owner that closes itself) and `SysCallError`. Each pointer-taking call there is marked `unsafe`; the tests now contain no unsafe code. Extended `check-invariants.sh`.
**Files.** `Package.swift`, `Sources/MacroscopeSources/Sys/{Syscalls,SMCConnection,SysCallError}.swift` (new), `Sources/MacroscopeSources/Placeholder.swift` (removed), `Tests/MacroscopeSourcesTests/CMacroscopeSysTests.swift`, `scripts/check-invariants.sh`, `CLAUDE.md`, DESIGN.md (D-23, V19, §4.1, §4.3, §5.1, §5.6).
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261217T214729Z-strict-memory-safety.tar.gz`.
- With the setting on, the old test file failed the build with 5 "expression uses unsafe constructs but is not marked with 'unsafe'" errors; after the move, `swift build -Xswiftc -warnings-as-errors --build-tests` is clean.
- `scripts/hw.sh`: all 7 C-module tests pass through the wrappers (2 new ones: a missing coalition throws, and a bad SMC key is rejected).
- `check-invariants.sh` negative checks, undone afterwards: `unsafe`, `nonisolated(unsafe)` and `unsafeBitCast` in Core (item 1), `unsafe` in a test (1b), and `.strictMemorySafety()` removed or a target missing `swiftSettings: strict` (1c) each exit 1.
- `scripts/ci.sh`: OK.

## T0.3 · C module `CMacroscopeSys` · 2026-12-17 · done
**Summary.** Wrote the SPI header and shims from DESIGN.md §8: coalition structs and `coalition_info_resource_usage`, the responsibility SPI, IOReport, the private IOHID event-system calls, and SMC key reads. Added CF ownership and nullability annotations so Swift gets managed CF types. Added hardware-gated smoke tests.
**Files.** `Sources/CMacroscopeSys/include/CMacroscopeSys.h`, `Sources/CMacroscopeSys/include/module.modulemap`, `Sources/CMacroscopeSys/shim.c`, `Tests/MacroscopeSourcesTests/CMacroscopeSysTests.swift`, `scripts/hw.sh` (now runs every hardware-gated suite), `Docs/spikes/FINDINGS.md`, DESIGN.md §2.1, §8 and §25.8.
**Evidence.**
- Build: all three `_Static_assert`s pass (`proc_pidcoalitioninfo` = 40, `coalition_resource_usage` = 360, `SMCKeyData` = 80).
- `scripts/hw.sh` passes: `ownCoalitionIsReadable` (cid ≠ 0, `ms_coalition_usage` = 0, `cpu_time_eqos_len` = 7), `responsibilitySPIResolvesOwnPID`, `energyModelChannelGroupResolves` (more than 0 channels), `hidEventSystemClientCreates`, and `smcReadsKeys` (`#KEY` reads; `FNum` is absent on this fanless Mac).
- `scripts/ci.sh`: OK.
**Findings.** The reference Mac is a fanless MacBook Air. Part of the IOHID API is public. CF annotations are needed. Details in `Docs/spikes/FINDINGS.md`.

## T0.2 · Package skeleton and local gate scripts · 2026-12-17 · done
**Summary.** Created `Package.swift` exactly as in §4.3, with swift-argument-parser pinned to **1.8.2** (the latest 1.x on 2026-12-17). Every target has a placeholder; resource directories exist; each test target has one trivial test. Wrote the local gate and support scripts.
**Toolchain.** `xcode-select -p` = `/Applications/Xcode.app/Contents/Developer`. Xcode 27.3 (27C47). Apple Swift 6.4.4 (swiftlang-6.4.4.3.6, clang-2100.5.3.3). SDK `MacOSX27.3.sdk` (27.3). The SDK has FoundationModels, ServiceManagement, WidgetKit, AppIntents, the Swift XPC module and `libIOReport.tbd` (63 `IOReport*` symbols, including every function DESIGN.md uses).
**Files.** `Package.swift`, `Package.resolved`, `.swift-format`, `Config/Identity.xcconfig`, `Sources/*` (placeholders, `MacroscopeCore/MacroscopeVersion.swift`, `MacroscopeIPC/Identity.swift`, `MacroscopeCore/Resources/validated.json` = `[]`), `Tests/*/SmokeTests.swift`, and `scripts/{ci,hw,snapshot,test,check-invariants,check-identity,check-kb,format}.sh`.
**Evidence.**
- `scripts/ci.sh`: build (warnings as errors), test, invariants, identity, format-lint and kb-schema all PASS.
- Negative checks, done by hand and then undone: `UnsafePointer` plus `import Darwin` in Core, `URLSession` in Store, `print(` in MCP, and `XPCListener(` without `requirement:` outside `#if MACROSCOPE_DEV` each made `check-invariants.sh` exit 1, with the dev-only listener correctly ignored. An unused variable made the `build` step fail (warnings are errors). `check-kb.sh` accepts a well-formed card and rejects a malformed one.
- `scripts/snapshot.sh` was tested in a scratch copy: the archive excludes `.git`, `.build` and `Fixtures/local`; `--restore` without `--yes` refuses; `--restore … --yes` takes a pre-restore snapshot, removes added files, restores changed ones and leaves `.git` and `Fixtures/local` untouched.
**Notes.** `check-kb.sh` checks JSON syntax and the required top-level keys only; full schema validation arrives with the knowledge-base task (M4). `hw.sh --accuracy` and `--bench` exit 2 until those suites exist.

## T0.1 · Repository hygiene and scaffold retirement · 2026-12-17 · done
**Summary.** Took a full snapshot, archived the Rust scaffold and the Python monitor, then deleted them. Removed `.DS_Store` files. Added `CLAUDE.md` and this log. `.gitignore` and `.git` were left untouched.
**Files.** `Docs/archive/rust-scaffold-2026-06.tar.gz` (new), `CLAUDE.md` (new), `Docs/PROGRESS.md` (new). Removed: `crates/`, `Cargo.toml`, `scripts/macroscope_monitor.py`, `.DS_Store`.
**Evidence.**
- Snapshot `../Macroscope-snapshots/20261217T213509Z-T0.1-before.tar.gz` (167 KB).
- `tar -tzf` on the archive lists every file and directory from `crates/`, `Cargo.toml` and `scripts/macroscope_monitor.py` (compared with `comm`: nothing missing).
- `find . \( -name '*.rs' -o -name Cargo.toml \) -not -path './.git/*'` prints nothing.
- The C probes in `Tools/probes/c/` compile with Xcode's clang. `coal` reports `sizeof cru=360` and timebase 125/3.
