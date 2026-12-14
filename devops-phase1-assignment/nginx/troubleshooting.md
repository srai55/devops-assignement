# NGINX troubleshooting

Start with: `sudo nginx -t`, `sudo tail -f /var/log/nginx/company-app.error.log`, `ss -ltnp`.
Evidence: `../evidence/06-nginx-troubleshooting.txt`.

| Problem | How to check | Root cause (as reproduced) | Fix |
|---|---|---|---|
| Frontend works, API gives 502 | error log: `connect() failed (111: Connection refused)`; `ss -ltn` shows no :5000 | API process stopped | start the API; `Restart=on-failure` in systemd |
| 403 for a page that exists | error log: `(13: Permission denied)`; `namei -l` | file was mode 600 root, nginx worker (www-data) cannot read it | `chmod 644` file, `x` on parent folders |
| Works on localhost, not by domain | `getent hosts`, compare with `curl --resolve` | name pointed to the wrong IP | correct DNS or hosts entry |
| NGINX fails after a config change | `nginx -t` shows file and line | missing `;` | fix it, or roll back with `apply-config.sh` |
| One backend down, other healthy | test `/` and `/api/` separately | only the API was down; each location has its own upstream | restore that backend only |

Other causes worth naming in a review:
- 502: wrong port in `upstream`, or app crashed.
- 403: `deny` rule, or a folder with no index file.
- Domain problem: wrong `server_name`, request caught by another default server, certificate name mismatch.
- Restart failure: port already in use (`ss -ltnp`), missing certificate file; see `journalctl -u nginx`.
