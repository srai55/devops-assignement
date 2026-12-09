# Working rules for this repo

This is the DevOps Phase 1 assignment repo (`srai55/devops-assignement`). Follow these rules for every change.

## Git workflow

1. **Never commit or push straight to `main` or `dev`.**
2. **Every new feature or assignment gets its own new branch**, created from the latest `dev`
   (`git fetch && git checkout -b <type>/<short-name> origin/dev`). Examples: `feature/step-mode`,
   `assignment-3/networking-report`, `fix/hosts-entry`.
3. **Raise the pull request into `dev`, not `main`** (`gh pr create --base dev`).
4. **Merge all the PRs into `dev`.** `main` only changes when the user asks for it, through a `dev` to `main` PR.
5. Commit as `srai55` (this repo's local git config already has it). Use clear commit messages.
6. Do not commit private keys, passwords, tokens or backup archives.

## Before opening a PR

- Run `sudo ./run-on-server.sh` on the lab server (Ubuntu 24.04, WSL2 or a VM). It must print `All steps passed`.
- Keep scripts simple and readable, with a short comment on each step, and keep them executable.
- If a change affects a requirement, update the checklist table in `README.md`.

## Lab notes

- The lab is reachable at `https://localhost/` (self-signed certificate).
- WSL can drop the `app.company.local` line from `/etc/hosts`. Re-run `nginx/setup-nginx.sh` to restore it.
