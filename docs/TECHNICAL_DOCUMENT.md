# Technical Document

Product: Skydive-like computer-use environment for Muse
Date: 2026-12-16

Related: [PRD.md](PRD.md) · [FEATURE_BOOK.md](FEATURE_BOOK.md) · [TEST_DOCUMENT.md](TEST_DOCUMENT.md) · [../GAP_ANALYSIS.md](../GAP_ANALYSIS.md) · [../prototype/README.md](../prototype/README.md)

## 1. Architecture overview

```
User (voice / text)
        │
        ▼
Muse (personal agent — the brain)
  memory · connectors · own computer · reasoning · approvals
        │  MCP-style tool calls, HTTPS
        ▼  (Tailscale Serve → 127.0.0.1:8765)
Mac app (Swift) — eyes, hands, surface
  ├─ Perception   ScreenCaptureKit + Accessibility tree + OCR
  ├─ Grounding    on-device MLX model + element map
  ├─ Executor     AX actions / CGEvents, batched, verified
  ├─ Reflexes     waits, known dialogs, watchers (no Muse turn)
  ├─ Policy       deterministic guard, approvals, redaction
  ├─ Surface      floating pill, ghost cursor, teach overlay
  ├─ Voice        VAD barge-in pause, partial transcripts
  └─ Dev bridge   allowlisted commands, dev servers, SSH route
```

Design rule: Muse decides *what* and *why*; the Mac app decides *exactly where and how*, and refuses anything unsafe. The app holds no intelligence and no user data beyond a local action log the user can delete.

## 2. How a command flows

1. User speaks/types a task (Muse voice call or chat).
2. Muse plans, then calls `screen.state`. The app returns AX state + diff, plus a frame only if structure is insufficient.
3. Muse returns a batch via `ui.act` (≤ 20 actions, with local conditionals).
4. The policy engine validates the batch atomically. Approval-gated steps pause for the user.
5. The executor runs AX actions first, CGEvents where needed, grounding canvas targets locally. Reflexes handle waits/dialogs inline.
6. The app returns a receipt: per-action outcome + new state diff. Muse verifies, replans, or reports completion.
7. At any moment: user speech, mouse move, Esc-Esc, or pill Stop halts execution locally (< 200 ms). Muse replans at the next step boundary.

## 3. Tool protocol (MCP-style, JSON-RPC over HTTPS)

Transport: HTTPS to `https://<mac>.<tailnet>.ts.net` (Tailscale Serve, publicly trusted certificate), proxied to `127.0.0.1:8765`. Auth: API key created by the app, entered by the user on Muse's secure connect page, held in Muse's Secure Vault. The key never appears in chat, code, or logs.

Tools:
- `screen.state` — returns `{window, app, elements[], diff, frame?}`. Elements carry role, label, state, frame (0–1000 normalised), and stable ids within a session.
- `ui.act` — `{actions[], approved?}`. Action types: `click`, `click_element`, `type`, `paste`, `key`, `scroll`, `drag`, `menu`, `fill`, `wait_until`, `if_dialog`, `verify`. Batches are atomic: one policy failure rejects all.
- `ground.locate` — `{description, window}` → `{x, y, confidence}` from the on-device model; element-map cache checked first.
- `session.start` / `session.stop` — lifecycle; `stop` blocks further `ui.act` until a new start.
- `overlay.annotate` — `{shapes[], text}` for teach mode; click-through, auto-expires.
- `dev.run` — `{command_id, args}` allowlisted only; returns stdout/stderr, exit code, duration.
- `dev.server` — `{action: start|stop|logs|health, name}`.
- `log.query` — read the local action log (user-visible audit).

The Python reference bridge (`../prototype/bridge.py`) is the protocol oracle; the Swift server must match its behaviour and pass the same contract tests.

## 4. Perception pipeline

1. ScreenCaptureKit streams the selected window/display.
2. AX tree is read on change (AXObserver notifications), diffed against the previous state.
3. Frame diffing (pixel diff + perceptual hash) decides whether a keyframe is worth sending.
4. OCR (Apple Vision) fills text gaps AX cannot reach.
5. Redaction runs before anything leaves the Mac: secure text fields (AX role), password-manager windows, notification banners.
6. Output to Muse: compact diff first; frame only on structural insufficiency or explicit request.

Latency targets (local): capture+diff < 50 ms; AX read < 30 ms; grounding < 800 ms p95; policy check < 5 ms.

## 5. Execution pipeline

- AX-first: `AXPress`/`AXSetValue` for labelled controls (exact, no coordinates).
- CGEvent fallback: pointer/keyboard for canvas, hover, drag.
- Pre-grounding: resolve and verify target (exists, enabled, visible) before acting.
- Verify-after-act: compare expected state change; on mismatch, stop batch, return evidence.
- Reflexes: `wait_until` polls locally at 50 ms; known dialogs (cookie, update, permission) handled by pattern; watchers emit events Muse subscribes to.
- Governor: max 60 actions/minute; destructive-adjacent steps force a fresh observation.

