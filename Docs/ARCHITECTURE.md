# Macroscope — Architecture

> Status: **Re-plan draft (v2)**, 2026-12-01. Supersedes the Rust/TUI
> architecture in [archive/2026-06-original-plan/](archive/2026-06-original-plan/ARCHITECTURE.md).
> Companion docs: [PRD.md](PRD.md), [METRICS_MODEL.md](METRICS_MODEL.md), [REPLAN_2026-12.md](REPLAN_2026-12.md)

---

## 0. ADR-001: All Swift, no Rust core

**Decision:** Macroscope is a single-language Swift 6 codebase. The Rust workspace
scaffold is retired (tag it `rust-scaffold-2026-06`, then delete it in the M1 PR).

**Context.** We weighed two options: a Rust core with a SwiftUI front end over
UniFFI, or Swift throughout. The deciding facts:

| Factor | Rust core + SwiftUI | All Swift | Weight |
|---|---|---|---|
| Calling IOKit, IOReport, libproc and SMC | Hand-written `extern` blocks. `objc2-io-kit` does not cover the private IOReport or IOHID symbols | Imported directly from C through a module map, as Stats does at 43.8k stars | High |
| Apple-only frameworks we need | XPC, SMAppService, FoundationModels, WidgetKit, App Intents and Swift Charts are all Swift-only, so the Rust core would still need a Swift shell around it | Native | **Decisive** |
| One engine for app, CLI, MCP and agent | Rust's main argument | Swift does this equally well: the CLI and agent are Swift executables linking the same package | Neutral |
| Full-screen TUI | ratatui 0.30 is excellent | Swift has no comparable TUI library | Low (TUI is a non-goal) |
| Memory safety at the FFI edge | Strong, with `unsafe` contained | Strong, with `Unsafe*` contained, Swift 6 strict concurrency, and data-race safety by default | Neutral |
| Toolchain, debugging, Instruments, signing | Two build systems, XCFramework plumbing, debugging across languages | One Xcode project and SwiftPM, with Instruments end to end | High |
| Sunk cost | About 600 lines of Rust built on `sysinfo`; none of the hard work is done | — | Negligible |
| Precedent | No well-known SwiftUI macOS app ships on a Rust core | Stats, SiliconScope, iStat Menus | Medium |

**Consequences.**
- **We lose a mature same-language TUI framework, not the TUI itself.** Swift has no ratatui or Bubble Tea equivalent: swift-tui 0.26 is a pre-1.0 beta. A TUI is just another client of the agent's versioned stream. It is committed for v1.1: a swift-tui spike first, then a custom Swift renderer (about 4–6 weeks) if the spike fails, with a ratatui client as the last resort. See [DEMAND_RESEARCH_2026-12.md §5](DEMAND_RESEARCH_2026-12.md).
- The agent's NDJSON / Unix-socket stream is a **public, versioned API from M1**, so that a TUI, exporters or third-party clients need no engine changes.
- We lose the "Rust-native" identity. The new identity is "honest, causal, agent-native".
- **Revisit trigger:** if a first-class TUI or Linux support ever becomes a goal, extract `MacroscopeCore` (pure Swift, no Darwin) first, and reconsider then.

---

## 1. Architectural goals

1. **One engine, many surfaces.** The app, widgets, CLI and MCP all read from one
   background agent. No two processes run the sampler.
2. **The recorder runs while the app is closed.** History and incidents are the product, so sampling cannot depend on a window being open.
3. **Least privilege by construction.**
   - User-level by default.
   - The root helper is opt-in and read-only, and exposes three XPC calls.
4. **Honesty in the type system.** A metric value cannot be created without a confidence label, a method and a source.
5. **Fail closed.** A broken source yields `unavailable(reason)`, never 0, never stale data presented as live.
6. **Testable without hardware.** Attribution, detectors and explanations run on recorded fixtures in CI.

## 2. Processes

