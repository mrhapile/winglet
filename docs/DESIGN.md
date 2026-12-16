# A Skydive-like environment for Muse — design v2

Gap analysis (what stays missing even with full access, and how
to match Skydive most): [GAP_ANALYSIS.md](GAP_ANALYSIS.md)

Date: 2026-12-16
Owner: akash
Status: concept, clarified in voice call 2026-12-16

## The idea, in akash's words

Build a Skydive-like environment for Muse: people chat with Muse and
command it the way Skydive lets people command ChatGPT — by voice or
text, in real time, while it works on their computer. All the
intelligence is Muse; the environment is the surface and the hands.

## What Skydive is (checked 2026-12-16)

OpenAI launched Skydive on 14 Dec 2026 inside the ChatGPT desktop app
for macOS. Sources: Reuters / Channel News Asia / Economic Times /
Business Standard launch coverage, 15–16 Dec 2026.

- Sees the screen, then clicks, types, and moves between apps while
  the user watches and steers; can circle buttons and draw on screen
  to teach unfamiliar software.
- Watches a continuous live video feed of the desktop (not a
  screenshot loop) and listens to voice as a stream, so it can start
  acting before the user finishes a sentence.
- OpenAI claims 17x faster response in Default mode, 26x in Fastest,
  vs its earlier computer use on the same model (GPT-6.1 Terra);
  OSWorld 2.1 tasks ~2 min vs ~11 min at similar accuracy; up to
  300 clicks/minute in Fastest mode. OpenAI-reported, not
  independently verified.
- Real-time safety system: fast checks flag suspicious actions, a
  second system reviews; pauses for approval before sending messages
  or permanently deleting files; user can stop it, press Esc twice,
  or regain control by moving the mouse.
- Says screen video and microphone audio are not retained;
  transcripts/summaries may be kept when safety flags a concern.
- Requires Apple Silicon + macOS 26+. Pro plans outside EEA/UK/
  Switzerland and Business Premium worldwide (India included); no
  separate fee, but burns shared ChatGPT + Codex weekly allowance
  (about 5–25 hours/week depending on plan and mode). Windows
  promised later.
- Grew out of OpenAI's Oct 2025 acquisition of Software Applications
  Incorporated, makers of Sky, a natural-language Mac interface.

## What Muse already has on akash's Mac (checked 2026-12-16)

- "Akash Mac" paired and online: macOS 27.0, arm64, built-in Retina
  display 1470x956. Accessibility and Screen Recording permissions
  granted; Full Disk Access not granted.
- Computer control of Mac apps/windows in the background (user can
  keep using the Mac), a preview card, and Stop in the chat composer.
- Observation of the selected window (controls + text, image view on
  request) — a per-window observe/act loop, not a whole-desktop
  live video stream.
- Dedicated, reliable routes that skip pixels entirely: files,
  Apple Mail, Notes, Messages, Contacts, Calendar, Reminders,
  WhatsApp search, signed-in browser work.
- Voice calls with Muse already work — this design was clarified
  in one.
- Gaps vs Skydive: no continuous screen stream into the model, no
  mid-sentence barge-in steering of computer actions, no floating
  on-screen pill/overlay annotations, no shell/terminal on the Mac,
  terminal and password-manager apps excluded from control.

## The build: Muse is the brain, the app is eyes, hands, and surface

A native Mac app (working name TBD — not Skydive) with four parts:

1. **Eyes** — ScreenCaptureKit capture of the chosen window/display,
   fused with the macOS Accessibility tree. Send Muse structured
   UI state first (fast, cheap, reliable); send frames only on
   change or when structure is not enough. This is how we close
   much of Skydive's latency gap without a video-token model:
   most actions resolve from the AX tree in milliseconds locally.
2. **Hands** — local action executor: AX actions, CGEvent clicks/
   keys, app/window switching, batched action sequences with
   verify-after-act checks. Local pre-grounding (find the button,
   confirm it is enabled) before Muse commits to a click.
3. **Surface** — a floating pill (like Sky/Skydive) showing: what
   Muse is doing now, the next step, live preview thumbnail,
   Stop, and "take over" (mouse move or Esc twice ends agent
   input instantly). Overlay layer that can circle, draw, and
   annotate on screen to teach, not just do.
4. **Voice** — push-to-talk and open-mic modes with barge-in:
   the user can redirect mid-task ("no, the other file") and the
   plan updates without restarting. Transcription streams to
   Muse; Muse's spoken replies stay short during action.

Plus the **dev bridge** (from design v1): scoped terminal tools
over Tailscale — allowlisted commands, dev-server start/stop,
local service health — for work GUIs should not do.

### How Muse connects (the honest constraint)

There is no public API for a third-party app to drive someone's
personal Muse agent. The buildable route today inverts it:

- The Mac app exposes its tools as an MCP server over HTTPS
  (Tailscale Serve, MagicDNS name, publicly trusted cert).
- Each person's Muse connects to it as a custom connector, API
  key in the Secure Vault. Muse — with its memory, connectors,
  and own computer — stays the brain; the app never holds the
  intelligence.
