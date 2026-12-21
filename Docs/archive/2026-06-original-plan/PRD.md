# Macroscope — Product Requirements Document (PRD)

> Status: Draft (v0.1)
> Last updated: 2026-06-08
> Companion docs: [ARCHITECTURE.md](ARCHITECTURE.md), [METRICS_MODEL.md](METRICS_MODEL.md)

---

## 1. Summary

**Macroscope** is a local-first, Rust-native system resource monitor for Apple
Silicon Macs. It continues the lineage `top` → `mactop` → Macroscope: a fast,
beautiful terminal monitor whose differentiator is **honest workload
attribution** — helping a user understand *why* their system is using what
resources, where.

- **Tagline:** *A Rust-native observability cockpit for Apple Silicon.*
- **Alt tagline:** *See what your Mac is really doing.*
- **Command:** `macroscope` (alias `mscope`).

It is **not** a SaaS product, not a cloud agent, not a platform. It is a
local tool that elevates system resource monitoring.

---

## 2. Audience

Local **power users**, **software engineers**, and the **local-AI community**
running intensive workloads (builds, containers, local LLMs) on Apple Silicon
who want to understand resource usage at a glance — and occasionally dig into
*which process caused that spike*.

Not targeted: enterprise fleet monitoring, remote observability, non-Apple
hardware.

---

## 3. Problem & motivation

- `top` is universal but generic and not Apple-Silicon-aware.
- `mactop` is excellent and active (Go) — rich Apple Silicon metrics — but
  requires sudo and does not attribute power/energy to processes.
- `macmon` (Rust) proves demand for sudoless Apple Silicon monitoring, but its
  power numbers are **SoC-wide only** — no per-process attribution.

**Gap:** no tool combines (a) sudoless Apple Silicon metrics, (b) a beautiful
TUI, and (c) **honest per-process attribution** that says *why* the system is
busy — clearly distinguishing measured vs modeled vs estimated vs inferred.

---

## 4. Vision & differentiation

> Macroscope is better than mactop because it lets you understand **why** your
> system is using what resources, where.

The wedge is **attribution with honesty labels** (see
[METRICS_MODEL.md](METRICS_MODEL.md)):

- **Measured** — CPU, memory, disk per process.
- **Modeled** — per-process energy via Apple's own `ri_billed_energy` (the
  "Energy Impact" number, no sudo).
- **Estimated** — SoC watts proportioned by CPU/GPU residency (fallback, marked).
- **Inferred owner** — global ANE/GPU power + the *likely* responsible process.

The non-negotiable promise: **we never present a modeled/inferred value as a
measured fact.**

The only Rust claim: *safer FFI boundary around unsafe macOS APIs + zero-GC
predictable sampling.* No "more concurrency / less resources" headline.

---

## 5. Goals (v0.1)

1. Sudoless, real-time Apple Silicon system metrics in a beautiful TUI.
2. Per-process table with **measured** CPU / memory / disk.
3. Per-process **energy headline** (Modeled via `ri_billed_energy`), gated on
   the v0.1 spike; Estimated fallback if the spike fails.
4. Global SoC gauges: CPU clusters, GPU, ANE, DRAM power/usage, temps.
5. **Inferred-owner** labeling for ANE/GPU power (names the likely process).
6. Headless `json` / `ndjson` output carrying honesty labels.
7. Read-only and safe: no fan control, no network, no sudo, `unsafe` isolated.

---

## 6. Non-goals (v0.1)

- ❌ Internationalization (i18n) — explicitly dropped.
- ❌ Fan control / any SMC writes — out of scope, possibly forever (safety/brand).
- ❌ Per-process **network** attribution — deferred to v0.2 (no clean sudoless API).
- ❌ Session recording / replay / diff (sqlite) — v0.2.
- ❌ `watch -- cmd` workload wrapper — v0.2.
- ❌ Prometheus / OpenTelemetry exporters — v0.2+ (leans toward platform identity).
- ❌ Macroscope-owned menu bar / GUI companion — **not a Macroscope deliverable.**
  Macroscope is a first-class **terminal utility**. Ambient awareness is enabled
  for users to build themselves as **custom widgets** on top of the headless
  export stream (`json`/`ndjson`), not a UI Macroscope ships or maintains.
