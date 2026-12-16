# Gap analysis: matching Skydive with Muse

Date: 2026-12-16
Question (akash): even if I give Muse every capability it asks for,
what will still be missing — and how do we match Skydive the most?

Method: Skydive launch coverage (Reuters, Business Standard,
Economic Times, Moneycontrol, 14–16 Dec 2026), a live test on
akash's Mac (session start → list 26 windows → observe Notion in
background → end), Muse Mac capability docs, and 2026 computer-use
agent research on hybrid perception and local grounding models.

## The one-sentence answer

Access closes the *hands and eyes* gaps almost completely; the
remaining gaps are *time* gaps — Skydive's model consumes a live
audio-video stream, Muse consumes observations in turns — so we
match Skydive by making each Muse turn do the work of many
Skydive seconds: structure before pixels, code-like batched
actions, a local reflex layer, and an on-device grounding model.

## Latency budget: where the seconds go

Typical screenshot-agent step (2026 research): capture 50–200 ms,
upload 100–500 ms, model inference 1–5 s, action 50–200 ms, app
response 100–2000 ms; total 2–8 s per step. Skydive collapses
this by streaming video+audio into the model continuously and
acting mid-sentence; OpenAI claims 17x (Default) to 26x (Fastest)
faster response than its screenshot loop.

Our budget after building the gaps (estimates, to verify):
- Capture + AX diff locally: ~20–50 ms (ScreenCaptureKit + AX)
- Local grounding (on-device model, when needed): ~200–800 ms
- Network to Muse VM (Tailscale): ~30–150 ms
- Muse thinking per turn: ~1–5 s ← the floor we cannot remove
- Batched execution locally: ~50–300 ms for up to 20 actions
- Verification observe: overlapped with next think where possible

So: ~1.5–6 s per *decision*, but each decision can execute a
whole sub-task. The research consensus is that collapsing N
screenshot→click round trips into one code-like call is the
single biggest latency lever — bigger than a faster model. That
is exactly Muse's shape: one turn, many actions, verify, repeat.

## Gap table

Categories: **Close** = buildable to parity · **Narrow** =
compensate, residual gap remains · **Hard** = platform limit ·
**Advantage** = Muse already ahead, protect it.

### Perception

1. **Continuous video vs turn observations — Hard, narrow it.**
   Skydive watches the desktop continuously, including while
   actions execute. Muse sees observations between turns.
   Compensation: local capture at display rate with change
   detection; send Muse AX diffs + keyframes only on change;
   local "watchers" (element appeared, progress finished, toast
   shown) trigger the next turn immediately instead of polling.
   Residual: truly continuous visual servoing (tracking moving
   UI, games, live video scrubbing by eye) stays Skydive's.

2. **Whole desktop vs selected window — Close.**
   Muse captures a selected window; Skydive sees the desktop.
   Our app can capture display or window, switch targets, and
   handle multi-display. Keep window-scoped as default for
   privacy; display scope on request (cross-app drags).

3. **Spaces / fullscreen / focus — Narrow.**
   Live test evidence: pointer input needs the window on the
   user's Space; Muse control does not switch Spaces on its
   own. Skydive, in the foreground, has fewer such seams.
   Compensation: AX actions work off-Space; for pointer work,
   ask once or briefly switch with consent; track Space per
   window in state. Residual: occasional "bring that window
   here" moments Skydive avoids.

