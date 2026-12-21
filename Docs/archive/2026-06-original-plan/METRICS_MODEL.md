# Macroscope — Metrics & Attribution Model

> Status: Draft (v0.1 design decisions)
> Last updated: 2026-06-08
> Scope: Apple Silicon (M1–M5 family), macOS. No-sudo by default.

This document is the source of truth for **what Macroscope measures, what it
estimates, and what it infers** — and how each value must be labeled in the UI
and in exports. It exists so these decisions stop living only in the original
brainstorm export.

The guiding rule:

> **Never present a modeled or inferred number as a measured fact.**
> Every value carries an honesty label: **Measured**, **Modeled**,
> **Estimated**, or **Inferred owner**.

---

## 1. Positioning recap (why this matters)

Macroscope is a local-first, Rust-native system monitor for Apple Silicon power
users, SWEs, and the local-AI community. Lineage: `top` → `mactop` → Macroscope.

The differentiator is **workload attribution** — answering *"why is my system
using what resources, where"* — layered on a beautiful TUI. That promise is only
credible if attribution is honest about its confidence. Hence this model.

Rust claim (the only one we make): *Rust gives a safer FFI boundary around
unsafe macOS APIs and zero-GC predictable sampling intervals.* We do **not**
claim "more concurrency / less resources" as a headline.

---

## 2. Honesty labels

| Label | Meaning | Example |
|---|---|---|
| **Measured** | Read directly from a hardware/kernel counter for that exact entity. | Per-process CPU time from `proc_pid_rusage`. |
| **Modeled** | Apple's own kernel attribution model; not a rail measurement but authoritative (same source Activity Monitor uses). | Per-process energy via `ri_billed_energy`. |
| **Estimated** | Macroscope-computed approximation (e.g. proportioning a global value). Must show the method. | SoC watts split by CPU/GPU residency share. |
| **Inferred owner** | We measured a global value and *name a likely responsible process* by correlation, not measurement. | ANE power rising + only `ollama` holds an ANE/CoreML handle. |

These labels must be visible (badge, color, footnote, or tooltip) anywhere the
value is shown, and must be carried as a field in all machine-readable exports.

---

## 3. The three meanings of "per-process power"

People conflate three very different things:

1. **Direct hardware measurement per process** — *does not exist for anyone.*
   Apple Silicon measures power at **rails/subsystems** (CPU cluster, GPU, ANE,
   DRAM), never per PID. Activity Monitor doesn't have this. `powermetrics`
   (even with sudo) doesn't have this. The silicon cannot attribute watts to a
   PID.

2. **Kernel-modeled per-process energy attribution** — *exists, no sudo.*
   XNU's performance controller (CLPC) maintains a per-task energy figure,
   exposed via `proc_pid_rusage()`. This is what Activity Monitor's "Energy
   Impact" is built on. **This is our primary per-process energy basis.**

3. **Naive proportioning** — *our fallback.* Split SoC IOReport watts across
   processes by CPU/GPU residency share. Transparent, crude, clearly labeled
   **Estimated**.

---

## 4. Per-process attribution tiers (v0.1)

| Metric | Per-process? | Source | Label | Sudo |
|---|---|---|---|---|
| CPU % / CPU time | ✅ real | `proc_pid_rusage`, `host_processor_info` | Measured | No |
| Memory / footprint | ✅ real | `proc_pid_rusage`, libproc | Measured | No |
| Disk I/O bytes | ✅ real | `proc_pid_rusage` (RUSAGE bytes) | Measured | No |
| **Energy (headline)** | ✅ modeled | `proc_pid_rusage` → `ri_billed_energy` / `ri_serviced_energy` (`rusage_info_v4`+) | **Modeled** ("Energy Impact, Apple-modeled") | No |
| Power (fallback) | ⚠️ estimate | SoC watts (IOReport) × CPU/GPU residency share | **Estimated — proportioned** | No |
| GPU (global) | ✅ global | IOReport (GPU power/residency) | Measured (SoC-level) | No |
| GPU (per-proc) | ⚠️ crude | IOAccelerator cumulative "GPU time" | Estimated | No |
| ANE (global) | ✅ global | IOReport (ANE power, often 0) | Measured (SoC-level) | No |
| **ANE (per-proc)** | ❌ none | name process holding ANE/CoreML handle | **Inferred owner** | No |
| Network (per-proc) | ⛔ v0.2 | no clean no-sudo public API | — (deferred) | — |

