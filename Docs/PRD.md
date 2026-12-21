# Macroscope: Product Requirements Document

| | |
|---|---|
| **Version** | v3.0, build-ready |
| **Date** | 2026-12-01 |
| **Status** | Normative. This is the single source of truth for *what* Macroscope does. |
| **Companion** | [DESIGN.md](DESIGN.md) is the single source of truth for *how* it is built, and holds the task backlog. |
| **Supersedes** | [archive/2026-12-v2-draft/PRD.md](archive/2026-12-v2-draft/PRD.md) and [archive/2026-06-original-plan/PRD.md](archive/2026-06-original-plan/PRD.md) |
| **Background (non-normative)** | [REPLAN_2026-12.md](REPLAN_2026-12.md) covers why we re-planned. [DEMAND_RESEARCH_2026-12.md](DEMAND_RESEARCH_2026-12.md) covers user evidence. [METRICS_MODEL.md](METRICS_MODEL.md) covers the evidence for attribution. |

> **For the implementing engineer or agent.** Read §0, then §6 (principles), §7
> (labels), then the requirement you are implementing in §9. Every requirement has
> an ID (FR-n or NFR-n), a release target, a milestone and acceptance criteria. If
> this document and DESIGN.md disagree on *behaviour*, this document wins. If they
> disagree on *implementation*, DESIGN.md wins. Report any disagreement you find;
> do not silently choose one.

---

## 0. How to read this document

- **MUST**, **SHOULD** and **MAY** have their RFC 2119 meanings.
- **Release targets:**
  - **1.0** means required for the first public release.
  - **1.1** means committed for the next minor release.
  - **1.x** means planned but not scheduled.