```
 ┌───────────────────────────┐   ┌──────────────┐   ┌───────────────────────────┐
 │ Macroscope.app (SwiftUI)   │   │  Widgets /   │   │ macroscope CLI            │
 │ menu bar · window · intents│   │  Controls    │   │ now·top·stream·watch·mcp  │
 └─────────────┬─────────────┘   └──────┬───────┘   └─────────────┬─────────────┘
               │ XPC (versioned)        │ App Group snapshot      │ XPC
               └──────────────┬─────────┴─────────────────────────┘
                              ▼
 ┌─────────────────────────────────────────────────────────────────────────────┐
 │ macroscope-agent   (LaunchAgent via SMAppService.agent, runs as the user)      │
 │ Sampler → Attribution → Ring buffers → Recorder (SQLite) → Detectors → Facts   │
 └───────────────┬─────────────────────────────────────────────────────────────┘
                 │ XPC (optional, code-signing requirement enforced both ways)
                 ▼
 ┌─────────────────────────────────────────────────────────────────────────────┐
 │ macroscope-helper  (LaunchDaemon via SMAppService.daemon, root, OPT-IN)        │
 │ read-only: rusage for all pids · (spike S4) rail power via powermetrics       │
 └─────────────────────────────────────────────────────────────────────────────┘
```

| Process | Lifetime | Privilege | Responsibilities |
|---|---|---|---|
| `Macroscope.app` | When the user opens it; the menu bar item is a login item | User | UI only. Never samples itself. |
| `macroscope-agent` | Always on once enabled | User | Sampling, attribution, history, incidents, fact sheets, serving XPC |
| `macroscope-helper` | Always on once enabled | Root | Per-process detail inside other users' coalitions, read through `proc_pid_rusage` for processes the user cannot see. App-level totals do not need it. Rail power on macOS 27 (spike S4). **No write paths at all.** |
| `macroscope` CLI | Per call | User | Thin XPC client. With no agent running, it starts an in-process engine for `now`, `stream` and `watch`, without history. |
| Widget extension | Managed by the system | Sandboxed | Reads a compact snapshot the agent writes to the App Group container. Never sends XPC. |

**The MCP server** is `macroscope mcp`, the CLI over stdio. An agent such as Claude
Code launches it, and it forwards requests to `macroscope-agent` over XPC. It is
never reachable from the network.

## 3. Swift package layout

```
Macroscope/
├── Package.swift                     # SwiftPM: all libraries + CLI
├── Macroscope.xcodeproj              # app, agent, helper, widget targets (thin)
├── Sources/
│   ├── CMacroscopeSys/               # C module: IOReport/SMC/HID decls, libproc shims
│   ├── MacroscopeSources/            # typed readers; the ONLY Swift with Unsafe*
│   ├── MacroscopeCore/               # model, Labeled<T>, attribution, detectors (no IOKit)
│   ├── MacroscopeStore/              # SQLite tiers (system libsqlite3), retention
│   ├── MacroscopeIPC/                # versioned Codable XPC protocol, client + server
│   ├── MacroscopeExplain/            # fact sheets, FoundationModels narrator, template, validator
│   ├── MacroscopeMCP/                # stdio JSON-RPC MCP server (spec 2026-07-28)
│   ├── MacroscopeLocalAI/            # runtime detection + loopback probes
│   └── macroscope/                   # CLI (swift-argument-parser)
├── Apps/
│   ├── MacroscopeApp/                # SwiftUI app + MenuBarExtra
│   ├── MacroscopeAgent/              # LaunchAgent main
│   ├── MacroscopeHelper/             # LaunchDaemon main
│   └── MacroscopeWidgets/            # WidgetKit + Controls
├── Fixtures/                         # recorded sample streams per chip/OS
└── Tests/
```

### Dependency rules (enforced in CI)

```
App / CLI / Agent ─▶ IPC ─▶ Core ◀─ Store, Explain, MCP, LocalAI
Agent ─▶ Sources ─▶ CMacroscopeSys
Helper ─▶ Sources (rusage subset only)
```

