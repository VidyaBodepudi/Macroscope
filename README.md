# Macroscope

**What your Mac did, who caused it, and how sure we are.**

A free, open-source, native macOS app for Apple Silicon (menu bar, window and widgets), with a `macroscope` CLI and an MCP server built on the same engine:

- Per-app CPU, GPU and **ANE energy** for every process, with no sudo.
- A flight recorder that detects incidents and freezes their culprits.
- Honest confidence labels on every number.
- On-device explanations that never invent numbers.

> **Status:** M1 started (2026-12-21); M0 left: T0.5, T0.10 (optional), T0.12 (needs a macOS 27 Mac). T0.1–T0.4, T0.6–T0.9, T0.11, T0.13, T1.1–T1.7 done: Swift package skeleton, local gate (`scripts/ci.sh`), the C SPI module, strict memory safety, `macroscope-probe matrix`, the six `macroscope-probe workload` generators, spike S2 (coalition energy vs rails, [Docs/spikes/S2.md](Docs/spikes/S2.md)) spike S3 (ANE ground truth, [Docs/spikes/S3.md](Docs/spikes/S3.md)) and spike S7 (GPU split, [Docs/spikes/S7.md](Docs/spikes/S7.md)), the S9 agent-cost baseline ([Docs/spikes/S9.md](Docs/spikes/S9.md)) and the threat model ([Docs/THREAT_MODEL.md](Docs/THREAT_MODEL.md)). Task log: [Docs/PROGRESS.md](Docs/PROGRESS.md).
>
> - [Docs/PRD.md](Docs/PRD.md): what we build. Requirements, acceptance criteria, milestones.
> - [Docs/DESIGN.md](Docs/DESIGN.md): how we build it. Architecture, interfaces, the verified API facts, and the task backlog (§28).
> - Background: [REPLAN_2026-12.md](Docs/REPLAN_2026-12.md), [DEMAND_RESEARCH_2026-12.md](Docs/DEMAND_RESEARCH_2026-12.md), [METRICS_MODEL.md](Docs/METRICS_MODEL.md).
