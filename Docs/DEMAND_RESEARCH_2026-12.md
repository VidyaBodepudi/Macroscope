# Macroscope demand research, December 2026

> Date: 2026-12-01. What Mac users actively want that monitors don't provide,
> the evidence for each, whether it is feasible without root, and what we predict
> they will want next.
> Feeds: [PRD.md](PRD.md) §6–§9.

## 1. Method and limits

| Stream | Sources | Caveats |
|---|---|---|
| Issue trackers | exelban/stats (about 3,140 issues), macmon, mactop, SiliconScope, macpow, btop, bottom, asitop, eul, iGlance, plus indirect demand from docker/for-mac, orbstack, openai/codex, electron and claude-code | Unauthenticated GitHub search. Reaction counts on Stats are tiny, because its maintainer closes issues fast, so comment counts are used there |
| Community | MacRumors forums, Apple Support Communities, Hacker News (2025-01 to 2026-12) | **Reddit was blocked for our research tools, so r/macapps and r/LocalLLaMA are not covered.** Apple Community content comes from search snippets only. Thread counts are what we saw, not a census |
| Adjacent niches | Docs, repos and forums for 12 adjacent areas | Some sources are vendor or SEO blogs |
| Feasibility | Probes on an M5 running macOS 26.7.3 as an ordinary user | macOS 27 is not probed |

## 2. Demand themes, ranked

**How the score works.** The score is the sum of four ratings, each from 0 to 3:
- **Demand:** the strength of the evidence above.
- **Unserved:** how badly existing tools cover it. 3 means no tool ships it, or a maintainer rejected it.
- **Feasible:** whether it works without root. "P" marks a result verified by our probes on the M5.
- **Fit:** how much it reuses the engine, the coalitions and the flight recorder.

The maximum is 12.

