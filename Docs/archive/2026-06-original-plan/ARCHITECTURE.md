# Macroscope — Architecture

> Status: Draft (v0.1)
> Last updated: 2026-06-08
> Companion docs: [METRICS_MODEL.md](METRICS_MODEL.md), [PRD.md](PRD.md)

This document defines Macroscope's internal structure: crate boundaries, the
unsafe-FFI isolation strategy, the sampling runtime, and data flow. It exists to
keep the project honest about *where* unsafe code lives and *how* the
attribution model from [METRICS_MODEL.md](METRICS_MODEL.md) is implemented.

---

## 1. Architectural goals

1. **Isolate unsafe.** Every `unsafe` macOS interaction lives in one narrow,
   auditable layer. The rest of the codebase is safe Rust.
2. **Safe, typed telemetry model.** Providers emit typed metrics with an
   honesty label (Measured / Modeled / Estimated / Inferred) attached at the
   source — never bolted on later.
3. **Predictable sampling.** Zero-GC, deterministic intervals. A monitor must
   not perturb what it measures.
4. **UI-agnostic core.** The sampling/attribution core knows nothing about
   ratatui, terminals, or rendering. TUI and exporters are consumers.
5. **No-sudo, minimal entitlements.** No code injection, no SIP defeat, no
   network by default.

The only Rust marketing claim we make: *a safer FFI boundary around unsafe
macOS APIs and zero-GC predictable sampling intervals.* Not "more concurrency."

---

## 2. Crate layout (Cargo workspace)

```
macroscope/
├── Cargo.toml                  # workspace root
├── crates/
│   ├── macroscope-cli/         # binary entrypoint; clap; wires everything
│   ├── macroscope-core/        # metric model, sampling runtime, attribution
│   ├── macroscope-macos/       # SAFE typed wrappers over macOS data sources
│   ├── macroscope-ffi/         # the ONLY unsafe FFI; raw bindings
│   ├── macroscope-tui/         # ratatui views; read-only consumer of core
│   ├── macroscope-export/      # json / ndjson sinks (+ future prom/otlp)
│   ├── macroscope-storage/     # session recording (sqlite) — v0.2+
│   └── macroscope-workload/    # workload labeling + `watch -- cmd` — v0.2+
├── docs/
└── ...
```

### Dependency direction (must never invert)

```
cli ──▶ core ──▶ macos ──▶ ffi
 │        ▲
 ├──▶ tui ┘ (reads core's metric stream only)
 ├──▶ export ┘
 └──▶ storage / workload (v0.2+) ┘
```

- `core` depends on `macos`, never the reverse.
- `tui`, `export`, `storage`, `workload` depend on `core` and consume its
  typed metric stream. They must **not** reach into `macos` or `ffi`.
- `ffi` depends on nothing in-workspace. It is leaf.

---

## 3. The unsafe-FFI isolation strategy

This is the heart of the "Rust is safer here" claim.

### `macroscope-ffi` (unsafe, leaf, tiny)
- Raw `extern "C"` declarations and `#[repr(C)]` structs only:
  IOReport, IOKit/IOService, IOHID, SMC, `proc_pid_rusage`, `host_*`,
  `sysctl`, `task_*`.
- Every public fn is `unsafe` or wraps a single FFI call.
- **No business logic, no caching, no interpretation.** It is a thin,
  reviewable shim. Goal: the entire crate is small enough to audit in one sitting.
- Anti-goal: becoming a "junk drawer." Enforced by review rule — if a function
  does anything beyond crossing the FFI boundary, it belongs in `macos`.

### `macroscope-macos` (safe, typed)
- Converts raw FFI into safe typed values; owns all CoreFoundation lifetime
  handling (CFRelease via RAII/`Drop`), error typing, retries, and quirks
  (chip-specific parsing, macOS-version differences).
- Exposes **data sources**, not metrics: e.g. `IoReportSampler`,
  `RusageReader`, `SmcSensors`, `HidSensors`, `ProcessTable`.
- This is where "unsafe correctness" is proven once and reused safely.

### `macroscope-core` (safe, pure-ish)
- The **metric model** (samples, time series, entities), the **sampling
  runtime** (scheduler + ring buffers), and the **attribution engine** that
  applies the [METRICS_MODEL.md](METRICS_MODEL.md) tiers and honesty labels.
- Much of it is testable on non-macOS CI using fake data sources behind a
  `DataSource` trait, because `core` only sees the safe interface from `macos`.

---

## 4. Sampling runtime

```
┌──────────────────────────────────────────────┐
│                 CLI / TUI                      │
│            clap · ratatui · config             │
└───────────────────────┬──────────────────────┘
                        │ typed metric stream (read-only)
┌───────────────────────▼──────────────────────┐
│                Metrics Runtime  (core)         │
│   scheduler · sampler · ring buffers           │
│   attribution engine · honesty labeling        │
└───────────────────────┬──────────────────────┘
                        │ DataSource trait (safe)
┌───────────────────────▼──────────────────────┐
│              Data Sources  (macos)             │
│  IoReport · Rusage · Smc · Hid · ProcessTable  │
└───────────────────────┬──────────────────────┘
                        │ unsafe extern "C"
┌───────────────────────▼──────────────────────┐
│                  FFI  (ffi)                    │
│   IOReport · IOKit · IOHID · SMC · libproc     │
└──────────────────────────────────────────────┘
```