- `MacroscopeCore` imports only Foundation. It contains no IOKit, Darwin syscalls or `Unsafe*`.
- `Unsafe*` and CoreFoundation retain and release appear only in `MacroscopeSources`. A CI grep enforces this.
- UI targets never import `MacroscopeSources`.
- Swift 6 language mode, complete strict concurrency, and warnings treated as errors.

## 4. Engine internals

### 4.1 Sampler

- A dedicated `SamplerActor` driven by a `DispatchSourceTimer` (1 Hz, 50 ms leeway) and timestamped with `ContinuousClock`.
- It reads each source at its own cadence, so expensive reads do not run every tick:

| Source | Cadence | Notes |
|---|---|---|
| Coalition resource usage, all coalitions | 1 s | **The headline layer:** app-level CPU, GPU and ANE energy for every user |
| `proc_pid_rusage` v6, all PIDs | 1 s | About 650 PIDs. Same-uid processes only without the helper. Spike S9 sets the overhead budget |
| IOReport deltas (GPU Stats, Energy Model, CPU Stats) | 1 s | Gated on macOS 27, see METRICS_MODEL §5 |
| GPU per-client `AppUsage` (IORegistry) | 2 s | A walk of the IORegistry; cache the client services |
| ANE user clients (IORegistry) | 2 s | Presence plus PID |
| NetworkStatistics | Event-driven | Callbacks are accumulated into per-tick counters |
| SMC/HID temperatures, fans | 5 s | Expensive and slow-moving |
| Thermal state, memory pressure | Notifications | `ProcessInfo` and dispatch memory-pressure sources |
| Battery (IOPowerSources) | 10 s | Plus change notifications |

- **Burst mode:** while the main window is focused, the app can request 4–10 Hz for the rusage and IOReport sources. The agent goes back to 1 Hz when the app's XPC connection drops.

### 4.2 Attribution pipeline (per tick)

1. **Diff:** take cumulative counters minus the previous values, keyed by `(pid, start_time)`, to get a `ProcessTick`. A PID whose start time changed was reused, so its history starts over.
2. **Join:** add GPU client deltas, ANE presence and footprint, and network deltas to each `ProcessTick`.
3. **Apportion:** split global energy (GPU, ANE, DRAM) across processes using the methods in METRICS_MODEL §4, and label the result.
4. **Group:** combine processes into an `AppTick` by responsible process or bundle. The rest go into "System" and "Other users".
5. **Coverage:** compare the summed per-process energy with package energy, where package energy is available, and expose the result as `coverage` (for example, "84% attributed").
6. **Publish:** send the result to ring buffers, the recorder, the detectors, and XPC subscribers.

### 4.3 Recorder

- An in-memory ring holds 2 hours at 1 s. Rollups go to SQLite (WAL mode): 10 s for 48 hours, 1 minute for 30 days.
- To keep size bounded, each tick stores the **top 25 processes** by energy, plus the top 5 by each other metric, plus an "other" bucket. Process identity rows are deduplicated.
- Default cap: 500 MB. When it is reached, the oldest tier is downsampled first.
- Rough schema:
  - `process(id, pid, start_time, name, path, bundle_id, responsible_id, uid)`
  - `sys_sample(ts, tier, …labeled columns…)`
  - `proc_sample(ts, tier, process_id, cpu_ns, energy_nj, gpu_ns, ane_fp, net_rx, net_tx, disk_r, disk_w, mem_fp)`
  - `incident(id, kind, start, end, trigger, culprits_json, facts_json)`
  - `receipt(id, cmd, start, end, json)`
  - `source_health(ts, source, state, detail)`

### 4.4 Incident detectors

- Pure functions over the rolling window, of the form `(Window) -> [IncidentCandidate]`.
- They use rolling per-Mac baselines (P50 and P95 over 7 days) plus absolute floors, with hysteresis and a minimum duration, so incidents do not flap.
- When an incident opens, the detector freezes a **culprit snapshot**: the top 5 apps and processes by the metric that triggered it, with labels, plus their share of the window.
- Detectors are tested in CI against fixtures in `Fixtures/` (for example, "Xcode build on M1/26.7" should produce a thermal incident blaming `swift-frontend`).