| # | Theme | Evidence (abridged) | Unserved | Feasible | Fit | **Score** |
|---|---|---|---|---|---|---|
| 1 | **"What happened while I was away?" Long-range history** | Stats [#1194](https://github.com/exelban/stats/issues/1194) open 4 years. History rejected in #3255. A MacRumors user tracked WindowServer by hand over days | 3 | 3 | 3 | **12** |
| 2 | **Overnight and sleep drain forensics** (what woke the Mac, what blocked sleep, where the battery went) | HN "MacBook Pro Insomnia" (233 comments, Jul 2025). 10+ sleep threads on MacRumors and Apple Community. Stats #1969 (75 comments, not planned). claude-code#45769 | 3 | 3 P (`pmset` assertions and wake log, per process) | 3 | **12** |
| 3 | **Battery drain after an OS update, with no culprit** | 12+ threads (Tahoe 26.0–26.3, 27.2.1). This is the #1 community pain | 3 (only live values exist) | 3 | 3 (needs history from before the update) | **12** |
| 4 | **Numbers you can trust** (no impossible values, no silent 0 W) | 14 issues: Stats #3067 (1 kW on a laptop), 0 W on macOS 27 across Stats, macmon and macpow; asitop stuck at 100% | 3 | 3 | 3 | **12** |
| 5 | **The monitor's own overhead and observer effect** | 16 issues and about 200 comments: Stats #192, #606, #2720 (hundreds of GB per day of writes), eul #87, macmon #69 | 3 (no tool shows its own cost) | 3 | 3 | **12** |
| 6 | **Daemon work blamed on the app that caused it** | codex#25719 (398 👍: "Codex launch reliably causes syspolicyd… to spike"). WindowServer blamed on Grammarly and Teams | 3 | 2 P (coalition "billed to me / others" energy is populated; there is no pairwise map) | 3 | **11** |
| 7 | **Smart alerts** (sustained, with hysteresis, no spam) | 10 issues: Stats #2436, #2208 (swap alert every second); #2996 and #3255 rejected | 3 | 3 | 3 (incidents) | **11** |
| 8 | **Group helpers by app** | Stats rejected #674, #1137, #1972 and #3380 ("increase CPU usage"), the last even with code attached | 3 | 3 (coalitions are kernel-side, so grouping costs nothing) | 3 | **11** |
| 9 | **Mystery Apple daemons: "is it just indexing, when will it stop, is it stuck?"** | 8+ (mds_stores, mediaanalysisd, photoanalysisd) and 5+ (knowledgeconstructiond, intelligenceplatformd, duetexpertd). corespotlightd metadata growing to 46 GB | 3 | 2 (cost and loop detection are feasible; **no API gives an ETA**) | 3 | **11** |
| 10 | **Memory creep and leaks over uptime** (WindowServer at 3+ GB, Mail at 103 GB, "out of application memory") | 7+ and 6+ threads | 3 (only current values exist) | 3 | 3 | **11** |
| 11 | **Per-app battery use "since unplugged"** | No per-app breakdown on the Mac. App Store apps say they can't do it | 3 | 3 P | 3 | **11** |
| 12 | **Local-LLM budgeting** (wired limit, swap thrash, J/token) | 5+ threads on HN and MacRumors. No tool reports tokens/s per watt | 2 (SiliconScope is close) | 3 P (`iogpu.wired_limit_mb`, Ollama `/api/ps`, LM Studio stats) | 3 | **10** |
| 13 | **SSD wear: who writes, and is swap killing my drive?** | A 141-page MacRumors mega-thread; Activity Monitor's Disk tab resets at boot | 3 | 3 P (coalition `byteswritten`, IORegistry lifetime bytes, NVMe SMART capable, swap usage) | 3 | **10** (demand is medium) |
| 14 | **Container and VM attribution** | docker/for-mac issues with about 2,000 reactions. orbstack#379, #2400 | 3 (nobody gives energy per container) | 2 (VM coalition energy split by cgroup CPU share, labeled Estimated) | 2 | **10** |
| 15 | **Programmatic access** (CLI, Shortcuts, API, MCP) | Stats rejected #994 (CLI), #1569 (Shortcuts) and #1532 (webhook) | 2 | 3 | 3 | **10** |
| 16 | **ANE: is anything using it, and which app?** | Stats #2897 (22 comments, not planned), mactop #95, SiliconScope #11 | 3 | 3 P (coalition ANE energy) | 3 | **10** (demand is niche but vocal) |
| 17 | **Rosetta sunset readiness** (macOS 27 is the last full release) | 6+ sources. Apple's own lists miss helpers, CLIs and plug-ins | 2 | 3 P (`kinfo_proc.p_flag & P_TRANSLATED`, every process) | 2 | **9**, time-boxed until fall 2027 |
| 18 | **"Am I throttling right now?"** | 4+ threads on the M4 Air | 3 | 2 (thermal pressure is fine; frequency residency on macOS 27 is spike S1) | 2 | **9** |
| 19 | **Apple Intelligence's cost** (RAM, disk, energy; it can't be disabled on 27) | MacRumors thread of 15+ pages (Sep 2026), two HN threads | 3 | 3 (a virtual app over known daemon coalitions) | 2 | **9** (new and rising) |
| 20 | **Monitors that break after sleep or wake** | Stats #1969 (75 comments), btop #634, iGlance #125 | 2 | 3 | 3 | **9** (a quality bar, not a feature) |
| 21 | **AI coding agents leaving orphans and pinning CPU** | claude-code #79567, #56914, #33947 (59 orphaned subagents) | 1 (7+ tools already) | 3 | 3 | **8**: a lens, not a headline |
| 22 | **Lag and stutter with no known cause** | 6+ threads | 3 | 1 (hang reports and frame data are uncertain) | 1 | **6**: research only |
| 23 | Browser tab attribution | Perennial | 2 | 1 (`lsappinfo` gave site names for 1 of 32 WebContent processes; a full map needs an extension) | 1 | **6**: defer |
| 24 | Multi-Mac, remote and fleet monitoring | Stats rejected it twice; SiliconScope ships it | 1 | 3 | 1 | **6**: post-1.0 |
| 25 | Ports, displays and USB power | WhatPort and PortScope already serve it | 0 | 2 | 0 | **3**: skip |

Fan control is excluded on purpose. It has many requests, but it is control rather than monitoring and needs root writes.

## 3. What the evidence says

1. **History and causality are the biggest unmet need.**
   - Themes 1, 2, 3, 10 and 11 all ask "what happened, and who did it?" over hours or days.
   - Every incumbent shows *now*.
   - The flight recorder planned in the re-plan is the right core bet. These themes turn it from a generic timeline into **reports people ask for by name**: overnight, since unplugged, since the update.
2. **Trust is a feature people complain about, not a nice-to-have** (themes 4, 5 and 20).
   - Monitors that lie, read 0 W, burn CPU themselves, or die after sleep are the most-commented issues.
   - Our honesty labels and source health speak to this directly. We add **self-cost transparency**: Macroscope shows its own CPU, memory and disk use, labeled Measured.
