# Working rules for this repo

This repo (`srai55/devops-assignement`) holds every DevOps assignment phase, one folder per phase:
`devops-phase1-assignment/`, `devops-phase2-assignment/`, and so on. New phases go in this repo
only, as a new `devops-phaseN-assignment/` folder, and get a row in the root `README.md`.

## Git workflow

1. **Never commit or push straight to `main` or `dev`.**
2. **Every new feature or assignment gets its own new branch**, created from the latest `dev`
   (`git fetch && git checkout -b <type>/<short-name> origin/dev`). Examples: `feature/step-mode`,
   `assignment-3/networking-report`, `fix/hosts-entry`, `chore/ci`.
3. **Raise the pull request into `dev`, not `main`** (`gh pr create --base dev`). CI must be green.
4. **Merge all the PRs into `dev`.** `main` only changes through a `dev` to `main` release PR.
5. Commit as `srai55` (this repo's local git config already has it). Use clear commit messages in the
   imperative ("Add X", "Fix Y"), one logical change per commit.
6. Do not commit private keys, passwords, tokens, `.env` files or backup archives.

## Rules for every phase

- Keep scripts simple and readable, with a short comment on each step, executable, and starting with
  `set -euo pipefail` (or `set -u` where failures are expected).
- Scripts must be safe to run twice, and must not need manual input.
- Each phase has a README with: environment, how to run, what was tested, what was NOT tested.
- Do not claim something was tested unless it was run. Put real output in `evidence/`.
- Update the requirement table in the phase README when a requirement changes.
- Write lab steps as plain commands, one per line, the way a person would type them on a real server. No
  test helpers (`| has`, `expect`, `refused`), no long `;` chains. Put waits and PASS/FAIL checks on hidden
  `@ ` lines. The walkthrough page is generated from the evidence with `tools/walkthrough_page.py`.

## Before opening a PR

- Run the phase's `sudo ./run-on-server.sh` on the lab server. It must print `All steps passed`.
- Check that the new work is listed in the root `README.md`.

## Lab notes

- Phase 1 lab is reachable at `https://localhost/` (self-signed certificate).
- WSL can drop the `app.company.local` line from `/etc/hosts`. Re-run `nginx/setup-nginx.sh` to restore it.
