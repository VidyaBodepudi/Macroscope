# Macroscope — Metrics & Attribution Model

> Status: **Re-plan draft (v2)**, 2026-12-01. Supersedes
> [archive/2026-06-original-plan/METRICS_MODEL.md](archive/2026-06-original-plan/METRICS_MODEL.md).
> Evidence base: XNU xnu-12377 (the macOS 26 line), source of macmon, Stats and mactop,
> and **probes run on an Apple M5 / macOS 26.7.3 as an ordinary user** (§7).
> No XNU source for macOS 27 has been published yet. Anything about macOS 27 is
> second-hand until spike S1 runs.

> **Background evidence, not normative.** The normative attribution rules, labels and source specs
> now live in [DESIGN.md](DESIGN.md) §6–§11 (v3, 2026-12-01). If this file and DESIGN.md disagree, DESIGN.md wins.

The guiding rule is unchanged:

> **Never present a modeled, estimated or inferred number as a measured fact,
> and never present a missing number as zero.**

---

## 1. Labels

| Label | Meaning | Example |
|---|---|---|
| **Measured** | A kernel or hardware counter for exactly this entity | Process CPU time; GPU time per client; bytes sent per process (nettop) |
| **Modeled** | The kernel's or Apple's own energy model for exactly this entity. Activity Monitor trusts the same figures | `ri_energy_nj`; coalition `gpu_energy_nj` and `ane_energy_nj` |
| **Estimated** | Macroscope's own apportioning. The method is always shown | One coalition's ANE energy split across its processes by ANE client presence |
| **Inferred** | A correlation, not a counter | "Likely owner: ollama, the only process holding an ANE client" |
| **Unavailable** | The source is missing, denied, gated or stale. Carries a `reason` | Rail power on macOS 27 without an entitled source: `reason: "energy_model_gated"` |

Each value also carries:
- `method`, for example `"coalition.ane_energy_nj"`.
- `source`, which links to that source's health record.
- `scope`: `process`, `app` (coalition) or `soc`.

## 2. Entities

- **Process:** identified by `(pid, start_time)`, with path, bundle ID, uid and responsible PID.
- **App:** a *resource coalition*. This is the kernel's own grouping, roughly an app or a launchd job, the same grouping Activity Monitor uses for "apps". Coalition counters **keep the usage of tasks that have exited**, so short-lived children such as `rustc` and `clang` still count even when no sample ever saw them.
- **SoC:** components (CPU clusters per perf level, GPU, ANE, DRAM, display and others).

**Do not assume two perf levels.** M5 Pro and Max have S and P cores; M6 has S, P and E.
Read `hw.nperflevels` and `hw.perflevelN.*`, and name clusters from those values.

## 3. Sources and what they give (no sudo unless stated)

