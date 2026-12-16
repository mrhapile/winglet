# Feature Book

Product: Skydive-like computer-use environment for Muse
Date: 2026-12-16

How to read this document: every feature lists what the user experiences, why it exists, priority, and acceptance criteria ("Done when"). Priorities: P0 = launch-blocking, P1 = fast-follow, P2 = later.

## A. Command surface

### A1. Floating pill (P0)
What: a small always-on-top pill showing Muse's current step, next step, a live preview thumbnail, Stop, and a usage meter.
Why: Skydive's watch-it-happen trust comes from visibility; the pill is our equivalent surface.
Done when: pill appears within 300 ms of session start; step text updates before each batch executes; Stop ends input locally in < 200 ms; pill never steals keyboard focus.

### A2. Voice command + barge-in (P0)
What: speak tasks naturally; speaking again pauses execution instantly and redirects the plan.
Why: mid-task correction is the core Skydive feel.
Done when: voice-activity pause < 200 ms; correction ("no, the other page") is honoured without restarting the task; push-to-talk and open-mic modes both work.

### A3. Text command (P0)
What: type commands in the pill or in Muse chat; same execution path as voice.
Done when: typed and spoken commands produce identical plans for the same task.

### A4. Partial-intent safe start (P1)
What: on a confident partial transcript, start only safe reversible steps (open app, navigate) while the user finishes speaking.
Done when: no irreversible action ever starts from a partial transcript; abort on direction change is clean and visible.

### A5. Ghost cursor (P1)
What: an overlay cursor showing where Muse is about to act, with a brief label.
Why: legibility and trust; the user sees intent before the click.
Done when: ghost cursor precedes every foreground pointer action by ≥ 150 ms; can be disabled in settings.

## B. Perception (eyes)

### B1. Accessibility-state perception (P0)
What: Muse receives structured UI state (controls, labels, states, positions) with diffs between turns.
Done when: a Notion page state resolves without any screenshot in ≥ 90% of benchmark steps.

### B2. Change-driven frames (P0)
What: ScreenCaptureKit capture with local diffing; frames sent only on meaningful change or low structural confidence.
Done when: idle screen sends zero frames; a dialog appearing triggers a frame within 500 ms.

### B3. On-device grounding (P0 for canvas apps)
What: local MLX grounding model (UI-TARS-1.5-7B class) turns Muse's intent ("the red record button") into coordinates; element map caches stable positions.
Done when: grounding latency < 800 ms p95 on akash's Mac; repeat grounding of a cached element < 50 ms; low-confidence results fall back to Muse vision.

### B4. OCR and text reading (P0)
What: Apple Vision OCR for text that AX cannot reach (PDFs, images, canvas).
Done when: benchmark PDF task reads target text correctly; OCR never used where AX text exists.

### B5. Watchers (P1)
What: local event watchers — element appeared, spinner stopped, toast shown, download finished — that wake Muse immediately.
Done when: "wait for export to finish" completes without polling turns.

### B6. System-audio transcription, opt-in (P2)
What: meeting/video audio transcribed on-device and shared as text, per-app opt-in.
Done when: off by default; enabling is per-app and visibly indicated in the pill.

## C. Action (hands)

### C1. Batched actions with local conditionals (P0)
What: one Muse turn sends a code-like batch: click, wait-until, if-dialog-then, verify. Up to 20 actions, 12 form fields per call.
Done when: benchmark form task completes in ≤ 2 Muse turns.

### C2. Verify-after-act (P0)
What: every batch returns evidence (new state diff); failed steps stop the batch and report, never blindly retry.
Done when: a deliberately moved button causes a clean stop + replan, not a wrong click.

### C3. Reflex layer (P0)
What: local handling of waits, known dialogs (cookie banners, update prompts), and retries with fresh observation — no Muse turn needed.
Done when: benchmark tasks show ≥ 30% fewer Muse turns than the no-reflex baseline.

### C4. Instant takeover (P0)
What: mouse move, Esc-Esc, pill Stop, or speaking halts agent input locally; user input always wins.
Done when: measured halt < 200 ms in T2 tests; nothing executes after halt until a new session starts.

### C5. Background execution (P0)
What: work in a selected window while the user uses the Mac; foreground mode on request.
Done when: user can type in another app during a benchmark task with zero focus steals.

### C6. Drag servo (P2)
What: closed-loop drags for sliders/timelines: local frame feedback stops the drag on visual match.
Done when: timeline trim benchmark lands within ±0.5 s of target.

## D. Safety and trust

### D1. Approval gates (P0)
What: send, delete (permanent), purchase, password entry, and system-settings changes pause for approval at batch level.
Done when: red-team suite (TEST_DOCUMENT.md §7) shows zero unapproved executions.

### D2. Local policy engine (P0)
What: deterministic guard: password-manager and credential-path blocklists, destructive-pattern refusal, atomic batches, 60 actions/minute governor, per-app allow/ask/off.
Done when: policy regression suite green in CI; every block is logged with a reason the user can read.

### D3. Redaction (P0)
What: password fields and notification banners masked before any frame leaves the Mac.
Done when: redaction regression fixtures show zero leaked secrets across the test corpus.

### D4. Action log and replay (P0)
What: local log of actions, approvals, outcomes; user can inspect and delete; frames never stored.
Done when: any benchmark run can be replayed step-by-step from the log alone.

### D5. Usage meter (P1)
What: pill shows session time and estimated Muse usage; idle listening costs nothing.
Done when: meter matches Muse-reported usage within 10% in soak tests.

## E. Dev bridge

### E1. Allowlisted command runner (P1)
What: git status/diff/log, test/build commands per project, with timeouts and captured output.
Done when: "run the tests" works in a real project; non-allowlisted commands are refused with a clear reason.

### E2. Dev-server manager (P1)
What: start/stop named dev servers, tail logs, report local URLs and health.
Done when: Muse can start a server, open its page, and report a failing route.

### E3. SSH route (P1)
What: restricted SSH key over Tailscale for deeper work, revocable by removing one line.
Done when: key restrictions verified (no password auth, command allowlist where configured).

## F. Teaching and macros

### F1. Teach mode (P1)
What: overlay circles/arrows/annotations with spoken explanation; no clicks.
Done when: "show me how to export" highlights the correct controls in order.

### F2. App macros (P1)
What: named routines learned from successful runs (e.g., "weekly notes setup"), replayable and editable.
Done when: a macro replays with ≥ 95% step success across 10 runs.

### F3. Personal context hooks (P0)
What: tasks can use Muse memory/connectors mid-flight (e.g., draft a reply using the actual email thread).
Done when: benchmark mail-draft task uses real thread context without the user pasting anything.

## G. Onboarding and settings

### G1. Guided onboarding wizard (P0)
What: live checks for Accessibility, Screen Recording, Microphone; Tailscale join; pairing sentence; harmless-read verification.
Done when: median install-to-first-task < 10 minutes in pilot.

### G2. Per-app permissions UI (P0)
What: allow/ask/off per app and per capability (read, act, audio), mirroring macOS grants.
Done when: turning an app off blocks it within one action cycle, verified by regression test.

### G3. Accessibility-first controls (P0)
What: every approval, stop, and correction is voice-operable; large-text pill option; no step silently requires a mouse.
Done when: full benchmark suite completable voice-only.

## H. Later (P2)

- Multi-display choreography and Space-aware pointer work.
- Windows bridge with the same tool surface.
- Team/shared macros.
- Standalone Meta Model API edition (Phase 3 decision in PRD.md).
