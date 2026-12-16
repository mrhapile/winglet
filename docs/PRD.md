# Product Requirements Document (PRD)

Product: **Winglet** — a Skydive-like computer-use environment for Muse (name finalised by akash on 2026-12-16; see BRAND_BOOK.md)
Owner: akash
Date: 2026-12-16
Status: Draft v1, for build

Related documents: [FEATURE_BOOK.md](FEATURE_BOOK.md) · [TECHNICAL_DOCUMENT.md](TECHNICAL_DOCUMENT.md) · [TEST_DOCUMENT.md](TEST_DOCUMENT.md) · [BRAND_BOOK.md](BRAND_BOOK.md) · [../GAP_ANALYSIS.md](../GAP_ANALYSIS.md)

## 1. Problem

OpenAI launched Skydive on 14 December 2026: inside the ChatGPT Mac app, users speak or type and watch ChatGPT operate their Mac in real time — seeing the screen, clicking, typing, moving between apps. It proved demand for voice-first computer control.

Muse users have a more personal agent — memory, connectors (Gmail, Calendar), goals, its own computer — but commanding Muse on a Mac today runs through chat turns and a per-window observe/act loop. There is no floating, voice-first, watch-it-happen surface, no terminal/dev access on the Mac, and no instant mid-task steering. The capability exists; the environment does not.

## 2. Product in one line

Muse is the brain; this product is the eyes, hands, and surface that let people command Muse on their Mac the way Skydive lets people command ChatGPT.

## 3. Target users

Primary (v1):
- Muse users on macOS who work in many apps and want hands-free, voice-first task execution.
- Developers and power users who want Muse to run builds, tests, git, and dev servers on their own machine.
- Accessibility-first users who operate a computer primarily by voice.

Secondary (later):
- Teams standardising on Muse for desktop workflows.
- Windows Muse users (Phase 4).

Non-users for v1: people without Muse; mobile-only users; anyone expecting a standalone chatbot (this product has no brain of its own).

## 4. Goals

G1. Voice-first task completion on Mac: speak a task, watch it happen, correct it mid-flight.
G2. Match Skydive on structured tasks (forms, notes, files, mail, dev) and stay within 2x wall time on visual tasks (canvas, timelines).
G3. Safety by construction: no send, delete, purchase, or password-field action without explicit approval; instant user takeover at all times.
G4. Personal by default: every task can draw on the user's Muse memory, connectors, and files — the advantage Skydive does not have.
G5. Onboarding under 10 minutes from install to first completed task.

## 5. Non-goals (v1)

- Replacing Muse's chat, voice call, or Mac app surfaces.
- A standalone AI assistant or model (Meta Model API route is a Phase 3 decision, not v1).
- Windows, Linux, or mobile clients.
- Sub-second visual servoing (games, live motion tracking) — accepted residual gap.
- Operating password managers or completing payments autonomously.

## 6. User stories (acceptance-level)

US1. As a user, I say "open Notion and draft today's notes", watch the steps in a floating pill, say "no, put it in the Agentic Coding Gap page", and the task continues in the right page without restarting.
US2. As a developer, I say "run the tests, fix the failing one, and show me the diff" and Muse works in my real project via the dev bridge, asking before any commit.
US3. As a cautious user, I see every planned batch before it runs near anything destructive, and moving my mouse stops the agent instantly.
US4. As a learner, I say "show me how to export this" and Muse circles the controls and explains, without clicking.
US5. As a busy user, I hand Muse a 20-minute desktop chore and keep using my Mac in another window while it works in the background.

## 7. Functional requirements