- ❌ Per-process real-time GPU **watts** — not exposed by the hardware to anyone.
- ❌ Per-process **ANE watts** as measured fact — impossible; inference only.

---

## 7. Functional requirements (v0.1)

### 7.1 CLI
- `macroscope` launches the TUI (default `top` view).
- Flags: `--interval <ms>` (default 1000), `--count <n>`, `--output <fmt>`
  (`tui` | `json` | `ndjson`).
- `macroscope --output json` / `ndjson` runs headless, emits labeled metrics.

### 7.2 TUI
- Global gauges: per-cluster CPU, GPU, ANE, DRAM power/usage; temperatures.
- Process table: sortable/filterable; columns for CPU%, memory, disk I/O, and
  **Energy Impact** (with confidence badge).
- Honesty badge/color on every non-measured value.
- Process search/filter; Vim-style navigation; help overlay.
- Historical in-memory sparkline (ring-buffer window).

### 7.3 Attribution
- Per-process measured CPU / memory / disk.
- Per-process modeled energy (headline) or estimated fallback.
- Inferred-owner annotation on global ANE/GPU power.
- Process identity keyed on `(pid, start_time)`.

### 7.4 Export
- `json` (snapshot) and `ndjson` (stream); each value carries
  `confidence`, `method`, and (where relevant) `likely_owner`.

---

## 8. Non-functional requirements

- **No-sudo** for all v0.1 functionality.
- **No network** access by default; none without explicit opt-in.
- **Minimal entitlements**; no code injection / SIP defeat.
- **`unsafe` isolated** to `macroscope-ffi` (see ARCHITECTURE.md).
- **Low overhead** — publish a *measured* idle CPU%/RSS figure; no unmeasured
  superiority claims.
- **Predictable sampling** — deterministic threaded sampler, no `tokio` in v0.1.
- macOS: support current + recent versions; Apple Silicon M1–M5 family.

---

## 9. Key risks & mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| `ri_billed_energy` absent/insane on some chips | Energy headline (the differentiator) weakened | **v0.1 spike gate**; Estimated fallback already in attribution engine — label swap only |
| Per-process GPU/ANE expectations | Users expect measured watts we can't provide | Honesty labels; documented in UI + METRICS_MODEL.md |
| IOReport is a private API | Could break across macOS updates | Isolate in FFI; degrade gracefully per-provider; same risk macmon accepts |
| Scope creep toward "platform" | Never ships | Strict v0.1 non-goals; exporters/recording deferred |
| Overhead claims unbacked | Credibility hit | Measure before claiming; no "lighter than mactop" until benchmarked |

---

## 10. Success criteria (v0.1)

1. Runs sudoless on M1–M5, shows live CPU/GPU/ANE/DRAM + temps.
2. Process table with measured CPU/mem/disk + an energy column.
3. Every non-measured value is visibly labeled; exports carry the label.
4. `json`/`ndjson` headless output works for scripting.
5. Measured idle overhead published; no unverified superiority claims.
6. A user can answer *"what's making my Mac hot/busy right now, and which
   process is the likely cause?"* in under 10 seconds.

---

## 11. Spike gate (must resolve early in v0.1)

- [ ] **Required:** validate `ri_billed_energy` / `ri_serviced_energy` across
      M1–M5. Pass → energy headline ships **Modeled**. Fail → headline ships
      **Estimated** (residency-proportioned).
- [ ] **Deferred (v0.2):** `task_power_info_v2.gpu_energy` for modeled
      per-process GPU energy.
- [ ] Validate all **Measured** values against `powermetrics`, Activity
      Monitor, `top`, `ps`, `vm_stat`.

---

## 12. Roadmap beyond v0.1

- **v0.2:** session recording/replay/diff (sqlite), `watch -- cmd` workload
  wrapper, per-process network attribution, GPU-energy spike, Prometheus
  exporter.
- **v0.3+:** OpenTelemetry, local web dashboard, AI-workload mode, "explain this
  spike." Ambient awareness (menu bar / desktop widgets) is left to **users**
  to build on the export stream — a stable, documented headless output is the
  supported extension point, not a Macroscope-owned GUI.

---

## 13. Open questions
- UI treatment (badge vs color vs footnote) per honesty label?
- Default sort column for the process table — energy or CPU?
- Minimum supported macOS version?
- Distribution: Homebrew formula + `cargo install` from day one?