| # | Source | Gives | Scope | Who it covers without sudo | Label | Verified |
|---|---|---|---|---|---|---|
| A | `proc_pid_rusage(RUSAGE_INFO_V6)` | CPU time (also P-core-only), `ri_energy_nj`, `ri_penergy_nj`, instructions and cycles (IPC), footprint, disk bytes, `ri_neural_footprint` (ANE **memory**) | process | **Same uid only.** 216 of 646 processes were denied on the test M5 | Measured / Modeled (energy) | ✅ M5/26.7 |
| B | **Coalition resource usage**: `proc_pidinfo(PROC_PIDCOALITIONINFO)` → `coalition_info_resource_usage()` (private SPI) | CPU energy, **GPU energy (nJ)**, GPU time, **ANE energy (nJ)**, ANE time, CPU and P-core instructions and cycles, disk bytes, footprint, swap-ins, energy billed to me or to others, tasks started and exited | app | **All users, root included** | Modeled | ✅ M5/26.7: Vision workload → 1.72 W ANE, 0 at idle |
| C | IORegistry `AGXDeviceUserClient` → `AppUsage[].accumulatedGPUTime` with `IOUserClientCreator` | GPU time (ns) per client PID | process | All users | Measured (time) | ✅ M5/26.7 |
| D | IORegistry ANE user clients (`H11ANEInDirectPathClient` with creator PID) | **Which processes hold an ANE client right now** | process | All users | Measured (presence) | ✅ M5/26.7. There are no per-client usage properties: on M5 the ANE is driven through exclaves |
| E | `nettop -P -L 1 -x` (shelled out to, as Stats does). A raw `com.apple.network.statistics` socket is a later option | Bytes and packets in and out per process | process | **All users, root daemons included** (`net.statistics_privcheck = 0`) | Measured | ✅ M5/26.7 |
| F | IOReport (`Energy Model`, `CPU Stats`, `GPU Stats`, `PMP`, `SoC Stats`, `AMC Stats`) | Rail energy (CPU per cluster, GPU, ANE, DRAM, display), residencies, frequencies | soc | macOS 26: yes. **macOS 27: `Energy Model` is frozen** for callers without `com.apple.private.pmgr.nrg.reporting`, root included. GPU Energy stays live | Measured | ✅ 26 (7,847 channels). ⚠️ 27 is second-hand, from macmon |
| G | SMC (`AppleSMC`) and `IOHIDEventSystemClient` | Temperatures, fans, `PZD*`/`PSTR` power keys | soc | All | Measured | From the macmon and mactop source code. Exclude flat `Ts*P` keys on M1, M2 and M5 |
| H | Accelerator `PerformanceStatistics` | Device, Renderer and Tiler utilization %, GPU memory | soc | All | Measured | Read from source |
| I | `ProcessInfo.thermalState`, `com.apple.system.thermalpressurelevel` notify key | Thermal pressure level | soc | All | Measured | ✅ |
| J | `kern.memorystatus_vm_pressure_level`, `kern.memorystatus_level`, `vm.swapusage`, dispatch memory-pressure source | Memory pressure, swap | soc | All | Measured | ✅ |
| K | IOPowerSources / `AppleSmartBattery` | Battery charge, rate, adapter wattage | soc | All | Measured | Read from source. On macOS 27 `IOPMPowerSource` no longer returns `Temperature` |
| L | **Helper (root, opt-in):** source A for every PID | Per-process detail *inside* other users' and root coalitions | process | Everyone, with the helper | as A | Design only |
| M | **Helper:** stream from `powermetrics` (Apple-signed and entitled) | Rail power on macOS 27 | soc | With the helper | Measured | Spike S4 |

**Rejected sources:**
- `task_power_info_v2.gpu_energy` always reads 0 on arm64, because `ml_gpu_stat` returns 0.
- `kpc`/`kperf` need root or ktrace ownership, and rusage already gives instructions and cycles.
- DTrace is blocked by SIP, even for root.
- Endpoint Security needs an entitlement that Apple must approve, plus root and Full Disk Access.
- MetricKit only reports on the calling app.

## 4. Attribution rules