- **Milestones** (M0–M6) are defined in §11 and in [DESIGN.md Part III](DESIGN.md#part-iii--build-plan).
- **"Label"** always means one of the five confidence labels in §7.
- **"App"** means a *resource coalition*, the kernel's own grouping of processes (§7.3). **"Process"** means one PID instance, identified by `(pid, start_time)`.
- **"Agent"** in lower case means the background `macroscope-agent` process. **"AI agent"** means an external LLM agent such as Claude Code talking to us over MCP.
- Numbers quoted as **verified** were measured on an Apple M5 (Mac17,4) running macOS 26.7.3 as an ordinary user, on 2026-12-01 or earlier. The log is in DESIGN.md §2.3.

---

## 1. Summary

**Macroscope tells you what your Mac did, who caused it, and how sure it is: live,
in the past, and to your AI agent.**

It is a free, open-source (MIT), native macOS app for Apple Silicon, made of:
- a menu bar item, a main window, and widgets;
- a `macroscope` CLI;
- an MCP server for AI agents.

All of them read from one always-on, very low-cost background recorder.

Three things nobody else ships together:
1. **Complete per-app attribution of CPU, GPU and Neural Engine (ANE) *energy* without root, for every process on the system**, root daemons and other users included. This is verified: all 498 coalitions on the test M5 were readable sudoless.
2. **A flight recorder with incidents.** It answers "what drained my battery overnight", "since I unplugged" and "since the OS update", and it freezes the culprits at the moment something happened.
3. **Honesty end to end.** Every number carries a confidence label. A missing number is never shown as zero. The monitor shows its own cost. Explanations never invent numbers.

---

## 2. Problem

People with Apple Silicon Macs routinely ask:

| Question | Today's answer |
|---|---|
| "Why is my Mac hot or loud right now?" | Activity Monitor shows CPU %, but not GPU or ANE energy per app, and not root daemons' energy. |
| "What drained my battery overnight or while asleep?" | Nothing answers this. `pmset -g log` is unreadable to most people. |
| "Battery got worse after the OS update. Who is it?" | Nothing answers this. Every monitor shows *now*, not *before and after*. |
| "Is mds_stores / mediaanalysisd stuck, or just indexing?" | Forum threads. |
| "Which app is really responsible, including the daemons doing work *for* it?" | Nothing answers this. |
| "My monitor says 0 W / 1 kW / uses 10% CPU itself." | Monitors are distrusted, for good reason. |
| "My AI agent needs to know whether it is safe to run a heavy build" | Existing MCP servers expose only `get_vitals`. |

The evidence and scoring are in [DEMAND_RESEARCH_2026-12.md](DEMAND_RESEARCH_2026-12.md). The top five themes all scored 12 out of 12: long-range history, overnight drain, post-update drain, trustworthy numbers, and the monitor's own overhead.

## 3. The wedge (what we own)

| # | Gap | What Macroscope does | Requirements |
|---|---|---|---|
| G1 | Root and other-user processes are invisible to attribution tools (216 of 646 PIDs were unreadable as the user on the test M5) | Coalition accounting gives **complete app-level attribution without root**. An opt-in read-only helper adds per-process detail | FR-2, FR-3, FR-48 |
| G2 | Nobody attributes ANE or GPU **energy** per app | Coalition `ane_energy_nj` and `gpu_energy_nj` give **Modeled** per-app energy | FR-2, FR-4 |
| G3 | "Which process caused that spike?" only works live | Flight recorder plus incidents with frozen culprits | FR-6 to FR-12 |
| G4 | Honesty labels are partial | One taxonomy across every metric, plus a health score for each source | FR-4, FR-35, FR-36, FR-44 |
| G5 | Agent integrations are shallow | MCP exposes incidents, labeled attribution, receipts and explanations | FR-16 to FR-18, FR-39 |
| G6 | No local plain-language explanation | On-device Foundation Models narration, validated against facts. A template is the fallback | FR-13 to FR-15 |
| G7 | Nobody answers the questions people ask by name | Named reports: overnight, since unplugged, update impact | FR-23 to FR-25 |
| G8 | Monitors are distrusted | Self-cost shown live, plausibility guards, surviving sleep and wake | FR-35 to FR-38 |

We do **not** compete on breadth of SoC gauges, themes, skins or fan control.

---

## 4. Users

### 4.1 Personas

| ID | Persona | Context | Top jobs-to-be-done |
|---|---|---|---|
| P1 | **Developer** | Xcode, Rust and Node builds, Docker/OrbStack, IDEs, coding agents | "Why is my build slow or my Mac hot?" "What did this command cost?" "Did my agent leave orphans?" |
| P2 | **Local-AI user** | Ollama, LM Studio, MLX, llama.cpp | "Is the model using the GPU or ANE? How much energy per token? Will a bigger model fit?" |
| P3 | **Power user** | Laptop on battery, cares about drain, noise and heat | "What woke my Mac overnight? Who drained my battery since I unplugged? Did the update make things worse?" |
| P4 | **AI coding agent** (machine user) | Claude Code or similar, acting for P1–P3 | "Is it safe to start a heavy job? What did my session spawn? Why was the Mac hot at T?" |

### 4.2 Key user stories (each is an end-to-end acceptance scenario)

| ID | Story | Covered by |
|---|---|---|
| US-1 | As P3, I click the menu bar icon and within 10 s know which app is making the Mac hot, how sure Macroscope is, and how much it costs. | FR-1–4, FR-50 |
| US-2 | As P3, I open the Mac in the morning and see "Overnight: lost 14%. 3 dark wakes (2 by `apsd`, 1 by `backupd`). 61% of the drop is explained by app activity during dark wakes." | FR-23 |
| US-3 | As P3, I see per-app battery share since I unplugged, like on iPhone. | FR-24 |
| US-4 | Three days after a macOS update, I get a report: "`mediaanalysisd` now uses 4.1× more energy per active hour than before 26.7.3." | FR-25 |
| US-5 | As P1, I run `macroscope watch -- cargo build --release` and get a receipt with wall time, CPU time, energy, peak memory, I/O and incidents. | FR-21 |
| US-6 | As P1, the fan spun up at 14:14. I open Timeline, click the incident pin, and see that `swift-frontend` (inside Xcode) used 71% of energy then. | FR-6–11, FR-51 |
| US-7 | As P4, I call MCP `headroom()` before a heavy job and get thermal, battery and memory headroom with labels. | FR-39 |
| US-8 | As P2, I see that Ollama has a 9.1 GB model loaded, uses the GPU, and costs ~0.21 J per token (Estimated). | FR-19, FR-20 |
| US-9 | As P3, I see that `mds_stores` is "indexing, normal for this Mac", or "elevated 6 h, possibly stuck", with what triggers it. | FR-27 |
| US-10 | As any user, I see Macroscope's own cost ("0.8 mW · 31 MB · 6 MB written today") and trust it. | FR-35 |

---

## 5. Scope

### 5.1 In scope for 1.0
The engine, CLI, agent, app (menu bar, Now, Timeline, Reports, Local AI, Sources, Settings), incidents and alerts, reports FR-23–FR-28 and FR-30, MCP, explanations, the helper, receipts, widgets and Controls, App Intents, notarized distribution with a Homebrew cask and Sparkle.

### 5.2 Committed for 1.1
- **FR-60 TUI** `macroscope top` (interactive when stdout is a TTY), aimed at headless and SSH Macs.
- FR-29 Apple Intelligence cost.
- FR-33 throttling indicator.

### 5.3 1.x (planned, unscheduled)
FR-31 disk wear, FR-32 container and VM energy, FR-34 core-tier breakdown, signed shareable receipts, Prometheus and OpenTelemetry exporters (through `stream`).

### 5.4 Non-goals (never in 1.x unless this PRD is amended)
- Fan control or any SMC or hardware **writes**.
- Killing, renicing or "optimizing" processes from any surface, MCP and explanations included.
- Mac App Store distribution, because private IOReport and coalition access is incompatible with the sandbox.
- Cloud LLMs, telemetry, analytics, crash uploaders, or any network access other than opt-in loopback probes.
- Remote, fleet or multi-Mac monitoring.
- Intel Macs and macOS versions older than 26.
- Mapping browser tabs to processes, which needs a browser extension.
- Power for ports, displays or USB.
- Reverse-engineering per-firmware AppleCLPC channel IDs (DESIGN.md D-07).

---

## 6. Product principles (tie-breakers for every decision)

1. **Never lie.** Never present a modeled, estimated or inferred number as measured. **Never present a missing number as zero.** No number appears anywhere (UI, CLI, JSON, MCP, widgets, notifications, explanations) without its label.
2. **App first, process second.** Answers start at the app (coalition) level, which is complete for every user. Process detail is a drill-down.
3. **History is the product.** The recorder must run when the app is closed, and it must survive sleep, crashes and updates.
4. **Cost nothing.** The background agent must be invisible on a battery graph (NFR-1). It never wakes the Mac.
5. **Local only.** Nothing leaves the Mac.
6. **Read-only.** We observe; we never control.
7. **Fail closed.** A broken source becomes `unavailable(reason)`, visibly, with a reason a human can read.
8. **Explain, don't invent.** Language models narrate facts the engine computed, citing them by ID. They never compute anything.

---

## 7. The honesty label system (user-facing contract)

### 7.1 Labels

| Label | Meaning | Table badge | Long form (tooltip, VoiceOver) | Example |
|---|---|---|---|---|
| **Measured** | A kernel or hardware counter for exactly this entity | `M` | "Measured: read from a kernel counter" | Process CPU time; GPU time per client; bytes per process |
| **Modeled** | Apple's own energy model for exactly this entity (the same figures Activity Monitor trusts) | `Mod` | "Modeled: Apple's kernel energy model" | `ri_energy_nj`; coalition `ane_energy_nj` |
| **Estimated** | Macroscope's own apportioning; the method is always shown | `≈` | "Estimated: split by Macroscope using <method>" | Coalition ANE energy split across 2 ANE-client processes |
| **Inferred** | A correlation, not a counter | `?` | "Inferred: likely, based on <basis>" | "Likely triggered by Codex launch" |
| **Unavailable** | Missing, denied, gated, stale or implausible. Always has a reason | `—` | "Unavailable: <reason text>" | "Needs the optional helper" |

Rules:
- The badge is **text**, never colour alone (NFR-6). Colour MAY reinforce it: Measured and Modeled are neutral, Estimated is slightly dimmed, Inferred is italic, Unavailable is grey.
- An Unavailable value renders as `—` plus its badge. It is **never** rendered as `0`, `0 W`, an empty bar or a zero-height chart segment. Charts show it as a gap or hatching.
- A sum that includes any Estimated child is at best Estimated. A sum with an Unavailable child is shown with a "partial" marker and the coverage percentage. The full propagation rules are in DESIGN.md §10.6.

### 7.2 Unavailable reasons (user-visible text)

| Reason code | User text |
|---|---|
| `warming_up` | "Collecting the first sample…" |
| `needs_helper` | "Belongs to another user. Install the optional helper to see per-process detail" |
| `permission_denied` | "macOS denied access" |
| `energy_model_gated` | "macOS 27 restricts this sensor" |
| `source_stale` | "Sensor stopped updating" |
| `not_supported_on_chip` | "Not available on this chip" |
| `not_supported_on_os` | "Not available on this macOS version" |
| `no_hardware` | "This Mac has no such sensor" (for example, fans on a MacBook Air) |
| `implausible` | "Reading was physically impossible and was discarded" |
| `counter_reset` | "Counter reset; skipped this interval" |
| `insufficient_data` | "Not enough history yet" |
| `runtime_does_not_report` | "This runtime doesn't report it" |
| `probe_disabled` | "Local AI probes are off (Settings → Privacy)" |
| `agent_unavailable` | "Background recorder isn't running" |
| `process_exited` | "Process has exited" |
| `asleep` | "Mac was asleep" |
| `not_recorded` | "Not recorded at this resolution" |

### 7.3 Entities

| Entity | Identity | Notes |
|---|---|---|
| **App** | A resource coalition, mapped over time to a stable **AppKey**: the bundle ID if there is one, else the leader's executable path, else `coalition:<name>` | Kernel counters include tasks that have exited. Categories: `user_app`, `system` (root or Apple daemons), `other_user` |
| **Process** | `(pid, start_time)` | A PID whose start time changes is a new process |
| **SoC** | Components: CPU clusters named from `hw.perflevelN.name` (for example "Super" and "Efficiency" on the M5), GPU, ANE, DRAM | Never assume two clusters or the names "P" and "E" |

---

## 8. Surfaces

### 8.1 Menu bar item (FR-50)
- **Icon:** three states, each with a distinct glyph shape (not just colour):
  - **calm**
  - **busy:** package power above this Mac's P95 baseline, or CPU above 60%, for 30 s
  - **hot:** thermal pressure at moderate or above, or an open incident of severity `high`
- **Optional text** (Settings, default *off on battery*, *on* on AC): one sentence, at most 32 characters, such as `Xcode 18 W`. It redraws only when its content changes, and at most once every 5 s on battery.
- **Popover** (opens in under 150 ms from the agent's cached state):
  1. A status sentence: "Busy: Xcode build is using 18 W (Modeled). Fans rising."
  2. The top 3 apps by energy rate, each with label badges for energy (W), CPU and GPU.
  3. A 15-minute package-power sparkline, with gaps where data is Unavailable.
  4. The latest incident (kind, time, top culprit) → "Open in Timeline".
  5. Coverage: "94% attributed", or "coverage n/a" when there is no independent package measurement.
  6. Footer: Macroscope's own cost (FR-35), "Mark this moment" (FR-9), "Open Macroscope", and a settings gear.
- **States:**
  - agent not running → "Recorder is off" with a Start button
  - helper broken → a repair link
  - first 2 s → `warming_up`

### 8.2 Main window
`NavigationSplitView` with a sidebar: **Now**, **Timeline**, **Reports**, **Local AI**, **Sources**. Settings live in a standard Settings window.

| Tab | Content | Requirements |
|---|---|---|
| **Now** | SoC strip (CPU clusters, GPU, ANE, DRAM power and utilization, temperatures, fans, thermal pressure, memory pressure, battery) · culprit table grouped by app, expandable to processes · columns Energy W, CPU %, CPU ms/s, GPU ms/s, GPU W, ANE W, Memory, Disk R/W, Net in/out · sort, search, and a category filter (user apps, system, other users) · per-row label badges · "done on your behalf" column (FR-28) | FR-1–5, FR-28, FR-51 |
| **Timeline** | Time scrubber (1 h, 6 h, 24 h, 7 d, 30 d) · stacked energy-by-app chart (top 8 plus Other) · incident pins · gaps for sleep and agent-off · selecting a time shows the apps at that moment · selecting an incident shows its frozen culprits, facts and explanation | FR-6–14, FR-52 |
| **Reports** | Overnight, Since unplugged, Update impact, Daemons, Rosetta readiness, Memory creep · each report shows its window, its data coverage and its labels | FR-23–28, FR-30 |
| **Local AI** | Detected runtimes, loaded models, memory fit, tokens/s, J/token, GPU/ANE share | FR-19, FR-20 |
| **Sources** | Each source with its state, last update, validated chip and OS, and details · helper state with install, repair and uninstall · Macroscope's self-cost · the capability matrix | FR-35, FR-44, FR-48 |

### 8.3 Widgets and Controls (FR-53)
- **Small widget:** status (calm, busy or hot) plus the top culprit with its label.
- **Medium widget:** a 1-hour package-power sparkline plus the top 3 culprits.
- **Control** (Control Center or the menu bar): "Record workload" toggle (starts or stops an app-level receipt, FR-21) and "Mark this moment".
- Widgets read a snapshot that the agent writes. A snapshot older than 15 minutes shows "Stale: recorder off".

### 8.4 Notifications (FR-38)
- Opt-in: all notifications are off by default, and onboarding offers a "recommended" set.
- Each notification has a title, one sentence with labeled numbers, and an "Open in Timeline" action.
- They follow the rate limiting, hysteresis, cooldown and quiet-hours rules in FR-38.

### 8.5 App Intents (Shortcuts and Spotlight) (FR-54)
- "What's using my battery?"
- "What's making my Mac hot?"
- "Start workload recording" / "Stop workload recording"
- "Mark this moment"
- "Show overnight report"

Each returns a spoken or text sentence plus structured output.

### 8.6 CLI `macroscope` (FR-55)
The full spec is in DESIGN.md §17. The command set:
- `now`, `top`, `stream`
- `incidents`, `incident <id>`, `mark`
- `report <name>`, `history`
- `watch -- <cmd>`, `diff`, `receipts`
- `sources`, `doctor`, `agent`
- `mcp`

The global flags are `--json`, `--no-agent` and `--color`.

### 8.7 MCP server (FR-16–18, FR-39)
- Started with `macroscope mcp` over stdio. It is read-only.
- The full tool schemas are in DESIGN.md §18.

---

## 9. Functional requirements

Format: **ID · title · release · milestone**, followed by the requirement and its acceptance criteria (AC). All ACs are testable. "Fixture" means a recorded or synthetic replay (DESIGN.md §25).

### 9.1 Engine and attribution

**FR-1 · Sampling cadence · 1.0 · M1**
The engine samples at adaptive cadences per power mode (table below). Sources that are expensive or slow to change run less often (DESIGN.md §9.2). While the main window is visible, the app may request a burst of 2–10 Hz, which ends within 2 s of the window hiding or the app disconnecting.

| Mode | Trigger | Core tick |
|---|---|---|
| AC | On AC power | 1 Hz |
| Battery, active | On battery, user active in the last 5 min | 0.5 Hz |
| Battery, idle | On battery, no input for 5 min or display asleep | 0.1 Hz |
| Low Power Mode | `ProcessInfo.isLowPowerModeEnabled` | 0.1 Hz |
| Incident capture | A detector is armed or open | 1 Hz |
| Window visible | App window in front | 2–10 Hz burst |
| Asleep | System sleep | no sampling at all |

- **AC-1.1:** A switch between modes takes effect at the next tick, within 1 s plus the tick period. Covered by a test using a fake clock and fake power events.
- **AC-1.2:** Energy totals over any window are identical (within 0.1%) whether sampled at 0.1 Hz or 1 Hz. Fixture test: the cumulative counters are replayed at both cadences.
- **AC-1.3:** A burst stops within 2 s of the client disconnecting.

**FR-2 · Per-app and per-process metrics · 1.0 · M1**
- **Per app (coalition), for every coalition on the system without root:**
  - CPU energy, GPU energy and ANE energy (Modeled)
  - CPU time, GPU time, ANE time (Measured)
  - instructions, cycles and IPC; P-core (top-tier) CPU time
  - disk bytes read and written; physical footprint; swap-ins (Measured)
  - energy billed to me and to others (Modeled)
  - network bytes in and out (Measured, summed from processes)
- **Per process:**
  - CPU time, CPU energy, top-tier energy share, IPC, footprint, disk bytes and ANE memory: Measured or Modeled for same-uid processes; `needs_helper` otherwise, unless the helper is installed.
  - GPU time per client: Measured, for all users.
  - GPU energy: Estimated by GPU-time share, or Modeled when it is the coalition's single GPU client.
  - ANE presence: Measured.
  - ANE energy: Modeled for a single client, otherwise Estimated by an equal split.
  - Network bytes: Measured, for all users.
- Exact source and label tables: DESIGN.md §10.
- **AC-2.1:** On the reference M5, every coalition visible through `proc_listallpids` has CPU, GPU and ANE energy values with label `modeled`. Today that is 498 out of 498.
- **AC-2.2:** A Vision ANE workload (Tools/workloads/ane-burn) shows ANE energy above 0.5 W in the coalition of the terminal that launched it, and 0.000 W in that coalition within 5 s of stopping.
- **AC-2.3:** Other-uid processes show `—` with `needs_helper` for CPU energy without the helper, and the app total still shows.

**FR-3 · Grouping into apps · 1.0 · M1**
- Processes are grouped by coalition. Each coalition is named by its leader (DESIGN.md §9.6):
  - the bundle display name and bundle ID if the leader is inside a `.app`;
  - else the executable name;
  - categorized as `user_app`, `system` or `other_user`.
- App totals come first; processes are a drill-down.
- **AC-3.1:** On the reference M5, Safari, Xcode and Terminal each appear as one app row containing their helper processes (WebContent, swift-frontend, and so on).
- **AC-3.2:** The same app relaunched gets the same AppKey, so its history is continuous.

**FR-4 · Labels on everything · 1.0 · M1**
- Every value carries `confidence`, `method`, `source` and `scope`.
- Unavailable values carry a `reason` from §7.2.
- The type system makes an unlabeled value impossible to construct (DESIGN.md §6.2).
- **AC-4.1:** The schema test (DESIGN.md §25.5) passes for every JSON output of every CLI command and MCP tool.
- **AC-4.2:** A UI audit (screenshot review checklist, M6) finds 0 unlabeled numbers.

**FR-5 · Process identity and short-lived processes · 1.0 · M1**
- Processes are keyed by `(pid, start_time)`.
- Tasks that exited between samples are still counted at the app level, because coalition counters include exited tasks.
- A coalition whose members have all exited is read for 60 s more to capture its final delta (DESIGN.md §9.5).
- **AC-5.1:** Running `for i in $(seq 200); do /usr/bin/true; done` in Terminal moves Terminal's coalition `tasks_exited` by at least 200 and its CPU time by the expected amount.
- **AC-5.2:** A reused PID with a new start time never inherits the old process's history (unit test).

**FR-36 · Plausibility guards · 1.0 · M1**
- A value outside the physical bounds for this chip class (DESIGN.md §10.7) is replaced by `unavailable(implausible)`, and a diagnostic is written to source health.
- A negative delta (counter reset) gives `unavailable(counter_reset)` for that interval.
- **AC-36.1:** An injected value of 1 kW package power is never displayed; Sources shows the diagnostic.

**FR-44 · Source health · 1.0 · M1**
- Every source reports `live`, `stale(since)`, `gated(reason)`, `denied(count)` or `unavailable(reason)`.
- Stale detection is mandatory: a counter that is present but frozen while related counters move. This is how the macOS 27 Energy Model gating shows up.
- **AC-44.1:** On a fixture where IOReport Energy Model counters stop changing while coalition energy grows, the CPU rail becomes `gated(energy_model_gated)` within 10 s, and nothing displays 0 W.

**FR-47 · Coverage · 1.0 · M1**
- `coverage = Σ app energy / independent SoC energy`, shown as "94% attributed".
- Below 80%, it is shown as a warning, when at least 1 W is unattributed (spike S2: at idle, 70–75% from energy billed to no app is normal).
- When no *independent* SoC measurement exists (for example macOS 27 without the helper, where SoC energy *is* the coalition sum), coverage is shown as "n/a".
- **AC-47.1:** Coverage is never displayed as 100% when it is derived from the coalition sum.

### 9.2 Flight recorder

**FR-6 · Always-on recorder · 1.0 · M3**
- The agent is a LaunchAgent registered through `SMAppService` with the user's consent during onboarding.
- It records whether or not the app is open, and it starts at login.
- **AC-6.1:** Quit the app, wait 1 h, reopen it: the Timeline shows a continuous hour.

**FR-7 · Tiered retention · 1.0 · M3**
Retention is configurable in Settings. Tiers are *maximum* resolutions: battery-idle cadence makes the 1 s tier effectively 10 s.

| Tier | Default | Storage |
|---|---|---|
| 1 s | 2 hours | RAM only, lost on agent restart |
| 10 s | 48 hours | SQLite |
| 1 min | 30 days | SQLite |
| Daily app aggregates | 400 days | SQLite |
| Incidents, receipts | 1 year | SQLite |

- **AC-7.1:** After 31 simulated days (accelerated replay), no 1-minute frames older than 30 days remain, and the daily aggregates remain.

**FR-8 · Storage cap · 1.0 · M3**
- All storage is local SQLite.
- Default size cap: 500 MB. When the cap is reached, the oldest data in the finest tier is dropped first, then data is downsampled further. Incidents are never dropped before their retention period ends.
- **AC-8.1:** A projected 30-day database is at most 150 MB at default settings on the reference M5 (DESIGN.md §12.6 budget).

**FR-9 · Mark this moment · 1.0 · M3**
- The menu bar, the CLI (`macroscope mark [note]`) and App Intents create a `manual` incident spanning the last 60 s, with a culprit snapshot. MCP cannot mark, because it is read-only (FR-17).
- **AC-9.1:** `macroscope mark "fan noise"` returns an incident ID, and `macroscope incident <id>` shows the note and its culprits.

**FR-37 · Sleep, wake and restarts · 1.0 · M3**
- On system will-sleep, the agent flushes and checkpoints its cumulative counters, then stops all timers.
- On full wake, sampling resumes within 2 s, and the sleep interval is recorded as a gap of kind `asleep`.
- Energy that accumulated during dark wakes is attributed to the sleep interval (FR-23).
- An agent crash or restart causes a gap of kind `agent_off`.
- **AC-37.1:** A soak test of 50 sleep and wake cycles (owner-run, `pmset sleepnow` plus a scheduled wake) shows a resume time under 2 s every time, 0 crashes, and 0 frames with a negative or implausible delta.

### 9.3 Incidents and alerts

**FR-10 · Built-in detectors · 1.0 · M3**
The exact thresholds and algorithms are in DESIGN.md §13. The detector kinds are:

| Kind | Trigger (default) | Severity |
|---|---|---|
| `thermal` | Thermal pressure at moderate or above for 10 s | moderate → warn; heavy or above → high |
| `fan` | A fan above its 7-day P50 + 1000 RPM for 15 s (disabled with `no_hardware` on fanless Macs) | warn |
| `power_surge` | Package power above max(1.5 × 7-day P95, the chip-class floor) for 60 s | warn |
| `battery_drain` | On battery, discharge above max(1.5 × 7-day P75, 6 W) for 5 min | warn |
| `memory_pressure` | Kernel pressure level at warn or above for 30 s | warn; critical → high |
| `swap_storm` | Swap used grows by 1 GB or more within 10 min | warn |
| `gpu_saturation` | GPU device utilization at or above 90% for 60 s | info |
| `ane_sustained` | ANE energy rate (sum over coalitions) at or above 1.0 W for 60 s | info |
| `dominant_app` | One app holds 60% or more of attributed energy and at least 5 W, for 120 s | info |
| `memory_creep` | FR-26 | warn |
| `manual` | FR-9 | info |

- **AC-10.1:** Each detector has fixture tests for: fires, does not fire just below threshold, hysteresis does not flap, and closes.

**FR-11 · Incident record · 1.0 · M3**
Each incident stores:
- ID (ULID), kind, severity, start, end (null while open), peak value and trigger value, each labeled;
- **culprit snapshot:** the top 5 apps, and the top 3 processes within each, by the triggering metric, computed over [start − 60 s, start + 30 s] *at that time*, with labels and shares;
- a context snapshot: power source, thermal state, memory pressure, battery %, OS build and agent cadence;
- the fact sheet (FR-13), generated on close.

It is persisted when it opens (crash-safe) and updated when it closes.
- **AC-11.1:** Culprits shown a week later are byte-identical to those computed at the time.

**FR-12 · Deterministic detection · 1.0 · M3**
- No ML in detection. Detectors are pure functions of the frame window and the baselines.
- **AC-12.1:** Replaying the same fixture twice gives the same incidents.

**FR-38 · Alert rules · 1.0 · M3**
- Per kind: enabled (default off), threshold override, minimum sustained duration, and cooldown (default 30 min).
- Global settings: quiet hours (default off) and "don't alert while on a call or presenting" (default on), using `CGDisplayIsCaptured` and the screen-sharing state where available.
- The same kind and the same top culprit never notify twice within the cooldown.
- **AC-38.1:** A fixture with a condition toggling every 5 s for an hour produces at most 2 notifications.

**FR-26 · Memory creep detector · 1.0 · M3**
- Per app, evaluated hourly on the 1-minute tier:
  - footprint of at least 1 GB;
  - Theil–Sen slope of at least 50 MB/h over a window of at least 6 h;
  - at least 70% of the hourly deltas positive.
- When all three hold, it opens a `memory_creep` incident naming the app, its slope, and its current and starting footprint.
- **AC-26.1:** A synthetic 8 h fixture with WindowServer growing 120 MB/h fires. A sawtooth pattern that is flat on average does not.

### 9.4 Explanations

**FR-13 · Fact sheets · 1.0 · M4**
- Explanations are built from a **fact sheet**: a compact JSON list of facts, each with an ID, text, value, unit and label (DESIGN.md §15.1). It is capped at about 1,500 tokens.
- The narrator must cite fact IDs. Any number in the output that does not match a cited fact (after rounding rules) causes the narration to be rejected, and the template is used instead.
- **AC-13.1:** Over the 100-incident eval set, 0 accepted narrations contain an unmatched number.

**FR-14 · Narrator selection · 1.0 · M4**
- Use Apple Foundation Models (`SystemLanguageModel.default`) when it is available. Otherwise use the deterministic template.
- The UI shows which one produced the text ("Written by on-device model", or "Template").
- **AC-14.1:** With Apple Intelligence disabled (the state of the reference M5 today), every incident still has a template explanation.

**FR-15 · Local only · 1.0 · M4**
- No cloud model. The prompt and fact sheet never leave the device.

### 9.5 Agent access (MCP)

**FR-16 · MCP server · 1.0 · M4**
- `macroscope mcp` is a stdio JSON-RPC MCP server.
- It negotiates the protocol version: it supports the versions listed in DESIGN.md §18.1, and must include the newest stable version as of the implementation date.
- Tools, with full schemas in DESIGN.md §18.3:
  - `now`, `top_culprits`, `incidents`, `incident`, `explain`, `process_history`, `app_history`
  - `report`, `sources`
  - `watch_start`, `watch_stop`, `receipt`
  - `session_cost`, `orphans`, `headroom`
- **AC-16.1:** The MCP Inspector lists all tools and every tool call succeeds against a running agent.
- **AC-16.2:** In an owner-run session, Claude Code answers "why was my Mac hot at <T>?" correctly using only MCP.

**FR-17 · Read-only MCP · 1.0 · M4**
- No MCP tool changes system state or settings, or kills or signals anything.
- `watch_start` and `watch_stop` only start and stop *observation* of an existing process tree or app; they never launch anything.

**FR-18 · Agent-friendly results · 1.0 · M4**
- Every tool result has a plain-text `summary` of at most 600 characters, with labeled numbers, plus `structuredContent` that follows the export contract.

**FR-39 · Agent lens · 1.0 · M4**
- `session_cost(root_pid | app)` returns the energy, CPU time and process count of a process tree or coalition since it started, or within a window.
- `orphans()` lists processes reparented to launchd (ppid 1) that consume CPU (≥ 5% averaged over 60 s) and whose original parent session has ended, using the command-name heuristics in DESIGN.md §18.4.
- `headroom()` returns thermal headroom (pressure level and trend), battery headroom (%, on AC or not, estimated minutes at the current drain), memory headroom (free plus reclaimable against pressure, swap), and a verdict (`ok`, `caution` or `avoid`) with reasons.
- **AC-39.1:** With a fixture showing heavy thermal pressure, `headroom()` returns `avoid`.

### 9.6 Local AI

**FR-19 · Runtime detection · 1.0 · M5**
- Detect these runtimes by process signature (DESIGN.md §19.1): Ollama, LM Studio, llama.cpp (`llama-server`, `llama-cli`), MLX (`mlx_lm`, `mlx_vlm` in argv) and vLLM-metal.
- Optional loopback probes (off by default; Settings → Privacy) query Ollama (`/api/ps`), LM Studio (`/api/v0/models`) and llama.cpp server (`/props`, `/metrics`) on 127.0.0.1 only.
- **AC-19.1:** With probes off, Macroscope makes zero network connections (verified with `nettop` filtered to the agent's PID).

**FR-20 · Local-AI metrics · 1.0 · M5**
- Loaded models with their size in memory, compared with unified memory and `iogpu.wired_limit_mb`.
- The runtime coalition's GPU and ANE energy share.
- Tokens/s **only where the runtime reports it** (llama.cpp `/metrics` when started with `--metrics`); otherwise `unavailable(runtime_does_not_report)`.
- J/token = Δ runtime-coalition energy / Δ tokens predicted (Estimated), only where tokens are reported.
- **AC-20.1:** For llama-server started with `--metrics` and running a generation, tokens/s is within 5% of the server's own log.

### 9.7 Workload receipts

**FR-21 · `watch` receipts · 1.0 · M5**
`macroscope watch [--label L] [--json] [--out F] -- <cmd> [args…]` runs the command (inheriting stdio) and then prints a receipt. The receipt contains:
- wall time (Measured);
- CPU time of the whole tree, including reaped children (Measured, from `wait4`);
- energy: the strategy chosen by spike S6 (DESIGN.md §20). It is Modeled if the command runs in its own coalition, otherwise Estimated with a `lower_bound: true` flag and a note about exited children;
- peak footprint, disk and network bytes, descendant count, a top-5 descendant tree, and incidents that overlapped the run.

The exit code equals the child's exit code, or 128 + the signal number. Receipts are stored (1 year) and can be listed (`macroscope receipts`).
- **AC-21.1:** For `cargo build` of a fixed project, CPU time is within 2% of `/usr/bin/time -l`, and wall time is within 50 ms.

**FR-22 · Receipt diff · 1.0 · M5**
- `macroscope diff <A> <B>`, where A and B are receipt IDs or JSON files, compares every metric with absolute and percentage deltas and labels.
- The result is never more confident than its weaker input.

### 9.8 Named reports

**FR-23 · Overnight / sleep report · 1.0 · M3** (spike S11 decides the per-app split)
- For the most recent sleep session longer than 1 h (or a chosen one), the report shows:
  - sleep and wake times;
  - wake and dark-wake events with reasons, from `pmset -g log`;
  - the processes that requested wakes;
  - sleep blockers, meaning assertions by process at sleep time and those that delayed sleep;
  - battery lost (Measured: % and mWh);
  - energy attributed to apps during the interval (Modeled, from counter deltas across sleep).
- A sentence summarizes it: "X% of the battery drop is explained by app activity during dark wakes; the rest is baseline standby power."
- If S11 fails, the report omits the per-app split and says why.
- **AC-23.1:** Wake counts and reasons match a manual reading of `pmset -g log` for 3 recorded nights.

**FR-24 · Since-unplugged report · 1.0 · M3**
- From the last AC-to-battery transition (or a chosen one) until now or until the next plug-in, the report shows per-app energy share (Modeled) and battery used in % and Wh (Measured).
- Rows: apps holding at least 1% of the share; the rest are grouped as Other.
- **AC-24.1:** The per-app shares sum to 100% of the attributed energy, and the attributed energy is shown next to the battery energy used.

**FR-25 · Update impact report · 1.0 · M3**
- When the OS build changes (`kern.osversion`), the agent records an `os_update` event. 72 hours of **active time** later (time awake, not idle), it produces a report comparing each app's energy per active hour, wakes caused, average footprint and presence, across the 7 days before and the 72 hours after.
- It flags new apps and daemons.
- It requires at least 24 active hours of data from before the update; otherwise `insufficient_data`.
- A notification is offered if alerts are on.
- **AC-25.1:** A synthetic fixture with an injected 3× increase in one daemon after a build change lists that daemon first.

**FR-27 · System daemon cards · 1.0 · M3.5**
- A curated knowledge base (JSON files in the source tree, open to outside contributions after 1.0) of at least 30 macOS daemons. Each card contains:
  - what the daemon does and what triggers it;
  - what "normal" looks like;
  - "stuck" heuristics;
  - links.
- Each card is combined with this Mac's measured 7-day baseline into a verdict: `normal`, `elevated` or `possibly_stuck` (Inferred). **No ETAs.**
- **AC-27.1:** For `mds_stores`, the card shows its current energy rate (Modeled), the 7-day P50 and P95 for this Mac, and a verdict with its basis.

**FR-28 · "Done on your behalf" · 1.0 · M3.5**
- Per app:
  - its own energy (CPU + GPU + ANE, Modeled);
  - energy that other processes did for it (`energy_billed_to_me` + `gpu_energy_nj_billed_to_me`, Modeled: kernel voucher accounting);
  - for daemons, energy done for others.
- Timing correlation names daemons whose energy rate spiked at least 3× above their P95 within 30 s of an app launching: "Likely triggered by <app> launch" (Inferred).
- **AC-28.1:** Spike S10's controlled trigger moves the right app's billed-to-me counter, or the feature ships as "work done for others" only (DESIGN.md §14.5).

**FR-30 · Rosetta readiness · 1.0 · M3.5**
- Every process seen with `P_TRANSLATED` is recorded, with its path, its parent app, and when it was first and last seen.
- The report lists them for the last 90 days, grouped by app: "These will stop working when Rosetta is removed."
- **AC-30.1:** Launching an x86_64-only binary under Rosetta adds it to the report within 10 s.

**FR-29 · Apple Intelligence cost · 1.1** A virtual app that sums the coalitions of the known AI daemons listed in the knowledge base.
**FR-31 · Disk wear · 1.x** Per-app bytes written, trended against the NVMe SMART "data units written".
**FR-32 · Container and VM energy · 1.x** VM coalition energy split by cgroup CPU share, labeled Estimated.
**FR-33 · Throttling indicator · 1.1** Thermal pressure plus frequency residency compared with the maximum.
**FR-34 · Core-tier breakdown · 1.x** Per-app CPU-time share by perf level.

### 9.9 Trust

**FR-35 · Self-cost · 1.0 · M2**
- The agent's own energy rate (Modeled, from its own coalition), CPU %, RSS and disk bytes written today and over the last 30 days are shown in the popover footer and on the Sources tab.
- They are logged hourly.
- **AC-35.1:** The value shown matches `macroscope-probe bench` within 10%.

### 9.10 Helper (privileged, opt-in)

**FR-48 · Privileged helper · 1.0 · M5**
- An opt-in LaunchDaemon (`SMAppService.daemon`) that runs as root and exposes exactly three read-only XPC methods (DESIGN.md §21):
  - `rusage(pids)`
  - `railPower()` (only if spike S4 passes)
  - `version()`
- Install, repair and uninstall happen from Settings → Helper and Sources.
- With the helper, other-uid processes get Measured or Modeled per-process values.
- **AC-48.1:** With the helper installed, process-level coverage of CPU energy inside the WindowServer coalition reaches 100%.
- **AC-48.2:** The helper rejects connections from any binary not signed by our team (test with an ad-hoc-signed client).

### 9.11 App, settings and lifecycle

**FR-49 · Onboarding · 1.0 · M2**
On first launch, five steps, each skippable except step 1:
1. Welcome, and what Macroscope does.
2. Enable the background recorder (register the agent; handle `requiresApproval` by opening System Settings).
3. Recommended alerts (notification permission).
4. Optional helper (deferred to Settings if skipped).
5. Optional local-AI probes.
- **AC-49.1:** Every step works and is reversible from Settings.

**FR-50 · Menu bar · 1.0 · M2:** see §8.1.
- **AC-50.1:** The popover opens in under 150 ms (p95) with the agent running.
- **AC-50.2:** A hallway test (n ≥ 5) answers "what's busy and why?" in under 10 s.

**FR-51 · Now tab · 1.0 · M2:** see §8.2.
- **AC-51.1:** At least 600 process rows scroll at 60 fps on the M5 at 4 Hz burst.

**FR-52 · Timeline tab · 1.0 · M3:** see §8.2.
- **AC-52.1:** Scrubbing 30 days renders each zoom level in under 300 ms.

**FR-53 · Widgets and Controls · 1.0 · M6:** see §8.3.

**FR-54 · App Intents · 1.0 · M6:** see §8.5.

**FR-55 · CLI · 1.0 · M1 (in-process), M2 (via agent):** see DESIGN.md §17.
- **AC-55.1:** `macroscope now --json | jq .` works with no agent installed. Commands that need history exit with code 3 and a clear message when there is no agent.

**FR-56 · Settings · 1.0 · M2–M5**
Settings → General, Recording, Alerts, Privacy, Helper, Advanced. All of them are listed in DESIGN.md §22.6 with defaults.

**FR-57 · Data management · 1.0 · M3**
- Settings → Privacy:
  - "Export history" (SQLite copy plus a JSON summary);
  - "Delete history" (all of it, or the last N days), with confirmation.
- CLI: `macroscope agent purge --confirm`.

**FR-58 · Uninstall · 1.0 · M6**
- "Remove background components" unregisters the agent and helper, and optionally deletes data.
- The Homebrew cask `zap` removes all of Macroscope's paths.
- **AC-58.1:** After uninstall plus zap, `launchctl print gui/$UID` and `launchctl print system` show no Macroscope services, and no Macroscope files remain.

**FR-59 · Stream API · 1.0 · M1**
- `macroscope stream --json` emits versioned NDJSON (`"schema":"macroscope.v1"`). This is the **public, stable** integration API, used for the TUI, exporters and third parties.
- Breaking changes require `macroscope.v2` and a 1-release overlap.

**FR-60 · TUI `macroscope top` · 1.1** An interactive view when stdout is a TTY. In 1.0, `top` prints a ranked table once. Scripts must use `--json` or `--once`, both of which stay non-interactive forever.

---

## 10. Non-functional requirements

| ID | Requirement | Acceptance (how measured) |
|---|---|---|
| **NFR-1 Overhead** | Agent average power ≤ 3 mW on AC and ≤ 1 mW on battery (each power mode's cadence). RSS ≤ 40 MB. Disk writes ≤ 20 MB/day. It never wakes the Mac, and holds no power assertions. The window may cost more, but only while it is visible. | `macroscope-probe bench` (DESIGN.md §25.6) on M1 and M5, 1 h per mode; regression gate run locally by `scripts/hw.sh --bench` on the reference M5 at each milestone exit. `pmset -g assertions` shows nothing from Macroscope. Write bytes come from the agent's own coalition `byteswritten` |
| **NFR-2 Privacy** | No network except opt-in loopback probes. No telemetry. Process names and arguments stay on the device. MCP is stdio only | `nettop` audit; code review rule; a grep in the local gate (`scripts/check-invariants.sh`) for `URLSession` outside `MacroscopeLocalAI` |
| **NFR-3 Privilege** | Everything works without root. The helper is opt-in, read-only, three methods, uninstallable | Threat model review; the helper XPC test suite |
| **NFR-4 Platform** | macOS 26.0 or later, Apple Silicon only (M1 through M6 families, every tier configuration). macOS 27 is first-class. Each source degrades on its own | Capability matrix (spike S1) on at least M1 and M5 for macOS 26 and 27 |
| **NFR-5 Distribution** | Developer ID signed, hardened runtime, notarized. Homebrew cask. Sparkle 2 updates with EdDSA-signed appcast. Not the Mac App Store | Release checklist (DESIGN.md §24) |
| **NFR-6 Accessibility** | VoiceOver labels on every chart and badge, full keyboard navigation, labels by text not colour alone, Dynamic Type honored where macOS supports it | Accessibility Inspector audit (M6) |
| **NFR-7 Honesty** | No number without its label, on any surface | Schema test plus UI audit (AC-4.1, AC-4.2) |
| **NFR-8 Reliability** | The agent runs 30 days without a restart. It survives sleep and wake (FR-37). After a crash, launchd restarts it within 10 s. A corrupt database is moved aside and recreated, with a visible notice | Soak test; fault injection test (truncate the database) |
| **NFR-9 Performance** | Popover under 150 ms p95. Now tab at 60 fps with 600 rows. Timeline zoom under 300 ms. `macroscope now` under 1.5 s cold (in-process, including the 1 s warm-up sample) and under 200 ms via the agent | Benchmarks run locally (`scripts/hw.sh --bench` and UI checks) at each milestone exit |
| **NFR-10 Compatibility** | Stream and JSON schema `macroscope.v1` are stable across 1.x. Database migrations are forward-only and automatic. The agent, app, CLI and helper negotiate protocol versions and degrade gracefully when they differ by one minor version | Migration tests; IPC version-skew tests |
| **NFR-11 Security** | All XPC listeners enforce a peer code-signing requirement (same team). No helper exec of caller-controlled input. Hardened runtime with no `disable-library-validation` | Threat model (DESIGN.md §26); negative tests |
| **NFR-12 Localization** | English only in 1.0. All strings go through `String(localized:)` so localization is possible later | Lint |

---

## 11. Milestones and release plan

The detailed tasks, ordering and dependencies are in [DESIGN.md Part III](DESIGN.md#part-iii--build-plan).

| Milestone | Scope | Exit criteria |
|---|---|---|
| **M0: Foundations and spikes** | Repo hygiene, Swift package skeleton, local gate scripts (`scripts/ci.sh`), C module, `macroscope-probe`, workload generators, fixture format, spikes S2, S3, S7, S5 (optional) and the S9 baseline on the M5. S1 runs whenever a macOS 27 Mac is available | Probe prints a capability matrix on the M5; spike reports written in `Docs/spikes/`; `scripts/ci.sh` passes |
| **M1: Engine and CLI** | Core types, all sources A–K, attribution, health, plausibility, engine and cadence, `now`, `top`, `stream`, `sources` (in-process) | AC-1.x to AC-5.x, AC-36.1, AC-44.1, AC-47.1, AC-55.1; the schema test passes; overhead measured |
| **M2: Agent, IPC, menu bar and Now** | XPC protocol, agent, Xcode project and bundle, app shell, menu bar, popover, Now, Sources, onboarding, self-cost, S9 final | AC-35.1, AC-49.1, AC-50.x, AC-51.1; NFR-1 met at all cadences |
| **M3: Recorder, incidents and reports** | Store, tiers, checkpoints, sleep and wake, baselines, detectors, alerts and notifications, Timeline, mark, reports FR-23–26, data management | AC-6.1 to AC-12.1, AC-23 to AC-26, AC-37.1, AC-38.1; culprit accuracy ≥ 95% on the synthetic suite; write budget met |
| **M3.5: Explaining the system** | Daemon knowledge base and cards, "done on your behalf" (S10), Rosetta readiness | AC-27.1, AC-28.1, AC-30.1; ≥ 30 cards |
| **M4: MCP and Explain** | Fact sheets, template, validator, Foundation Models narrator (S8), MCP server and all tools | AC-13.1, AC-14.1, AC-16.x, AC-39.1; 0 hallucinated numbers |
| **M5: Helper, local AI and receipts** | Threat model, helper, S4, Local AI, S6, `watch`, `diff` | AC-19 to AC-22, AC-48.x |
| **M6: 1.0 release** | Widgets, Controls, App Intents, signing and notarization, Sparkle, Homebrew cask, uninstall, documentation, release audits | All 1.0 ACs; NFR audit; public release |
| **1.1** | TUI (FR-60), FR-29, FR-33 | — |

**Critical path:** M0 → M1 → M2 → M3 → M4 → M6. M3.5 and M5 can run in parallel with M4 once M3 is done.

---

## 12. Success metrics

| Metric | Target | How measured |
|---|---|---|
| Time to answer "why is my Mac hot?" | < 10 s from the menu bar | Hallway test, n ≥ 5 (M2) |
| Culprit accuracy | ≥ 95% across the synthetic workload suite (CPU, GPU, ANE, disk, network, memory) | `HardwareTests/Accuracy` via `scripts/hw.sh --accuracy` on the reference M5 (M3) |
| App-level energy coverage | 100% of coalitions readable without root | Capability matrix |
| Process-level coverage with the helper | ≥ 99% of attributed CPU energy | Sources view (M5) |
| Overhead | NFR-1 holds on M1 and M5 | Bench (every release) |
| Honesty | 0 unlabeled numbers; 0 hallucinated numbers | Schema test, UI audit, explanation eval |
| Reliability | 0 crashes in the 50-cycle sleep soak and a 7-day run | Soak test |

## 13. Risks

| Risk | Likelihood | Mitigation |
|---|---|---|
| The coalition SPI struct changes in a macOS update | Medium | Size-checked reads (`sz` argument); a per-OS layout table; validation against known workloads (S1); per-field fallback to Unavailable |
| macOS 27 Energy Model gating (no CPU, ANE or DRAM rails) | Known | Attribution never depends on IOReport. Package power order: GPU Energy (live), helper `powermetrics` (S4), coalition sum (coverage n/a) |
| A private API breaks without warning | Medium | Source health, stale detection, capability matrix, fixture tests, fail closed |
| Competitors ship similar features | High | Compete on history, incidents, completeness (all users), ANE and GPU energy, MCP depth, honesty |
| Foundation Models limits (context, safety filter, availability) | Medium | Compact fact sheets; template fallback; never depend on the model |
| The helper erodes trust | Medium | Opt-in, three methods, open source, threat model, one-click uninstall |
| `SMAppService` and Background Task Management staleness after updates | Medium | Health-check on launch, automatic re-register, repair UI |
| macOS 27 testing may only be possible in a virtual machine, which cannot show real energy, GPU, ANE or power-rail data; and Apple Intelligence is off on the development Mac | Known | Owner decisions OD-3 and OD-6 (§14.2). A VM covers the S1 layout and API checks. The S1 energy checks and S4 wait for a physical macOS 27 Mac. Xcode 27.3 is installed and licensed (OD-4 done) |

## 14. Decisions

### 14.1 Former open questions, now resolved

| # | Question | Decision |
|---|---|---|
| Q1 | Fixed thresholds per chip class or learned per-Mac baselines? | **Both:** absolute floors per chip class, and per-Mac rolling 7-day percentiles. Until 24 h of data exists, floors only, with incidents marked "baseline learning" |
| Q2 | Shareable signed receipts? | Not in 1.0. Receipts are plain JSON following schema `macroscope.v1`. Signing is 1.x |
| Q3 | vLLM-metal first-class? | Detected by process signature only; no API probe in 1.0 |
| Q4 | TUI at 1.0? | No; 1.1 (FR-60) |
| Q5 | Who maintains the daemon knowledge base? | Curated in the repo as JSON (one file per daemon), schema-validated by the local gate (`scripts/check-kb.sh`), seeded with 30 cards by the maintainer, and open to outside contributions after 1.0 |
| Q6 | Reddit research pass? | Optional owner task before M2; not blocking |
| Q7 | Does MCP get "mark"? | No. MCP stays strictly read-only (FR-17) |
| Q8 | Who posts notifications when the app is closed? | The agent, which is packaged as a background-only helper app bundle (DESIGN.md D-11) |

### 14.2 Owner decisions (defaults applied; the owner may override)
Owner decisions are listed in [DESIGN.md §1.3](DESIGN.md). In short:
- OD-1: retire the Rust scaffold (archive it as a tarball in `Docs/archive/`, then delete it).
- OD-2: bundle ID prefix and Apple Team ID.
- OD-3: a macOS 27 test environment (not available yet). A macOS 27 VM is enough for the layout checks but not for energy data or S4, which need a physical Mac on macOS 27.
- OD-4: done. Xcode 27.3 is installed and licensed.
- OD-5: MIT license.
- OD-6: enable Apple Intelligence on a test Mac.
- OD-7: local-only verification (`scripts/ci.sh` and `scripts/hw.sh`); no hosted CI and no version control.
- OD-8: appcast and download hosting (undecided; needed only for public releases at M6).

---

## 15. Traceability

| FR | Milestone | Main design section | Main tasks (DESIGN.md Part III) |
|---|---|---|---|
| FR-1 | M1 | §9.2 | T1.13 |
| FR-2, FR-4 | M1 | §6, §7, §10 | T1.1–T1.10 |
| FR-3 | M1 | §9.6 | T1.14 |
| FR-5 | M1 | §9.5 | T1.4, T1.10 |
| FR-6–8 | M3 | §12 | T3.1–T3.3 |
| FR-9 | M3 | §13.4 | T3.8 |
| FR-10–12, FR-26 | M3 | §13 | T3.4, T3.5, T3.12 |
| FR-13–15 | M4 | §15 | T4.1–T4.4, T4.7 |
| FR-16–18, FR-39 | M4 | §18 | T4.5, T4.6 |
| FR-19–20 | M5 | §19 | T5.5 |
| FR-21–22 | M5 | §20 | T5.6, T5.7 |
| FR-23–25 | M3 | §14 | T3.9–T3.11, T3.13 |
| FR-27, FR-28, FR-30 | M3.5 | §14 | T35.1–T35.4 |
| FR-35 | M2 | §9.8 | T2.2 |
| FR-36, FR-44, FR-47 | M1 | §10.7, §11, §10.5 | T1.11, T1.12, T1.10 |
| FR-37 | M3 | §9.7, §12.5 | T3.3 |
| FR-38 | M3 | §13.5 | T3.6 |
| FR-48 | M5 | §21 | T5.1–T5.4 |
| FR-49–52, FR-56 | M2–M3 | §22 | T2.5–T2.10, T3.7 |
| FR-53–54 | M6 | §23 | T6.1, T6.2 |
| FR-55, FR-59 | M1–M2 | §17, §16.6 | T1.15, T1.16, T2.3 |
| FR-57–58 | M3, M6 | §12.8, §24.7 | T3.16, T6.5 |