### 4.5 Explain

```
Incident ─▶ FactSheet (≤ ~1.5K tokens, every fact has an ID and a label)
         ─▶ Narrator: FoundationModels (@Generable Explanation{sentences:[{text, factIDs}]})
                     └─ fallback: deterministic template
         ─▶ Validator: every number in text must match a cited fact (±rounding); else reject → template
```

- The model only ever sees the fact sheet, never raw time series. Its output uses guided generation, so it is structured and every sentence cites the facts it relies on.
- The narrator runs in the **app**, not the agent, because FoundationModels availability is tied to the user session and Apple Intelligence settings. The validator lives in `MacroscopeExplain` and is unit-tested.
- MCP `explain(id)` returns both the fact sheet and the narration, so a stronger external agent can re-narrate from the same facts.

### 4.6 Energy budget and adaptive cadence

**The key fact.** Every attribution source is a **cumulative counter**: coalition energy (including tasks that have exited), rusage, GPU time and nettop bytes. Sampling less often loses *time resolution*, not *totals*. The overnight, since-unplugged and update-impact reports are equally exact at 0.1 Hz and at 1 Hz. So we sample slowly by default, and faster only when someone is looking or an incident is being captured.

**Measured on M5 / macOS 26.7.3** with C benchmarks run as the user. A Swift implementation must re-verify these in spike S9.

| Item | Cost |
|---|---|
| Whole Mac, normal desktop load (Σ coalition CPU+GPU+ANE) | **4.30 W** |
| Naive tick: rusage, coalition and flags for all 680 PIDs, at 1 Hz | 12 ms per tick, 1.2% of one core, **5.0 mW** |
| Optimized tick at 1 Hz, background QoS (all 500 coalitions; static per-PID info cached; rusage only inside the 20–40 *active* coalitions) | **≈1.0 mW** |
| Optimized tick at 0.1 Hz | **≈0.13 mW** |
| `nettop` streaming at 1 Hz | **4.55 mW**. This is the most expensive source, so it is never streamed. One-shot reads every 30 s or more give the same byte totals |
| GPU client walk in IORegistry | about 30 ms through the `ioreg` CLI, including spawning the process (an upper bound) |
| The menu bar item redrawing, which WindowServer has to composite | **not measured yet** (spike S9). Treated as a risk |

**Power modes.** Cadences can be configured. The estimated costs are for the agent alone.

| Mode | Trigger | Core tick | Network | GPU / ANE clients | Temperatures | Estimated cost |
|---|---|---|---|---|---|---|
| Plugged in | AC power | 1 Hz | 10 s one-shot | 2 s | 5 s | ~2 mW |
| Battery, in use | battery, user active | 0.5 Hz | 30 s | 5 s | 10 s | ~1 mW |
| Battery, idle | display asleep or no input for 5 minutes | 0.1 Hz | 120 s | 30 s | 60 s | ~0.2 mW |
| Low Power Mode | `isLowPowerModeEnabled` | 0.1 Hz | off (bytes caught up later) | 60 s | off | ~0.1 mW |
| **Asleep** | system sleep | **nothing** | — | — | — | **0** |
| Incident capture | detector armed | 1 Hz for its duration | 10 s | 2 s | 5 s | brief |
| Window visible | app in front | 2–10 Hz burst | 5 s | 1 s | 2 s | tens of mW, **only while visible** |

