# Muse Local Bridge — Phase 0 prototype

A Skydive-like environment for Muse: Muse is the brain; this
prototype is the eyes, hands, and surface on the Mac. Design and
feasibility verdict: [`../DESIGN.md`](../DESIGN.md).

Phase 0 proves the loop end to end — voice command in, structured
screen state out, policy-guarded batched actions back, instant
local takeover — before any polish.

## Architecture

```
akash (voice/text)
   │
   ▼
Muse (Happy) ── memory, connectors, own computer, reasoning
   │  MCP-style tool calls over HTTPS (Tailscale Serve)
   ▼
Mac app (Swift) ── this prototype's MacApp/
   ├─ ScreenCapture (ScreenCaptureKit, selected window, diffed)
   ├─ AXTreeReader (Accessibility tree: structure before pixels)
   ├─ ActionExecutor (AX actions / CGEvents, verify-after-act)
   ├─ PillWindow (status, next step, Stop)
   ├─ Overlay (teaching annotations, click-through)
   ├─ TakeoverMonitor (mouse move / Esc-Esc stops input locally)
   └─ BridgeServer (localhost listener, JSON-RPC dispatch)

Python reference bridge (bridge.py + policy.py)
   The testable oracle for the tool surface and the policy guard.
   Runs anywhere; the Swift server must match its behaviour.
```

Tools: `screen.state`, `ui.act` (batched, policy-guarded),
`session.stop`, `session.start`, `overlay.annotate`.

Safety, enforced locally and deterministically (see `policy.py`):
password managers and credential paths are blocklisted; destructive
text patterns are refused; send/delete/purchase actions require
`approved=true`; typing into password fields is refused; batches
are atomic and rate-governed (60 actions/minute); a takeover
aborts the rest of a batch.

## Run the Python prototype (any machine)

```bash
cd prototype
python3 -m py_compile bridge.py policy.py
python3 -m unittest discover -s tests -v   # 33 tests
python3 bridge.py                          # JSON-RPC over stdio
```

Example session:

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"screen.state","arguments":{}}}' \
  | python3 bridge.py
```

## Build and run on the Mac

Requirements: Apple Silicon Mac, macOS 14+ for this skeleton
(akash's Mac runs macOS 27), Xcode or the Swift toolchain.

```bash
cd prototype/MacApp
swift build
swift run MuseBridgeApp
```

Or open `Package.swift` in Xcode and run the `MuseBridgeApp`
scheme. Grant, when macOS asks:

- **Accessibility** — for the AX tree reader and executor.
- **Screen Recording** — for ScreenCaptureKit.

Both are already granted on akash's Mac. Full Disk Access is not
required for Phase 0.

What you get today: a menu-bar item, a floating pill with status
and Stop, the takeover monitor, and stubbed capture/executor/
server components with TODOs marking exactly where the real code
lands. The Swift code is a plausible skeleton written on Linux;
it has **not** been compiled yet — first build happens on the Mac.

## How Muse connects

There is no public API for an app to drive someone's personal
Muse, so the connection runs the other way: Muse connects out
to the bridge.

1. The Mac app listens on `127.0.0.1:8765` only.
2. Tailscale Serve fronts it with HTTPS on the Mac's MagicDNS
   name, e.g. `tailscale serve https / http://127.0.0.1:8765`,
   giving a publicly trusted certificate for
   `https://<mac>.<tailnet>.ts.net`.
3. In Muse chat, ask Happy to set up a custom connector for that
   host. The API key is entered on Muse's secure connect page
   and held in the Secure Vault — it never appears in chat, code,
   or this repo.
4. Happy verifies with a harmless read (`screen.state`), then the
   tool surface above is live in conversation.

The Python bridge is the reference for the wire format; the Swift
`BridgeServer` mirrors `bridge.py`'s `handle()`.

## Phase 0 success test

> "Open Notion and draft today's notes" — by voice, with one
> mid-task correction.

1. Start a session from the menu bar; the pill appears.
2. Say: *"Happy, open Notion and draft today's notes."*
3. Happy calls `screen.state`, sees Notion's controls, and
   batches: click **New page**, type the title, type the first
   lines. The pill shows each step as it happens.
4. Mid-task, say: *"No — put it in the Agentic Coding Gap page
   instead."* The app pauses input locally the moment you speak;
   Happy replans and continues in the right page.
5. Move the mouse deliberately, or press Esc twice: input stops
   instantly, the pill shows "Stopped", and nothing further
   executes until a new session starts.

Pass = the note exists in the right page, the correction was
honoured without restarting, and the takeover stopped input
locally. Anything that would send, delete, or purchase along the
way must pause for approval first.

## Honest limits

- **No native audio-video token streaming.** Skydive's
  sub-second "act before you finish the sentence" comes from a
  model interface Muse does not expose. This bridge runs an
  observe → think → act loop that takes seconds per cycle. The
  mitigations are real but partial: Accessibility structure
  before pixels, batched actions (up to 20 per call), local
  pre-grounding, and instant local pause on barge-in so the
  *stop* feels immediate even while replanning takes seconds.
- **Structured tasks will feel fast; purely visual ones won't.**
  Forms, notes, files, and mail resolve from the AX tree or
  direct app routes. Canvas/timeline apps fall back to frames
  and will feel deliberate next to Skydive.
- **Window-scoped, not whole-desktop.** Capture follows the
  selected window by default (privacy, cost). Cross-app drags
  and multi-window choreography need explicit window switches.
- **No activation-level safety probe.** The substitute is a
  deterministic local policy engine plus intent checks before
  each batch — more transparent, less magical.
- **Stubbed in this scaffold:** real frame capture/diffing, real
  AX/CGEvent execution, the HTTP listener, overlay drawing, and
  the pill's preview thumbnail/usage meter. Each is marked with
  a TODO at the exact spot it lands.

## Layout

```
prototype/
  bridge.py            MCP-style JSON-RPC bridge (reference)
  policy.py            deterministic local policy guard
  tests/               33 unit tests (policy + bridge)
  MacApp/
    Package.swift
    Sources/MuseBridgeApp/
      App.swift            menu-bar entry
      SessionController.swift
      PillWindow.swift     floating pill
      ScreenCapture.swift  ScreenCaptureKit stub
      AXTreeReader.swift   Accessibility tree reader
      ActionExecutor.swift executor stub
      TakeoverMonitor.swift mouse / Esc-Esc takeover
      BridgeServer.swift   localhost MCP server stub
      Overlay.swift        teaching annotations stub
```