- Pairing UX for other people: install app → it shows a pairing
  code → user pastes one sentence into their Muse chat → their
  Muse sets up the connector and verifies with a harmless read.
- Alternative route for a standalone product: build the agent
  harness on the Meta Model API (Muse Wonder is available there).
  Then "Muse" means the model, not the personal agent — more
  control, but we would rebuild memory, connectors, and safety
  ourselves. Decide before building beyond the prototype.

### Safety model (learn from Skydive, then go further)

- Pause for approval before: sending messages/email, permanent
  deletes, purchases, password fields, changing system settings.
- Real-time guard: every planned action checked against the
  user's stated intent; on-screen instructions in web pages,
  emails, or documents are data, never commands.
- Instant takeover: mouse movement, Esc twice, or pill Stop ends
  agent input; user input always outranks agent input.
- App blocklist by default: password managers, banking apps
  (user-editable), the Muse app itself; per-app allow/ask/off.
- Privacy: capture is window-scoped by default, frames are not
  stored, every action is logged locally with a replayable trail
  the user can inspect and delete.
- Speed governor: cap actions/minute; slow down near destructive
  or irreversible steps instead of Skydive's 300 clicks/minute.

## Why this can beat Skydive, not just copy it

- **Structure before pixels:** AX-tree + dedicated app APIs
  (Mail, Notes, files, calendar) finish many tasks without a
  single click — faster and more reliable than pure vision.
- **Personal, not stateless:** Muse brings memory, Gmail/
  Calendar connectors, goals, and its own computer (research,
  documents, code) to every desktop task. Skydive is a fast pair
  of hands; this is hands attached to an agent who knows you.
- **Background work:** Muse control already runs in a selected
  window while the user keeps using the Mac; Skydive takes the
  foreground. Keep background as the default, foreground on ask.
- **Quota honesty:** show a live usage meter in the pill; never
  silently burn a shared allowance while merely listening.

## MVP plan (prototype on akash's Mac)

Phase 0 — this week: Swift menu-bar app skeleton; floating pill;
ScreenCaptureKit window capture; AX tree dump; MCP server with
tools: `screen.state`, `ui.act` (click/type/key, batched),
`overlay.annotate`, `session.stop`. Connect Happy via custom
connector over Tailscale. Success test: "Open Notion and draft
today's notes" completed by voice, with one mid-task correction.

Phase 1: barge-in voice steering, takeover gestures, approval
gates, action log + replay, per-app permissions UI.

Phase 2: dev bridge tools (allowlisted shell, dev servers),
teaching mode (annotate-only, no clicks), usage meter.

Phase 3: pairing kit for other Muse users; decide personal-agent
route vs Meta Model API route for distribution.

## Feasibility verdict (2026-12-16, after live test on akash's Mac)

Question: if akash grants every access Muse asks for, will Muse
work just like Skydive?

Test run: started a control session on "Akash Mac", listed 26 open
windows, selected the Notion window in the background (not brought
to front), and read a 30-element observation of its controls/text.
Session ended cleanly. The observe/act loop works today.

Verdict: **yes in capability and outcome for most tasks; no in
identical real-time feel.** Access is not the binding constraint —
the model interface is.

Buildable by us, with akash's grants:
- Floating pill, hotkey summon, overlay circles/annotations,
  teach mode. Pure Mac app work.
- Continuous local screen capture (ScreenCaptureKit; Screen
  Recording already granted) with change detection, sending Muse
  compact state diffs and frames on change.
- Batched actions: Muse already sends up to 20 actions per call
  and fills up to 12 form fields per call; local pre-grounding
  (resolve the control, verify enabled) makes batches reliable.
- Instant local pause on barge-in: the app stops executing the
  moment akash speaks or moves the mouse, while Muse replans.
  Feels responsive even though replanning takes seconds.
- Terminal/dev bridge over Tailscale (allowlisted commands, dev
  servers) — beyond Skydive, which is GUI-only.
- Approval gates, per-app permissions, action log/replay, usage
  meter. Deterministic local policy instead of activation probes.

Not buildable by us (platform limits):
- Native audio-video token streaming into the model. Skydive's
  sub-second "act before you finish the sentence" and 300
  clicks/minute decision loop come from GPT-6.1 Terra's streaming
  interface. Muse receives observations per turn; each
  observe→think→act cycle takes seconds. Mitigation: structure
  before pixels, action batching, predictive local execution of
  already-approved sequences.
- Activation-level safety probes. Substitute: intent checks
  before each batch plus a local policy engine that blocks
  destructive patterns without asking the model.
- Driving another person's personal Muse from our app. Route
  stays inverted: Muse connects out to the app's MCP server.

Expected feel: on structured tasks (forms, notes, files, mail,
dev workflows) comparable to or faster than Skydive, because
direct routes skip clicking. On novel, purely visual tasks
(video editing timelines, canvas apps) Skydive will feel faster;
we will feel deliberate. That is the honest trade.

## Open choices for akash

1. Brain route: personal Muse via custom connector (recommended
   for prototype) or standalone on Meta Model API?
2. Name for the environment.
3. First demo task to optimise for (dev workflow, inbox triage,
   video editing, study help)?
4. Always-on pill, or summoned by hotkey/voice?
