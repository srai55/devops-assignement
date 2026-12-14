# DevOps assignments

**Start here: open [index.html](index.html) in a browser.** It is a dashboard with every phase, its
walkthrough, the live app and each assignment.

One repo for all the DevOps assignment phases. Each phase is a self-contained folder with its own
README, scripts, documentation and evidence.

| Phase | Topic | Folder |
|---|---|---|
| 1 | Linux administration, Bash automation, networking, NGINX reverse proxy and HTTPS | [devops-phase1-assignment](devops-phase1-assignment/README.md) |
| 2 | Docker, Docker Compose and NGINX (frontend, API, PostgreSQL) | [devops-phase2-assignment](devops-phase2-assignment/README.md) |

Future phases get their own `devops-phaseN-assignment/` folder next to these.

## Layout of a phase

```
devops-phaseN-assignment/
  README.md          what it is, how to run it, what was tested
  run-on-server.sh   runs the whole phase on a lab server and saves the results
  documentation/     explanations and troubleshooting notes
  evidence/          real command output
  screenshots/       screenshots, with a CHECKLIST.md of what to capture
```

## Working on this repo

The rules are in [CLAUDE.md](CLAUDE.md). Short version: a new branch for every change, a pull request
into `dev`, then `dev` is released to `main`. CI runs on every pull request (script syntax, compose
file check, no committed secrets).

Run a phase on a lab server (Ubuntu 24.04, WSL2 or a VM), for example:

```bash
cd devops-phase1-assignment && sudo ./run-on-server.sh
```

No keys, passwords, tokens or backup archives are committed. See `.gitignore`.
