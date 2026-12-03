# Anchor — progress checkpoint (2026-12-04)

Plan: `docs/superpowers/plans/2026-12-04-anchor.md` · Spec: `docs/superpowers/specs/2026-12-04-anchor-design.md`
Execution: inline (executing-plans). Branch: `anchor`. Remote `upstream` = ChrisMack32/Locus. No `origin` yet.
Detailed ledger (git-ignored): `.superpowers/sdd/2026-12-04-anchor/progress.md`.

## Done (committed locally, NOT yet verified in CI)
- Task 1: `.github/workflows/build.yml` (jobs `core-tests`, `ipa`; APP_NAME=Anchor).
- Tasks 2–5: `Packages/AnchorCore` — Coordinate, HoldLog, HoldController (start/resend/stop/restore,
  backoff 1-2-4-8-16-30, networkChanged, dropped/restored/cellularHint events, loss detection
  with 3 s grace). Test commits precede implementation commits so RED→GREEN can be replayed in CI.
- Tasks 6–7: Locus → Anchor (bundle `com.anchorhold.anchor`), joystick/routes/GPX removed,
  HoldViewModel + IdeviceLocationEngine + UserDefaultsHoldStore + NetworkWatcher + HoldNotifier,
  pairing dir excluded from backup, LocationEngine.clear reconnects when needed.
- Task 8 (partial): main screen, Settings, Places, Log screen in Russian.

## Blocked on the owner
- Task 0: `winget install GitHub.cli` + `gh auth login`.

## Next steps
1. `gh repo fork ChrisMack32/Locus --fork-name anchor --clone=false`; `git remote add origin …`.
2. Replay TDD in CI (ask owner before first push): push `769d562`/`363135b` (RED) → `e36c179` (GREEN),
   `fca8a0b` (RED) → `24fa2d5`, `1c58b7f` → `8956408`, `93d6c3f` → `23f0599`; then `ad40ec7` (app build).
3. Fix compile errors from CI (app code has never been compiled — Windows host).
4. Task 8 rest: translate SetupFlowView, PairOnDeviceView/Service, LocationEngine and PairingStore error strings.
5. Task 9: README, INSTALL.md (ru), tag v0.1.0 (ask owner before pushing tag).
6. Final whole-branch review (fresh reviewer), then owner's device test (Task 10).