### 4.1 Per app (coalition): the headline layer
| Metric | Source | Label |
|---|---|---|
| CPU energy, GPU energy, **ANE energy** | B | Modeled |
| GPU time, CPU time, IPC, disk bytes, footprint, swap-ins | B (GPU time: Σ member C when read, because B's `gpu_time` counts queue wait, S7) | Measured |
| Network bytes | Sum of E over the coalition's processes | Measured |

The app layer is **complete for every user without sudo**. Gap G1 in the PRD is
closed at app level, and the helper only adds per-process breakdown.

### 4.2 Per process
| Metric | Own uid | Other uid (no helper) | With the helper |
|---|---|---|---|
| CPU time, energy, IPC, disk, footprint | A: Measured / Modeled | **Unavailable** (`reason: needs_helper`). The app-level total still shows | A: Measured / Modeled |
| GPU time | C: Measured | C: Measured | C |
| GPU energy | Coalition GPU energy × the process's share of the coalition's GPU time (C): **Estimated**. If the coalition has one GPU client, Modeled. S7: within 0.4–3.2 points of the work share | same | same |
| ANE presence | D: Measured | D: Measured | D |
| ANE memory | A: `ri_neural_footprint`, Measured | Unavailable | A |
| ANE energy | Coalition ANE energy. With exactly one ANE client in the coalition, it is charged to that client, labeled **Modeled (single client)**. With several, it is split by each ANE-client process's share of their CPU time, labeled **Estimated** (S3: equal split was badly wrong, CPU-time share was within about 1–2 points) | same | same |
| Network | E: Measured | E: Measured | E |

### 4.3 SoC
- **macOS 26:** rails come from F (Measured).
- **macOS 27:** in this order of preference:
  1. GPU Energy from F (still live).
  2. Rails via helper source M (Measured).
  3. **Sum of all coalitions' energy from B**, with `method: "coalition_sum"`: Modeled for GPU, **Estimated** for CPU and ANE, which it undercounts (S2). This covers CPU, GPU and ANE, but not DRAM or display.
  4. Otherwise the rail is Unavailable.
- **We do not reverse-engineer per-firmware AppleCLPC IDs** as macmon does. The upkeep is high, the IDs change per chip and per OS, and option 3 gives most of the value. We revisit this only if spike S1 shows that option 3 is badly off.

### 4.4 Coverage
`coverage = Σ app energy / SoC energy` (where both exist). The menu bar shows it
("94% attributed"). Coverage below 80% is shown as a warning, never hidden, when at least 1 W is unattributed. At idle, 70–75% is normal on the M5 (S2).

### 4.5 Owner inference
This is used only when no Modeled or Estimated route exists. Example: ANE rail power is
rising but coalition data is unavailable on a future OS. In that case we name the likely
owner from source D, plus signatures of known AI runtimes, and label it **Inferred** with a `basis`.
Presence is not activity (S3: a client at 0.05 duty is present in every scan), so the basis says
"holds an ANE connection", never "is using the ANE".

## 5. Source health

Every source reports one of these states:
- `live`
- `stale(since)`: the counter has not moved while related counters have
- `gated(reason)`
- `denied(n)`
- `unavailable(reason)`

Stale detection is required. On macOS 27 the frozen Energy Model counters stay
*present* but stop changing, and a naive reader would show 0 W.

The Sources view and the MCP `sources` tool expose these states together with the
validated chip and OS matrix.

## 6. Export contract

```jsonc
{
  "metric": "app.ane_energy_rate", "value": 1.72, "unit": "W",
  "confidence": "modeled", "method": "coalition.ane_energy_nj",
  "source": "coalition", "scope": "app",
  "entity": { "coalition_id": 60332, "name": "Terminal", "bundle_id": "com.apple.Terminal" },
  "children": [
    { "metric": "process.ane_energy_rate", "value": 1.72, "unit": "W",
      "confidence": "modeled", "method": "coalition.ane_energy_nj/single_ane_client",
      "entity": { "pid": 40743, "start_time": 1764600000, "name": "ane" } }
  ]
}
```

```jsonc
{ "metric": "soc.cpu_power", "value": null, "confidence": "unavailable",
  "reason": "energy_model_gated", "source": "ioreport.energy_model" }
```

## 7. Probe log (M5 Mac17,4, macOS 26.7.3, uid 502, no sudo)

| Probe | Result |
|---|---|
| rusage v6 over all PIDs, for 2 s | 430 readable and 216 denied. Top process was WebKit.WebContent at 0.17 W. IPC and P-core share were plausible |
| Vision `VNClassifyImageRequest` loop | `ri_neural_footprint` was 27.5 MB. The process appeared as an `H11ANEInDirectPathClient` creator. No usage counters on the client |
| Coalition B for pids 1, 610 (WindowServer) and mds_stores | All readable. WindowServer: 16.1 kJ of GPU energy and 9,923 s of GPU time |
| Coalition B during the Vision loop | 1.72 W ANE and 2.69 W CPU over 6 s. At idle afterwards: 0.000 W ANE |
| `AGXDeviceUserClient.AppUsage` | Per-PID `accumulatedGPUTime` present for all users |
| `nettop -P -L 1 -x` | Works, root daemons included |
| `powermetrics` | "must be invoked as the superuser" |

Probe sources: the session scratchpad. They get rebuilt as `Tools/probes/` in M0.

## 8. Spikes (milestone M0)

| ID | Question | Pass criteria | If it fails |
|---|---|---|---|
| **S1** | Do sources A–F behave on **macOS 27** (M1 and M5 at least)? Did the coalition struct layout change? | Every source has a state recorded. Coalition fields are validated against known workloads | Version the struct per OS. Use more Unavailable values |
| **S2** | How accurate is coalition energy? | Σ coalitions vs IOReport rails on macOS 26 within ±10% for CPU, GPU and ANE under synthetic loads | Label the coalition sum Estimated instead of Modeled. **Result (2026-12-18, M5):** GPU passes; CPU (0.60–0.94) and ANE (0.84) fail, from energy billed to no task. The SoC coalition sum for CPU and ANE is Estimated; per-app values stay Modeled. See `Docs/spikes/S2.md` |
| **S3** | ANE ground truth | A known CoreML or MLX workload shows ANE energy in the right coalition. A second, simultaneous ANE user is detected through source D | Fall back to Inferred labels. **Result (2026-12-20, M5): pass** with a Vision (Core ML) workload; MLX does not use the ANE. The per-process split inside one coalition now uses CPU-time share. See `Docs/spikes/S3.md` |
| **S4** | Can the helper stream `powermetrics` on macOS 27 for rails? | Rails at 1 Hz with ≤1% CPU | Rails on 27 come from the coalition sum, or are Unavailable |
| **S5** | NetworkStatistics directly vs shelling out to nettop | Same numbers with less overhead | Keep nettop |
| **S6** | Workload receipts: can `watch -- cmd` put the command in its **own coalition** (e.g. through launchd or `posix_spawn` responsibility attributes)? | All energy of the command's process tree is captured, exited children included | Fall back to per-process sums and accept missing short-lived children |
| **S7** | GPU energy split: does GPU-time share inside a coalition track reality? | Two Metal workloads in one coalition are split within ±15% | Show only app-level GPU energy. **Result (2026-12-21, M5): pass**, within 0.4–3.2 points (≤ 7.8% of a process's energy). Side results: coalition `gpu_time` counts queue wait, and under GPU saturation the kernel's per-app GPU energy is biased (a light app billed 7% for 15% of the work), so app GPU energy carries a `gpu_saturated` note. See `Docs/spikes/S7.md` |
| **S8** | Foundation Models fact-sheet narration | 0 unvalidated numbers across 100 fixtures. p50 latency under 3 s | Template only. FM becomes optional polish |
| **S10** | Does coalition `energy_billed_to_me` / `energy_billed_to_others` track daemon work for a known trigger? On M5 the fields are populated: MTLCompilerService shows 593 J billed to others, WebContent 10 kJ billed to it | A controlled trigger (e.g. a first launch that makes syspolicyd scan) moves the right app's billed-to-me counter | Show only "work done for others" per daemon, plus timing-based Inferred attribution |
| **S11** | Sleep forensics: parse the `pmset -g log` wake and dark-wake reasons and the scheduled wake requests by process. Do coalition counters advance during dark wake? | One night's report reconciles battery lost with energy attributed to apps during dark wakes, within ±20% | Report wakes and blockers without per-app energy split |
| **S9** | Energy and overhead of the **Swift** agent, plus the cost the menu bar item adds to WindowServer. Baseline from the C benchmark on M5: ≈1 mW at 1 Hz, ≈0.13 mW at 0.1 Hz, and nettop streaming at 4.55 mW | The budgets in NFR-1 hold on M1 and M5 at every power-mode cadence. The menu bar adds ≤1 mW to WindowServer | Lower the cadence of costly sources. Use the NetworkStatistics socket instead of nettop (S5). Drop the live menu bar text on battery. **Baseline result (2026-12-21, M5, T0.11):** with stand-in Swift readers the budgets are not met (AC 7.4 mW with the T0.4 readers, 3.2 mW after the cost controls; battery-active 1.5 mW against 1.0). Battery-idle (0.4 mW) and Low Power (0.3 mW) pass. `nettop` alone costs 0.75 mW at 10 s. See `Docs/spikes/S9.md` |