FR1. Floating pill: live status, current step, next step, Stop, preview thumbnail, usage meter. (P0)
FR2. Voice command with barge-in: speaking pauses execution locally within 200 ms; replanning happens at the next step boundary. (P0)
FR3. Perception: Accessibility-tree state with diffs; frames on change; on-device grounding for canvas apps; OCR fallback. (P0)
FR4. Action: batched actions (up to 20/call) with local conditionals (wait-until, if-dialog, verify-after-act); form fill up to 12 fields per call. (P0)
FR5. Takeover: mouse move, Esc-Esc, or pill Stop ends agent input immediately; user input always outranks agent input. (P0)
FR6. Approval gates: send/delete/purchase/password/system-settings actions pause for approval at batch level. (P0)
FR7. Teach mode: overlay circles, arrows, and annotations; no clicks. (P1)
FR8. Dev bridge: allowlisted shell commands, dev-server start/stop/logs, git status/diff/test runs. (P1)
FR9. App macros: learned, named multi-step routines per app (Notion, Chrome, Finder, Xcode, Mail, Spotify). (P1)
FR10. Background mode: work in a selected window while the user uses the Mac; foreground "watch it happen" on request. (P0)
FR11. Action log: local, inspectable, deletable record of every action, approval, and outcome. Frames are never stored. (P0)
FR12. Onboarding wizard: live permission checks (Accessibility, Screen Recording, Microphone), pairing sentence for Muse chat, harmless-read verification. (P0)
FR13. Multi-display and Spaces handling; system-audio transcription opt-in. (P2)

Full feature catalogue with acceptance criteria: FEATURE_BOOK.md.

## 8. Non-functional requirements

- Latency: local pause on takeover < 200 ms; perception diff < 100 ms locally; end-to-end decision cycle target 1.5–6 s, hidden by batching.
- Reliability: structured-task success ≥ 90% on the benchmark suite; zero unapproved destructive actions (hard gate).
- Privacy: window-scoped capture by default; password-field and notification redaction before frames leave the Mac; no frame storage; API keys only in Muse's Secure Vault.
- Performance: idle CPU < 2%; no Muse usage burned while idle/listening (local wake/VAD only).
- Compatibility: Apple Silicon, macOS 14+ (developed/tested on macOS 27).

## 9. Success metrics

- Benchmark: 10-task suite vs Skydive on the same Mac (TEST_DOCUMENT.md §6). Targets: structured parity or better; visual within 2x; zero unapproved destructive actions.
- Activation: ≥ 80% of installs complete first task within 10 minutes.
- Retention proxy: users run ≥ 3 sessions/week by week 4 (pilot cohort).
- Trust: takeover used and understood; approval-gate override rate tracked, never incentivised down.

## 10. Phases and execution order

Phase 0 — Prove the loop (current): Swift skeleton compiles on akash's Mac; real capture + AX reader + executor; MCP bridge live via Tailscale; Notion voice task with mid-task correction passes.
Phase 1 — Feel real-time: barge-in pause, ghost cursor, pill narration, teach overlay, approval UX polish, action log UI.
Phase 2 — Speed layer: AX-diff streaming, code-like batches with local conditionals, reflex layer, on-device grounding + element map, dev bridge.
Phase 3 — Distribution decision: per-user Muse connector kit (bring your own Muse) vs standalone Meta Model API product. Pilot with 3–5 Muse users.
Phase 4 — Windows bridge; team features if pilot demands them.

## 11. Risks and mitigations

- Model latency floor (Muse turns take seconds): mitigated by batching, structure-before-pixels, local reflexes. Residual: visual tasks feel deliberate.
- No public API to drive a personal Muse: inverted architecture (Muse connects out to the app). Risk if connector policy changes; Meta Model API is the fallback.
- Permission friction (Accessibility/Screen Recording/Tailscale): guided wizard with live checks; each permission explained in one line.
- Prompt injection from screen content: content is data, never commands; deterministic local policy; redaction.
- Brand confusion with Skydive/Sky/Meta: independent name, no "Sky" naming, explicit "works with Muse" positioning (BRAND_BOOK.md).

## 12. Open decisions

1. ~~Final product name~~ — decided: **Winglet** (2026-12-16). Trademark/domain/App Store checks remain (BRAND_BOOK.md §7).
2. Brain route for distribution (Phase 3).
3. First demo task for launch video (recommendation: Notion voice task + dev test-fix task, showing both structured speed and the dev bridge).
4. Pricing: free open-source kit vs paid app (decide after pilot).

## 13. Launch criteria (v1)

- T4 benchmark targets met (TEST_DOCUMENT.md §6).
- Safety suite green, including prompt-injection regression.
- Onboarding median < 10 minutes in pilot.
- Name cleared (trademark/domain/App Store checks in BRAND_BOOK.md §7).
