# Winglet — Agent Instructions

Winglet is a Skydive-like computer-use environment for Muse on macOS: voice-first Mac control with instant takeover and approval-gated actions. Muse is the intelligence; this app provides the Mac surface, eyes, and hands.

## Who does what
- **Happy (Muse)** orchestrates: writes task prompts, keeps documents/memory, verifies every result independently.
- **Codex** is the primary builder: implements, builds, tests, commits, pushes.
- **Claude** reviews: code review, design critique, debugging second opinions.
- akash directs by voice. GitHub `mrhapile/winglet` is the source of truth.

## Read first
- `docs/PRD.md` — product requirements
- `docs/TECHNICAL_DOCUMENT.md` — architecture, tool protocol, connection model
- `docs/FEATURE_BOOK.md` — features with acceptance criteria
- `docs/TEST_DOCUMENT.md` — test layers and release gates (T3-01 is the Phase 0 success test)
- `docs/WORKFLOW.md` — how tasks are prompted and verified
- `prototype/` — Phase 0 scaffold: Python bridge + policy guard (33 tests), Swift skeleton

## Rules
- All documentation in English. Keep outputs short and token-efficient: your token allowance is a budget akash wants protected — write code from the spec given, do not explore the repo to infer intent, report diffs and short summaries instead of file dumps, and stop after one failed fix attempt and report the exact error instead of looping.
- One task = one prompt = one commit. Small, verifiable steps.
- Every task states: goal, constraints, files, acceptance criteria, verification, report format.
- Never weaken the policy guard: credential paths and password-manager apps stay blocked; send/delete/purchase need explicit approval; batches are atomic.
- Nothing destructive or outward-facing beyond pushes to this repo without akash's approval.
- Secrets never go in chat, code, or commits. API keys live in Muse's Secure Vault.
- Build gate: `swift build` green and Python tests green before any commit is called done.
- Phase 0 success test (T3-01): by voice, "Open Notion and draft today's notes," one mid-task correction, then instant takeover via mouse movement or Esc-Esc.

## Report format (end of every task)
Status (done/blocked) · what changed (files) · verification evidence (build/test output summary, commit hash) · next 3 recommended tasks · anything needing akash's decision.