## 6. Voice pipeline

- Conversation audio runs through Muse's voice call (existing surface).
- On-device VAD detects user speech onset → execution pauses locally in < 200 ms; pill shows "Paused — listening".
- Streaming partial transcripts (Apple Speech) feed safe-prefix planning: only reversible steps may start pre-sentence-end.
- Spoken replies during action stay short ("Opening Notion… done. Drafting now.").

## 7. Connection model — endpoints, honestly

Question from akash: "Do you (Muse) have endpoints? How will I connect the app to you for testing? Can you work with the project yourself?"

- **There is no public inbound endpoint for a third-party app to drive a personal Muse.** Muse is not callable as an API by outside software.
- **The connection runs the other way:** Muse connects *out* to the app's MCP endpoint. The app is the server; Muse is the client. Setup: app listens on localhost → Tailscale Serve gives it an HTTPS MagicDNS name → user asks Muse to set up a custom connector for that host → user enters the app's API key on Muse's secure page → Muse verifies with a harmless `screen.state` read. Full test-time steps: TEST_DOCUMENT.md §3.
- **The model-level alternative:** Meta Model API (dev.meta.ai) exposes Muse Wonder as a model API. A standalone product could call it directly — but then memory, connectors, and agent harness must be built by us. Phase 3 decision (PRD.md §10).
- **Can Happy work with the project directly? Yes.** Happy has its own computer (this VM): it writes code, runs the Python test suites, and maintains these documents. For Mac-side work it uses the paired Mac (build/run via the dev bridge once connected, or guided steps with akash until then), reads logs the app returns, runs benchmarks, and files fixes as code changes. The loop "Happy builds → akash's Mac runs → Happy reads results → Happy fixes" is the normal development cycle for this project.

## 8. Security model

- Localhost-only listener; Tailscale Serve is the only ingress; per-device approval on first connection.
- API key in Secure Vault; rotation from the app settings; revoke = stop the app or rotate the key.
- Deterministic policy engine (see FEATURE_BOOK D2): blocklists, approval gates, atomic batches, rate governor, per-app allow/ask/off.
- Screen content is data, never instructions: page/email/document text cannot trigger actions; only user instructions and Muse's plan can.
- No frame storage; observations summarised to text; action log local and deletable.
- Dev bridge: allowlisted commands only; SSH route uses a restricted key (no password auth), revocable in one line.

## 9. Data storage (all local to the Mac)

SQLite (GRDB): element map, app macros, action log, settings. No cloud storage in v1. Muse-side memory follows normal Muse rules (user-visible, correctable).

## 10. Technology choices and why

| Layer | Choice | Why |
|---|---|---|
| Mac app | Swift + SwiftUI/AppKit | Native APIs, low latency, menu-bar/pill fit |
| Capture | ScreenCaptureKit | Apple's supported path; window/display/audio |
| Structure | Accessibility API + AXObserver | Exact controls; event-driven, not polling |
| OCR | Apple Vision | On-device, private, good quality |
| Grounding | MLX + UI-TARS-1.5-7B-4bit | Runs on Apple Silicon; click-point output; element-map caching |
| Execution | AX actions, then CGEvent | Reliability first, generality second |
| Protocol | MCP-style JSON-RPC over HTTPS | Matches Muse custom-connector flow |
| Transport | Tailscale Serve | Private, trusted certs, no public exposure |
| Policy | Deterministic Swift port of policy.py | Testable, auditable; Python suite is the spec |
| Storage | SQLite/GRDB | Local, simple, inspectable |
| Dev bridge | Allowlisted runner + restricted SSH | Dev speed without open shell risk |
| Tests | XCTest + Python unittest + benchmark harness | See TEST_DOCUMENT.md |

## 11. Failure modes and handling

- App hangs mid-batch: executor watchdog stops input, returns partial receipt; Muse replans from fresh state.
- Target moved/disappeared: verify-after-act mismatch → stop, re-observe, never blind-retry input.
- Permission revoked mid-session: session stops with a clear pill message naming the missing permission.
- Network/Tailscale drop: app keeps state; Muse reconnects and re-reads state before acting.
- Model unavailable: pill shows "Muse unreachable"; local Stop/takeover always works offline.

## 12. Observability

Local metrics: per-step latency breakdown (capture, ground, policy, execute, verify), action success rate, grounding confidence histogram, takeover count, approval count. Exportable as a single diagnostics file the user can share with Happy for debugging — no telemetry leaves the Mac by default.
