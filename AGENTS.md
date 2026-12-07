# StepUp — rules for coding agents

`CLAUDE.md` is the working memo for this repository. Its newest section is at the top
and is the current direction; it wins over anything older, including older sections of
the same file. Read it first, then the document it links for the area you are touching.

## Always

- Stay inside what the user asked for. In design work, behaviour must not change.
- `strideup.db` and `strideup_prefs` keep their names — renaming them wipes installed
  users' data. Never swap account, database or preference identities to make a test pass.
- No Supabase service-role / `sb_secret_*` key, Google `GOCSPX-*` secret, wallet private
  key or seed phrase in code, bundles, logs or commits.
- This repository is public. Do not write operational numbers, access codes, passwords
  or unpatched attack details into files, logs, issues or artifacts.
- Never show "credited" before the server confirms. Never invent rewards, ownership,
  events, wallet success or a completed integration. Demo data only in demo mode, labelled.
- Shared chrome (header, bottom bar, primary button) comes from the shared components.
  A new route needs an explicit entry in the route policy.
- Never mark an unverified item as done. Keep external blockers separate from work
  that can continue.

## Before you deliver

- `python3 scripts/check-strings.py` · `python3 scripts/check-copy.py` ·
  `python3 tools/check_design_contract.py`
- App: `./gradlew :app:testDebugUnitTest` · Server: `supabase/tests/run.sh` ·
  Workers and web: `npm test` in `attester/`, `contracts/`, `web/`, `coach-worker/`
- Economy numbers changed: `python3 tools/economy_sim/check.py` and
  `python3 scripts/check-economy-twin.py`
