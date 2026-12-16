# Project Documents — Skydive-like Environment for Muse

Date: 2026-12-16. All project documentation is in English.

| Document | What it covers |
|---|---|
| [PRD.md](PRD.md) | Problem, users, goals, requirements, phases, success metrics, open decisions |
| [FEATURE_BOOK.md](FEATURE_BOOK.md) | Every feature with priority and acceptance criteria |
| [TECHNICAL_DOCUMENT.md](TECHNICAL_DOCUMENT.md) | Architecture, protocol, perception/execution pipelines, connection model and endpoints, security, tech choices |
| [TEST_DOCUMENT.md](TEST_DOCUMENT.md) | All test layers T0–T7, regression suite, how to connect the app to Muse for testing, benchmark vs Skydive, release gates |
| [BRAND_BOOK.md](BRAND_BOOK.md) | Positioning, final name **Winglet** (chosen 2026-12-16), rejected names with collision evidence, taglines, voice, visual direction, launch checks |

Earlier documents:
- [../DESIGN.md](../DESIGN.md) — design sketch v2
- [../GAP_ANALYSIS.md](../GAP_ANALYSIS.md) — 24 gaps vs Skydive, roadmap, benchmark targets
- [../TECH_AND_TEST_PLAN.md](../TECH_AND_TEST_PLAN.md) — short tech + test summary
- [../prototype/README.md](../prototype/README.md) — Phase 0 prototype: how to build and run

Next actions:
1. ~~akash finalises the product name~~ — done: **Winglet** (2026-12-16). Next: trademark/domain/App Store checks (BRAND_BOOK.md §7).
2. First Swift build on akash's Mac; fix compile errors.
3. Tailscale setup + connect the app to Muse (TEST_DOCUMENT.md §3).
4. Phase 0 success test T3-01 (Notion voice task with mid-task correction).
