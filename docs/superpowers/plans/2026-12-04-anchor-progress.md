# Anchor — progress (2026-12-04, end of day)

Plan: `docs/superpowers/plans/2026-12-04-anchor.md` · Spec: `docs/superpowers/specs/2026-12-04-anchor-design.md`
Repo: https://github.com/zalezloff/anchor (fork of ChrisMack32/Locus), branch `anchor`.
CI: GitHub Actions; runner label from repo variable `MAC_RUNNER` (currently `macos-15-intel`,
macOS arm64 hosted runners were not being acquired). Newest Xcode is selected (26.3).

## Status
- Tasks 1–9 done. AnchorCore: 47/47 tests green. App: BUILD SUCCEEDED, unsigned IPA in run artifacts.
- Final whole-branch review done; Important findings fixed with RED→GREEN tests (see commits 9a700cb..3b39d30).
- Not yet: release tag `v0.1.0` (needs owner's OK), Task 10 device test by owner.

## Deferred minors (from review)
- pending clear is not persisted across an app kill (matters only if iOS keeps the point without a session — spec §9 test 2)
- back-to-back "dropped"/"restored" alerts after >60 s suspension
- restore is skipped if pairing appears after launch (restart the app)
- Xcode pick via `sort -V` on self-hosted runners

## Device test (owner)
INSTALL.md, then spec §9 tests 1–5 + a 2-hour hold outdoors; export Settings › Журнал.