### Decisions locked
- **Energy headline = `ri_billed_energy`** (Modeled, "same number Activity
  Monitor trusts"). Residency-proportioning is **fallback only**, used when
  rusage energy is unavailable, and always labeled **Estimated**.
- **ANE per-process is inference-only.** We never print "ollama used X W of
  ANE" as fact. We print: *"ANE power rising (SoC-wide). Likely owner: ollama
  (PID 4823) — holds a live CoreML/ANE client."*
- **Network per-process slips to v0.2.** No clean sudoless public API; needs
  real effort.

---

## 5. ANE: why per-process is effectively impossible

- ANE energy is **not** broken out in the per-task billing model
  (`rusage_info` has no ANE field).
- No IOReport channel exposes ANE per PID — only a single SoC-wide energy value
  (commonly reported as `ane_power: 0.0`).
- Activity Monitor has **no ANE column at all**.
- **`ANECompilerService` is the wrong hook anyway:** it runs at CoreML model
  *compile/load* time, not during inference. It tells you "a model was
  compiled," not "this PID is drawing ANE power now."
- Hooking another process's execution path (interposition/injection) would
  require code injection / defeating SIP / invasive entitlements — a direct
  violation of Macroscope's no-sudo, minimal-entitlement, security-respecting
  posture. **Rejected.**

**Approach we take instead (Inferred owner):** measure ANE power globally
(real, IOReport), enumerate processes holding live ANE/CoreML client handles,
detect known AI binaries (ollama, lmstudio, llama.cpp, MLX, etc.), and name the
*likely* owner — explicitly labeled as inference, never measurement.

---

## 6. GPU: what's actually available

- **Global GPU power + residency:** IOReport. Real, no sudo. ✅
- **Per-process GPU "time":** IOAccelerator accounting exposes a *cumulative
  seconds* counter (this is what Activity Monitor's per-process "GPU Time"
  column shows). It is spiky and lifetime-cumulative — usable as a coarse
  **Estimated** signal, not real-time watts.
- **Per-process real-time GPU watts:** does not exist sudoless (or at all as a
  rail-per-PID measurement).

### Verify-on-hardware spike (not a promise)
`task_power_info_v2` *may* carry a per-task `gpu_energy` field. If it is
populated and non-zero on Apple Silicon, it would give us **Modeled** per-process
GPU energy (upgrade from the crude cumulative counter). Treat as a spike to
validate on real M-series hardware before relying on it.

---

## 7. What macmon does (and doesn't) — reference

macmon reads **SoC-wide** energy via the private **IOReport** API
(`IOReportCreateSamples` → `IOReportCreateSamplesDelta` → watts). Its output
(`cpu_power`, `gpu_power`, `ane_power`, `sys_power`, `ram_power`) is entirely
**chip-level**. There is **no PID anywhere** in macmon's power path — it has no
per-process attribution model to copy. Macroscope's attribution layer is net-new
work on top of the same IOReport primitives, plus `proc_pid_rusage` for the
per-process tier.

---

## 8. Process identity (prerequisite for honest attribution)

PIDs are reused. Attribution corrupts if keyed on PID alone. Stable identity:

- **Key:** `(pid, start_time)` (proc start timestamp from libproc).
- Carry alongside: executable path, and where available bundle ID / signing
  identity (for labeling and AI-workload detection).
- Short-lived processes (e.g. a `rustc` invocation) can appear and die between
  1 Hz samples. v0.1 accepts some miss rate; faster sampling / kernel event
  sources are a later enhancement, not a v0.1 promise.

---

## 9. Export contract

Every metric value in JSON/NDJSON exports carries:

```jsonc
{
  "metric": "process.energy",
  "value": 12.4,
  "unit": "J",
  "confidence": "modeled",        // measured | modeled | estimated | inferred
  "method": "proc_pid_rusage.ri_billed_energy",
  "entity": { "pid": 4823, "start_time": 1733650000, "name": "ollama" }
}
```

For **inferred owner** values, include the basis:

```jsonc
{
  "metric": "ane.power",
  "value": 3.1,
  "unit": "W",
  "confidence": "measured",       // the SoC-wide power is measured...
  "scope": "soc",
  "likely_owner": {               // ...but the owner is inferred
    "pid": 4823, "name": "ollama",
    "confidence": "inferred",
    "basis": "sole live CoreML/ANE client handle"
  }
}
```

---

## 10. Open items
- [ ] Spike: confirm `ri_billed_energy` / `ri_serviced_energy` availability and
      sanity vs Activity Monitor across M1–M5.
- [ ] Spike: check `task_power_info_v2.gpu_energy` populated on Apple Silicon.
- [ ] Validate all "Measured" values against `powermetrics` / Activity Monitor /
      `top` / `ps` / `vm_stat`.
- [ ] Define UI treatment (badge/color) for each honesty label.
- [ ] v0.2: per-process network attribution research.