**Rules (review failures if violated):**
1. **Never wake the Mac.** No scheduled wake requests, no Power Nap participation, no `IOPMAssertion` of any kind. The overnight report is rebuilt *after* wake, from cumulative counters and the `pmset` log.
2. **Timers have a 10% leeway** (`DispatchSourceTimer`), so the system can coalesce our wake-ups with others. All agent work runs at `.utility` or background QoS, which is eligible for efficiency cores.
3. **Disk writes are capped at ≤20 MB per day.**
   - The 1 s tier lives only in RAM.
   - The 10 s and 1 minute rollups are committed in batches every 60 s on AC and every 5 minutes on battery.
   - CI measures the actual bytes written. (Stats #2720 drew complaints about hundreds of GB per day.)
4. **The menu bar redraws only when what it displays changes**, at most once per 5 s on battery, with no animation. Sparklines appear only in the popover.
5. **On-demand features cost nothing when unused.** Foundation Models narration, local-AI loopback probes and container stats run only when requested or when a matching runtime is detected.
6. **Self-measurement.** The agent reads its own `ri_energy_nj` and disk bytes, shows them in the UI (FR-35), and logs them in `source_health`. A CI benchmark fails the build if the 1-hour average on battery-idle cadence exceeds budget.

**Battery math.** A ~53 Wh MacBook Air battery at a 4.3 W load lasts about 12.3 h. A 2 mW average agent costs about **20 seconds of runtime per full charge**. The window, the menu bar's cost in WindowServer, and any bugs that keep the Mac out of deep idle matter far more than sampling does. That is why rules 1–4 exist.

### 4.7 IPC

- The protocol is a versioned `Codable` request/response set over `NSXPCConnection`, carried as `Data` payloads. Version skew is handled through a `hello` exchange that advertises capabilities.
- Every listener calls `NSXPCConnection.setCodeSigningRequirement` to verify the peer's code-signing requirement: the agent checks its clients, and the helper checks the agent.
- Subscriptions are push-based: clients ask for "ticks at N Hz", "incidents" or "source health".

## 5. Privileged helper design (opt-in)

- It is installed through `SMAppService.daemon`, with a plist bundled in the app. The user approves it in System Settings.
- **It exposes three XPC methods and nothing else:**
  - `rusage(pids:) -> [RusageV6]`
  - `railPower() -> RailSample?` (only if spike S4 passes)
  - `version()`
- It accepts no paths, no command strings and no PIDs to signal. It only accepts callers carrying the agent's signing requirement.
- It holds no state and writes no files.
- **Health:** on every launch the agent checks the XPC connection to the helper. If the check fails, it unregisters and re-registers the helper, then shows a repair UI. This works around the Background Task Management staleness Stats hit on macOS 27.
- The threat model is in `THREAT_MODEL.md`, to be written in M5.

## 6. Distribution and updates

- Developer ID signing, hardened runtime, and notarization are done in CI.
- A Homebrew cask installs the app and symlinks `macroscope` to `$(brew --prefix)/bin`. Homebrew has cut off casks that fail Gatekeeper since 2026-09-01, so notarization is required.
- Sparkle 2.10 (EdDSA-signed appcast) handles in-app updates. The agent and helper are updated with the app, and are restarted after a version handshake.
- macOS 26 is the minimum. macOS 27-only APIs, such as newer FoundationModels context APIs, sit behind `if #available`.

## 7. Testing strategy

| Layer | Approach |
|---|---|
| Sources | Integration tests on self-hosted runners: at least one M1 and one M5, on macOS 26 and 27. Results are compared with `powermetrics`, Activity Monitor and `nettop` within stated tolerances |
| Core, Detectors | Pure unit tests plus fixture replays (`.mscope` recordings checked into `Fixtures/`) |
| Explain | Eval set of about 100 incidents. Metrics: 0 unvalidated numbers, and correctly cited facts |
| MCP | Conformance tests against the 2026-07-28 spec, plus a scripted Claude Code session |
| Overhead | Benchmark job measuring the agent's average CPU and RSS over 1 hour idle and under load. A regression fails the build |
| Honesty | A schema test asserting that every exported value has `confidence`, `method` and `source` |

## 8. Invariants (review failures if violated)

1. `Unsafe*` and CoreFoundation retain and release appear only in `MacroscopeSources`.
2. No `Labeled<T>` can exist without `confidence`, `method` and `source`. Raw numbers never cross the IPC boundary.
3. "Unavailable" is never rendered as 0.
4. No network access, apart from opt-in loopback probes.
5. The helper has no write or exec paths.
6. Process identity is `(pid, start_time)`.
7. Explanations contain only numbers that pass the validator.