3. **Maintainers rejected the exact features our architecture makes cheap.**
   - App grouping was rejected for CPU cost; coalitions are free.
   - Alerts, history, CLI and Shortcuts were all rejected by Stats.
4. **"Blame the right app" is a real and unserved need** (theme 6).
   - The kernel's voucher accounting (coalition `energy_billed_to_me`) shows the work daemons did on an app's behalf, **as a total per app**.
   - It does not say which daemon did the work for which app. We label this honestly, and we use timing to infer which daemon spiked when the app launched.

## 4. Predictions: what people will want next (2027)

These come from trends in the evidence, not from direct requests. Each needs a check on whether demand is real before we build it.

| Prediction | Reasoning | Feature it implies |
|---|---|---|
| **P1. Demand for Rosetta readiness peaks around June–September 2027** | macOS 28 drops full Rosetta. Apple's lists miss helpers, CLIs and plug-ins that run only occasionally | A "Translated processes seen in the last 90 days" report, including the parent app and the path |
| **P2. "What is Apple Intelligence costing me?" becomes a standing question** | It can't be disabled on 27, uses 20–30 GB, and its background daemons keep multiplying | A virtual **Apple Intelligence** app that combines the known daemons' energy, memory and disk, with a trend over time |
| **P3. Agents become the main users of monitors** | Coding agents run builds and leave orphans. MCP is now standard, and agents increasingly self-diagnose | MCP tools: `session_cost` (what did my session spawn and what did it cost), `orphans`, `is_safe_to_run_heavy_job` (thermal and battery headroom) |
| **P4. Updates keep breaking monitors** (macOS 27 broke the Energy Model) | Apple keeps adding entitlement gates | Public **source health** plus a published compatibility matrix. Users will choose the monitor that admits what it can't see |
| **P5. Three CPU tiers (M6: S, P and E) confuse people about where work runs** | New tiers and new marketing names | A "which core tier did my build run on" breakdown (`ri_pcycles` share and per-tier residency) |
| **P6. Bigger local models on 512 GB M5 Ultra machines and headless Mac Studio servers** | LLM servers often run with no display | Model-fit headroom, J/token, a "model got swapped" incident, **and an SSH-friendly TUI** (see §5) |
| **P7. Battery longevity anxiety rises** with the 26.4 charge limit and aging M1 fleets | Health numbers disagree between apps | One battery-health view that explains the differences between data sources (labeled) and charge habits over time |
| **P8. Per-update regressions become an expected service** | This is the #1 community pain, and it recurs with every release | An automatic **Update Impact Report** 72 hours after each OS update: baseline before vs after, per app |

## 5. TUI: what we actually lose by going all-Swift

ADR-001 says "we lose a world-class TUI". More precisely, here is what we lose:

- **Lost:** a mature, free, same-language TUI framework. ratatui (Rust, 23.5k★) and Bubble Tea (Go, 46k★) have no Swift equivalent yet:
  - SwiftTUI/swift-tui (0.26, Nov 2026) is pre-1.0 "public beta", with weekly breaking changes and charts in a separate 3★ package.
  - TermKit is dialog-oriented.
  - rensbreur/SwiftTUI is abandoned.
  - No shipping Swift full-screen monitor exists to copy.
- **Not lost:** the ability to have a TUI. Because the agent publishes a versioned NDJSON / Unix-socket stream anyway (for the CLI, exporters and MCP), a TUI is just another client. There are three options:
  1. **swift-tui pinned to an exact version.** A 3–4 day spike, with the risk of a moving target.
  2. **A minimal custom Swift renderer**, about 2.5–4k lines. It needs termios, cell diffing, synchronized output, tables, gauges, sparklines and braille charts. **4–6 weeks.**
  3. **A ratatui client** reusing the existing `crates/macroscope-tui`. 3–4 weeks, but it means two toolchains and a second notarized binary.
- **New evidence changes the priority.** Prediction P6, headless Mac Studio and mini LLM servers reached over SSH, plus mactop #24 ("GPU metrics missing over ssh"), make a TUI more valuable than the re-plan assumed.
- **Recommendation:**
  - Keep the GUI as the product.
  - Commit to `macroscope top` as a **post-1.0 deliverable (v1.1)**, starting with the swift-tui spike. If the spike fails, build option 2, the custom Swift renderer.
  - Keep option 3 as the last resort.
  - Treat the stream protocol as a public, versioned API from M1, so none of these options needs engine changes.