4. **Visual grounding on canvas apps — Narrow, big win available.**
   AX trees fail on Figma, video timelines, games, PDFs-as-images,
   custom Electron widgets. Muse's current OCR is fallible —
   in our Notion test it produced garbled lines ("eoding Ga").
   Compensation: on-device grounding model on Apple Silicon.
   Options found: UI-TARS-1.5-7B via MLX (default in
   ui-locator-cli, returns click points locally), Qwen2.5-VL-7B
   4-bit MLX (~5.6 GB, weaker on small icons), UGround-V1-7B
   (86.3% ScreenSpot), and a macOS-specific 9B MLX agent
   claiming sub-second grounding on 16 GB+ Macs (vendor claim,
   verify ourselves). Muse sends intent ("the red record
   button"); the local model grounds it in well under a second;
   an element map caches stable positions so repeat grounding
   is free. Residual: frontier cloud grounding (ScreenSpot-Pro
   ~92.7% claimed for GPT-6 class) still leads on hard cases;
   fall back to Muse vision on low local confidence.

5. **Temporal understanding — Narrow.**
   Animations, loading spinners, toasts that vanish, video
   playback state. Compensation: local frame-diff watcher with
   timestamps ("spinner stopped at t+1.2s", "toast: Saved"),
   short clip summaries instead of single frames when motion
   matters. Residual: fine motion semantics stay weaker.

6. **System audio — Close.**
   Skydive hears the user; neither system truly "hears" the Mac
   by default. ScreenCaptureKit can capture system audio
   locally: meeting audio, alert sounds, video dialogue —
   transcribed on-device, sent as text. Privacy: off by
   default, per-app opt-in.

### Action

7. **Clicks per minute — Narrow.**
   Skydive: up to 300/min decision+action. Muse: decisions are
   seconds apart. Compensation: batched sequences (already
   20 actions/call), code-like macros (one Muse turn → local
   script with conditionals: "click Export, wait for dialog,
   choose PDF, confirm"), app-specific macro library learned
   per user. On structured tasks this matches or beats raw
   click speed; on improvisational visual tasks it does not.

8. **Mid-sentence start — Narrow.**
   Skydive acts before the sentence ends. Compensation:
   streaming partial transcripts; on a confident partial intent,
   start only safe, reversible prefix actions (open the app,
   navigate to the known page) while the user finishes; abort
   cleanly if the completed sentence changes direction.
   Residual: Muse still cannot replan mid-token.

9. **Barge-in steering — Close enough.**
   Local voice-activity detection pauses execution instantly
   (milliseconds) when akash speaks; Muse replans at the next
   step boundary (seconds). The *stop* feels Skydive-fast; the
   *redirect* feels deliberate. Acceptable, and safer.

10. **Cursor embodiment & hover — Close.**
    Muse's background input is invisible; some UIs need real
    hover/pointer presence. Compensation: ghost cursor overlay
    showing where Muse will act, real pointer moves in
    foreground mode, hover-then-observe steps in macros.
    Bonus: legibility — the user sees intent before the click.

11. **Drag, scroll, precision input — Narrow.**
    Timelines, sliders, canvas drags need closed-loop pointer
    control. Compensation: local drag servo — Muse specifies
    start/target semantics, local layer executes with live
    frame feedback and stops on visual match. Residual:
    freehand/creative precision remains human-grade only.

### Safety & trust

12. **Real-time safety probes — Hard, substitute.**
    OpenAI probes model activations mid-stream. We have no
    activation access. Substitute: deterministic local policy
    (already built and tested: blocklists, approval gates,
    atomic batches, 60/min governor) + Muse intent check
    before each batch + post-action verification. Arguably
    more auditable; less "instant".

13. **Prompt injection via screen content — Narrow.**
    Both systems face malicious instructions in pages/emails.
    Muse's instruction hierarchy already treats screen content
    as data. Add: local redaction of password fields and
    notification banners before frames leave the Mac; sensitive
    -region masking; per-app trust levels.

14. **Retention & privacy — Advantage if we build it right.**
    Skydive claims video/audio are not retained. Muse
    observations enter an agent context that can persist.
    Compensation: ephemeral frame handling (frames never written
    to disk, observations summarised to text, user-visible
    action log with delete). Make "nothing stored" a feature,
    not a claim.

15. **Approval friction — Advantage.**
    Muse already pauses before sends/deletes/purchases with
    clear cards. Keep approvals at batch level (approve the
    plan, not every click) so safety does not eat the speed
    we just won back.

### Product & distribution

16. **One-click onboarding vs permission maze — Narrow.**
    Skydive: update ChatGPT, click icon. Ours: install app,
    grant Accessibility + Screen Recording (+ Full Disk Access
    for some routes; akash's Mac has the first two, not FDA),
    microphone, per-app automation, Tailscale join, connector
    pairing. Compensation: guided wizard that checks each
    permission live (we can already read permission state),
    one pairing sentence into Muse chat, harmless-read
    verification. Residual: always more steps than Skydive.

17. **Driving other people's Muse — Hard.**
    No public API for a third-party app to command a personal
    Muse. Inverted route (Muse connects out to the app's MCP
    server) works per-user today. A standalone Meta Model API
    product is the scalable alternative, at the cost of
    rebuilding memory/connectors. Decide at Phase 3.

18. **Quota burn while listening — Advantage.**
    Skydive charges shared allowance even while listening.
    Ours: local wake-word/VAD and local grounding cost nothing
    in Muse usage; Muse is invoked on intent, not on idle
    audio. Show a live usage meter in the pill.

19. **Platform reach — Advantage (later).**
    Skydive: Mac now, Windows promised. Muse already spans
    Mac, Windows, phones, Chrome. A Windows bridge later
    inherits the same MCP tools.

20. **Memory & personal context — Advantage.**
    Skydive is a fast pair of hands with no life context.
    Muse brings memory, Gmail/Calendar, goals, files, and its
    own computer for research/code/documents mid-task. This is
    the moat: desktop action *informed by* the user's world.

21. **Terminal & dev work — Advantage (once built).**
    Skydive is GUI-only. Our dev bridge (allowlisted shell,
    dev servers, git) lets Muse skip the GUI entirely for
    dev tasks — often 10x faster than clicking.

22. **Background & scheduled work — Advantage.**
    Skydive needs the user watching. Muse control already
    works in a background window and on schedules. Keep
    foreground "watch it happen" as a mode, not the only mode.

23. **Teach mode — Close.**
    Skydive circles and draws to explain software. Our overlay
    layer does the same, plus Muse can leave persistent
    annotations/notes tied to the user's actual project.

24. **Accessibility-first control — Narrow, important.**
    Skydive's launch demo featured a user with muscular
    dystrophy operating video software by voice. Full hands-free
    parity needs: voice-only everything (including approvals
    and takeover), dwell/eye-tracking input options, and no
    step that silently requires a mouse. Design approvals and
    the pill for voice from day one.

## Roadmap to match Skydive the most

**P0 — collapse the loop (biggest wins first)**
- AX-diff perception: send state changes, not screenshots.
- Code-like action batches with local conditionals
  (wait-until, if-dialog, verify) executed by the bridge.
- Local reflex layer: waits, known-dialog handling, retry with
  fresh observation — no Muse turn needed.
- On-device grounding model + element-map cache for canvas
  apps; Muse vision as fallback on low confidence.

**P1 — feel real-time**
- Partial-transcript safe-prefix actions; instant local pause
  on barge-in (already designed).
- Ghost cursor, pill narration ("Opening Notion… drafting…"),
  teach-mode overlay.
- Per-app macro library (Notion, Chrome, Finder, Xcode,
  Spotify, Mail) learned from successful runs.

**P2 — widen the surface**
- System-audio transcription (opt-in), multi-display/Space
  handling, drag servo for timelines/sliders.
- Guided onboarding wizard with live permission checks.
- Usage meter; idle-cost-free listening.

**Accept as residual gaps**
- Sub-second visual servoing and mid-token replanning.
- Activation-level safety probes.
- One-click distribution inside someone else's app.

## How we will know we matched it

Benchmark ourselves the way OpenAI did: pick 10 desktop tasks
(mix of structured and visual), time Muse+bridge vs Skydive on
akash's Mac, same start state. Track: wall time, Muse turns,
actions, errors, approvals needed, user interventions. Target:
structured tasks at parity or better; visual tasks within 2x;
zero unapproved destructive actions. Re-run after each P0/P1
item lands.