### Threading model — deterministic, not async-by-default
- A single **sampler thread** drives fixed-interval collection (default 1000ms,
  configurable). IOReport inherently needs a delta over a window, which fits a
  blocking-sample-then-sleep loop cleanly.
- Samples are pushed into per-metric **ring buffers** (fixed capacity → bounded
  memory, the historical "rewind" window).
- The TUI renders on its own cadence from the latest snapshot; it never blocks
  sampling.
- **`tokio` is not used in v0.1.** A threaded sampler is more predictable and
  lower-overhead for a ~1 Hz workload. Async is only revisited if/when a
  network exporter (v0.2+) justifies it, and even then only in `export`.

### Overhead budget (self-imposed, to be measured)
- Target: idle well under the cost of redraw + IOReport sampling; we publish a
  measured idle CPU% / RSS figure once benchmarked. We do **not** claim "lighter
  than mactop" until measured on the same machine.

---

## 5. Metric model (core types, sketch)

```rust
struct MetricPoint {
    metric: MetricId,        // e.g. Process(Energy), Soc(GpuPower)
    value: f64,
    unit: Unit,
    confidence: Confidence,  // Measured | Modeled | Estimated | InferredOwner
    method: &'static str,    // "proc_pid_rusage.ri_billed_energy"
    entity: Entity,          // Soc | Process { key: ProcKey }
    likely_owner: Option<OwnerHint>, // for InferredOwner (e.g. ANE)
    ts: Instant,
}

struct ProcKey { pid: i32, start_time: u64 } // PID alone is unsafe (reuse)
```

`Confidence` is non-optional. A `MetricPoint` cannot be constructed without
declaring how trustworthy it is. This is the type-level enforcement of the
honesty rule from [METRICS_MODEL.md](METRICS_MODEL.md).

---

## 6. Attribution engine (where the differentiator lives)

Implements the tiers from [METRICS_MODEL.md](METRICS_MODEL.md):

1. **Measured per-process:** CPU, memory, disk from `RusageReader` + process table.
2. **Modeled per-process energy (headline):** `ri_billed_energy` /
   `ri_serviced_energy`. **Gated on the v0.1 spike** (§7).
3. **Estimated fallback:** SoC watts (IOReport) × per-process CPU/GPU residency
   share, used only when modeled energy is unavailable. Always labeled Estimated.
4. **Inferred owner:** global ANE/GPU power + the process holding the relevant
   client handle / matching a known AI binary → named as *likely* owner.

Process identity is always `(pid, start_time)`. Short-lived processes may be
missed at 1 Hz in v0.1; accepted limitation.

---

## 7. v0.1 spike gate (de-risks the differentiator)

Before the TUI commits to a per-process **energy headline**:

- [ ] **REQUIRED for v0.1:** validate `ri_billed_energy` / `ri_serviced_energy`
      (`rusage_info_v4`+) are populated and sane across M1–M5. If they pass,
      the headline ships as **Modeled**. If they fail, the headline degrades to
      the **Estimated** residency-proportioned value — no architecture change,
      only a label/source swap in the attribution engine.
- [ ] **NOT v0.1 (defer to v0.2):** `task_power_info_v2.gpu_energy` — would
      upgrade per-process GPU from crude cumulative time to Modeled energy.

Because the fallback path is built into the attribution engine regardless, a
failed spike does not block release; it only changes which tier feeds the
headline.

---

## 8. Crate-by-crate v0.1 status

| Crate | v0.1 | Notes |
|---|---|---|
| `macroscope-ffi` | ✅ | IOReport, rusage, SMC/HID, process table bindings |
| `macroscope-macos` | ✅ | safe data sources + CF lifetime handling |
| `macroscope-core` | ✅ | model, sampler, ring buffers, attribution engine |
| `macroscope-cli` | ✅ | clap; `top` (default), basic flags |
| `macroscope-tui` | ✅ | ratatui dashboard, process table, global gauges |
| `macroscope-export` | ◑ | json + ndjson only |
| `macroscope-storage` | ✖ | v0.2 (sqlite recording) |
| `macroscope-workload` | ✖ | v0.2 (`watch -- cmd`, labeling) |

---

## 9. Key dependencies (v0.1)

- `clap` — CLI.
- `ratatui` + `crossterm` — TUI.
- `serde` / `serde_json` — metric serialization + exports.
- `core-foundation`, `libc`, `mach2`, `io-kit-sys`-style crates — FFI support.
- `thiserror` (library/typed errors) + `anyhow` (CLI ergonomics).
- `tracing` — internal diagnostics (off the hot path).
- **No** `tokio` in v0.1.
- `rusqlite` — deferred to `storage` (v0.2).

---

## 10. Non-negotiable invariants
- `unsafe` appears only in `macroscope-ffi`. Any `unsafe` elsewhere is a review
  failure (allow-list documented if ever unavoidable).
- No `MetricPoint` without a `Confidence`.
- No network calls in v0.1; none ever without explicit user opt-in.
- `tui` / `export` never depend on `macos` or `ffi`.
- Process identity is `(pid, start_time)`, never bare PID.
