# Winglet — Development Workflow

Set by akash on 2026-12-16.

## The loop

1. **akash** gives direction to Happy (Muse) by voice or chat.
2. **Happy orchestrates**: breaks work into prompts, keeps memory, documents, and verification.
3. **ChatGPT (Codex app on the Mac)** is the primary builder: it runs locally on akash's Mac, edits files, runs builds and tests, and commits. Happy sends it prompts through the app.
4. **Claude (desktop app)** is the second brain: code review, design critique, tricky debugging, and documentation passes. Happy prompts it the same way.
5. **Happy verifies** every result independently (reads the diff/output, runs checks, observes the Mac), updates the documents and memory, and reports to akash in balanced Hinglish.
6. **GitHub** (`mrhapile/winglet`, public) is the source of truth. Code and documents land there; the Mac clone lives at `~/winglet` (Codex project "winglet").

## How Happy prompts Codex (the optimized way)

- **Context lives in the repo, not in every prompt.** `AGENTS.md` at the repo root tells Codex what Winglet is, who does what, which documents to read, the safety rules, and the report format. Codex reads it automatically, so each prompt stays short — no re-explaining the project every time.
- **One task = one prompt = one commit.** Small tasks build and verify fast, fail cheap, and keep diffs reviewable.
- **Every prompt has five parts:** goal (one line), constraints (what not to touch), files (exact paths), acceptance criteria (build/tests that must pass), report format (status, changes, evidence, next 3 tasks). No open-ended "make it better" prompts.
- **Point, don't paste.** Prompts reference document sections ("per TECHNICAL_DOCUMENT.md §4") instead of pasting long text — cheaper tokens on both sides and always current.
- **Verification is built in.** Codex must run the build/tests itself and report evidence; Happy then re-verifies independently (pulls the repo, checks the commit, runs the Python tests, observes the Mac). Nothing is "done" on Codex's word alone.
- **Token economy both ways.** Happy keeps prompts tight and batches checks; Codex is told to keep outputs short and skip unnecessary exploration. Heavy lifting stays on Codex/Claude so Muse usage stays low (akash's instruction, 2026-12-16).
- **Codex tokens are the scarce resource too (akash, 2026-12-16): get all the work done without burning Codex's allowance.**
  - Happy does everything that is not code-writing: research, design decisions, documents, specs, test plans, and verification. Codex only writes and fixes code.
  - Prompts give Codex the exact spec — file paths, function signatures, the precise behaviour — so it writes instead of exploring. Point to document sections; never make Codex search the repo to figure out intent.
  - Happy pre-writes scaffolds and boilerplate (like the Phase 0 prototype) so Codex edits and completes rather than generating from scratch.
  - Stay in one Codex chat per workstream so context is reused instead of re-reading the repo on every task.
  - Batch related small changes into one prompt with separate commits, instead of many tiny prompts each paying full context cost.
  - When a build fails, Happy reads the error first and sends the specific fix, instead of letting Codex loop through retries.
  - Ask for diffs and short reports, never full-file dumps.
- **Claude gets review prompts, not build prompts:** diff + specific questions (safety gaps, design critique), never a vague "review this".

## Rules

- Happy does not hand-write the main implementation code when Codex/Claude can do it; Happy writes the prompts, reviews, and verifies.
- Every delegated task gets: goal, constraints, files to touch, how to verify, and what to report back.
- Nothing destructive or outward-facing (pushes are fine to the winglet repo; releases, purchases, messages to people) without akash's approval.
- All project documentation stays in English.
- Test gates from `TEST_DOCUMENT.md` still apply: unit tests green, Swift build green, Phase 0 success test T3-01 before any benchmark claims.

## First tasks

1. Codex: clone the repo on the Mac, set up the project structure, verify `swift build` environment, report status.
2. Happy: stage the Phase 0 prototype and documents into the repo.
3. Codex: first Swift build, fix compile errors, wire the bridge server and executor stubs.
4. Claude: review the Swift skeleton and the policy guard for safety gaps.
5. Happy: verify, run the Phase 0 success test with akash, then the 10-task Skydive benchmark.
