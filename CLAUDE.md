# Macroscope

**What your Mac did, who caused it, and how sure we are.** A native Swift 6 macOS app for Apple Silicon (menu bar, window, widgets) with a `macroscope` CLI and an MCP server, all built on one engine.

## Before any change
- Read `Docs/PRD.md` (what to build) and `Docs/DESIGN.md` §0 (how to work). DESIGN.md is normative. Where it conflicts with another doc, DESIGN.md wins.
- Tasks live in DESIGN.md §28. Work on one task at a time. Snapshot before each task. After it, `scripts/ci.sh` must pass and the task gets an entry in `Docs/PROGRESS.md`.
- **No git.** Development is local only. Do not run `git` commands, and leave any `.git` folder untouched.

## Commands
- `scripts/snapshot.sh <task-id>`: snapshot the tree before a task. `scripts/snapshot.sh --restore <file>` rolls back.
- `swift build`: build.
- `scripts/test.sh [--filter X]`: unit tests (Swift Testing).
- `scripts/ci.sh`: the local gate (build with warnings as errors, tests, invariants, identity, format lint, KB schema).
- `scripts/hw.sh [--accuracy] [--bench [min]]`: hardware tests on real Apple Silicon.
- `scripts/check-invariants.sh`: the grep-enforced invariants below.

## Invariants (DESIGN.md §5.6; never weaken one to finish a task)
1. Unsafe code (`Unsafe*`, `Unmanaged`, `CFRelease`/`CFRetain`, `withUnsafe…`, `OpaquePointer`, `unsafeBitCast`-style functions, the `unsafe` marker, `@unsafe`/`@safe`, `nonisolated(unsafe)`) appears only in `Sources/MacroscopeSources/**` and `Sources/MacroscopeStore/SQLiteConnection.swift`. Tests contain none. Strict memory safety (`.strictMemorySafety()`) is on for every Swift target and must stay on (D-23).
2. `MacroscopeCore` and `MacroscopeInsights` import only `Foundation` (plus `Synchronization`) and our own modules.
3. No `Labeled<T>` can be constructed without a label. The memberwise init is `private`, and the public static factories are the only constructors.
4. Unavailable is never rendered as 0. Formatters return `"—"` for nil values.
5. `URLSession` appears only in `MacroscopeLocalAI`, and every request URL host is `127.0.0.1` or `localhost`.
6. The helper has no exec except `/usr/bin/powermetrics` with constant arguments, and no file writes.
7. Process identity is `ProcessKey(pid, startTimeUs)` everywhere. A bare `pid_t` is never a dictionary key outside Sources' per-tick scratch maps.
8. Explanations shown or returned have passed `Validator.validate`, or they are template output.
9. The agent never calls `IOPMAssertionCreate*`, `IOPMSchedulePowerEvent` or `IOPMRequestSysWake`, and never sets wake timers.
10. Every XPC listener in a release build has a peer requirement.

If an invariant blocks you, stop and record the conflict in `Docs/PROGRESS.md` under the task, marked **BLOCKED**.
