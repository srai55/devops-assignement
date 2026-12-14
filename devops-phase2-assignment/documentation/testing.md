# Testing

## Two levels

| Script | What it does | Changes anything? |
|---|---|---|
| `tests/run-tests.sh` | 73 checks against the running application | only adds a few `test-` rows |
| `run-on-server.sh` | all six assignments and eight failure scenarios, 72 steps; runs the checks after Assignment 5 and again at the end | yes, lab machine only |

```bash
sudo bash scripts/deployment.sh test
```

(The count can be lower, with `SKIP`, on a machine without a network IP.)

## What the checks cover

| Group | Examples |
|---|---|
| Containers | healthy, restart policy, not root, read-only mounts, data on the volume |
| Exposure | only 80 and 443 published; 3000, 5000, 5432 closed; database unreachable from NGINX and frontend |
| API, normal | save and read back, 200 characters, SQL text stored as plain text |
| API, bad input | empty, too long, wrong type, broken JSON, NUL, broken unicode, deep nesting, 2 MB |
| HTTPS | certificate checked (no `-k`), TLS 1.1 refused, redirect, fake `Host`, headers on every response |
| Allowlist | 403 from another IP, fake `X-Forwarded-For`, double slash, `%61dmin`, `../` |
| Secrets | no password, `.env` or key inside the images |

## Rules that make a test trustworthy

- A test must be able to **fail**. I broke nine things on purpose (published the database port, opened
  the allowlist, removed a header, ran as root, and so on) and each was caught.
- "It failed" is not enough: a negative test also checks the **reason** (for example `403 Forbidden`).
- Each run uses a **unique marker**, so old data or old log lines cannot make a check pass.
- In Bash, `! command` is ignored by `set -e`, so "must not contain" checks use an explicit `if`.

## Bugs these tests found

| Bug | Fix |
|---|---|
| A list, string or NUL character as input gave a 500 error | `read_text()` in `backend/app.py` returns 400 |
| A number was accepted as message text | only strings are accepted |
| Broken unicode and very deep JSON gave a 500 error | handled, returns 400 |
| A fake `Host` header changed where HTTP redirected to | redirect uses the fixed name |
