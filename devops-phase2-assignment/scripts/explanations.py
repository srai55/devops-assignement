"""Plain-English explanations shown on lab-walkthrough.html.

build-walkthrough.py looks each step up here by its title (the "# ..." line in
evidence/server-results/*.txt). The commands and outputs on the page always come
from the real run; this file only adds the "what is happening and why" text.

If a step has no entry here the page simply shows it without the blue box.
"""

# Longer intro per section, keyed by the evidence file prefix.
INTRO = {
    "00": "Before anything else we record the machine and the tool versions, so a reviewer knows what this was run on.",
    "01": "The brief: containerise a frontend and a backend with Dockerfiles. Both use multi-stage builds so the final image holds only what it needs to run, and both run as a normal user, not root. Then we break a container on purpose and read its logs to find out why.",
    "02": "The brief: connect containers over a user-defined network and keep database data in a volume. Containers find each other by name through Docker's built-in DNS. The volume is the key idea: containers are disposable, the data must not be.",
    "03": "The brief: describe the whole stack in one docker-compose.yml. Four services (frontend, backend, database, NGINX), health checks, start order, and two networks so the database is never reachable from the public side.",
    "04": "The brief: NGINX is the only container with published ports. It sends / to the frontend and /api/ to the backend, adds the real client IP in headers, writes its own logs and shows friendly error pages.",
    "05": "The brief: serve everything over HTTPS, add security headers, limit request size, restrict an admin path by IP, and make configuration changes safe: test first, reload, and roll back automatically if anything breaks.",
    "06": "One script that checks the running application end to end: containers healthy, ports, redirects, headers, API, database, logs. If any check fails the script exits with an error.",
}
FAILURE_INTRO = "A failure created on purpose, then diagnosed from logs and status, then fixed and re-checked. The pattern is always: break it, investigate, fix, verify."

# Per-step explanation, keyed by the exact step title.
HOW = {
    "Which machine and which versions": [
        "Operating system, Docker and Compose versions are written down so the results can be reproduced.",
    ],
    # --- Assignment 1
    "Both images build (multi-stage)": [
        "A multi-stage build compiles or installs in a first stage and copies only the result into a small final stage. Build tools never reach the final image.",
        "Result: smaller images and a smaller attack surface.",
    ],
    "Image sizes": [
        "Smaller images pull faster and contain less that can be attacked. The base images here are the alpine variants.",
    ],
    "Challenge: a backend without its settings exits": [
        "The backend reads its database settings from environment variables. Started without them it refuses to run, by design.",
        "A container whose main process exits stops, so docker ps -a shows Exited (1).",
    ],
    "Investigate: the log and exit code give the reason": [
        "First place to look for any container problem: docker logs for the message, docker inspect for the exit code.",
        "Exit code 1 means the app stopped itself with an error; the log line names the missing variables.",
    ],
    "Fix: with settings, a port and a restart policy it runs": [
        "-e passes the settings, -p publishes a port (bound to 127.0.0.1 so only this machine can use it), --restart unless-stopped brings it back after a crash or reboot.",
    ],
    "The frontend runs on its own and is healthy": [
        "HEALTHCHECK in the Dockerfile lets Docker test the app itself, not just whether the process exists. healthy means that test passes.",
    ],
    "Neither app runs as root": [
        "Both images create and switch to an unprivileged user. If an attacker gets into the app, they do not own the container.",
    ],
    "Status, logs, resource use": [
        "The three everyday commands: docker ps (state), docker logs (what it said), docker stats (CPU and memory right now).",
    ],
    "Stop, start, restart, remove": [
        "Stop sends a polite signal then kills; restart does both; remove deletes the container but not the image or any volume.",
    ],
    "Images push to a registry (local practice registry; Docker Hub: deployment.sh push)": [
        "Tag the image with the registry address, then push. Here a local registry:2 container acts as the registry so no account is needed.",
        "For real Docker Hub use scripts/deployment.sh push after docker login. That step was not run in this lab.",
    ],
    # --- Assignment 2
    "Create a network and a volume": [
        "A user-defined network gives containers DNS by name. A named volume is storage managed by Docker that outlives any container.",
    ],
    "PostgreSQL runs without a published port": [
        "No -p on the database. Only containers on the same network can reach it. Nothing outside the machine can even try.",
    ],
    "Backend and frontend run on the same network": [
        "Being on the same user-defined network is what lets them talk by name.",
    ],
    "Frontend reaches backend by name; backend reaches the database": [
        "Addresses are names such as backend and db, not IPs. IPs change when a container is recreated, names do not.",
    ],
    "Docker DNS turns a container name into an IP": [
        "Docker runs a small DNS server (127.0.0.11) inside every user-defined network. getent hosts shows the answer it gives.",
    ],
    "Save a record": [
        "A real row is written through the API into PostgreSQL. We need something to lose, to prove the volume works.",
    ],
    "The database container is removed and recreated": [
        "docker rm -f destroys the container completely. The new one is a fresh container using the same image and the same volume.",
    ],
    "The record is still there, because it lives in the volume": [
        "The data directory is mounted from the volume, so it was never inside the container. This is the whole reason volumes exist.",
    ],
    "Disconnected from the network, the database is unreachable (503)": [
        "docker network disconnect removes the database from the network. The backend cannot resolve it and the health endpoint answers 503, not a crash.",
    ],
    "Connected again, it works": [
        "docker network connect puts it back, with the alias restored. No restart of the backend was needed.",
    ],
    "Backend starts while the database is down: it stays up but is not ready": [
        "The backend does not crash when the database is missing. It reports not ready (503) and keeps retrying. That is the behaviour an orchestrator needs.",
    ],
    "Database starts: the backend recovers by itself": [
        "Once the database answers, the next health check passes. Start order stops mattering.",
    ],
    "Bridge network (own IP) compared with host network (the machine's IPs)": [
        "Bridge: the container has its own IP and port mapping. Host: it shares the machine's network directly, with no isolation.",
        "Use host only when you must. Bridge is the safe default.",
    ],
    "Clean up the manual containers": [
        "The manual experiments are removed so Compose starts from a clean state.",
    ],
    # --- Assignment 3
    "The Compose file is valid": [
        "docker compose config reads the file, fills in the .env values and prints the result. A typo is caught here, before anything starts.",
    ],
    "All four services start and become healthy": [
        "depends_on with condition: service_healthy makes each service wait until the one it needs is really ready, not just started.",
        "Two networks: frontnet (NGINX, frontend, backend) and an internal backnet (backend, database). The database cannot reach, or be reached from, outside.",
    ],
    "Data survives removing and recreating everything": [
        "docker compose down removes every container and the networks; up creates them again. The pgdata volume is left alone, so the record is still there.",
    ],
    "Updating the backend leaves the other containers alone": [
        "Rebuild and up -d for one service replaces only that container. Compose compares what is running with what is defined and touches only what changed.",
    ],
    # --- Assignment 4
    "Only NGINX publishes ports": [
        "docker ps shows ports only on the NGINX container (80 and 443). Frontend, backend and database have none.",
    ],
    "Frontend through NGINX": [
        "NGINX proxies location / to the frontend container by its service name.",
    ],
    "API through NGINX": [
        "location /api/ is proxied to the backend. The browser only ever sees one address, so there is no CORS problem.",
    ],
    "Client IP and headers reach the backend": [
        "Behind a proxy the backend would see NGINX's IP. X-Real-IP and X-Forwarded-For carry the real client address through.",
    ],
    "Separate access and error logs": [
        "Access log: every request. Error log: what went wrong. Keeping them apart makes troubleshooting faster.",
    ],
    "Custom 503 page (maintenance mode)": [
        "When the upstream is down NGINX serves its own friendly page instead of a bare error. Dropping a file into place switches maintenance mode on.",
    ],
    # --- Assignment 5
    "HTTP is redirected to HTTPS": [
        "Port 80 only answers with a 301 to the https address. Nothing is served in clear text.",
    ],
    "Security headers, and no version number": [
        "Strict-Transport-Security, X-Content-Type-Options, X-Frame-Options, Referrer-Policy and Content-Security-Policy headers tell the browser to behave safely. server_tokens off hides the NGINX version so it is not advertised.",
    ],
    "The certificate is for the right name and not expired": [
        "openssl reads the certificate: subject name, issuer and dates. Here it is self-signed on purpose, so a browser warns. A real deployment uses a trusted CA such as Let's Encrypt.",
    ],
    "A 2 MB request is refused (limit 1 MB)": [
        "client_max_body_size 1m stops oversized uploads at the door. NGINX answers 413 before the request reaches the app.",
    ],
    "Admin endpoint works from an allowed IP": [
        "location /api/admin includes an allowlist file: it allows 127.0.0.1 and the Docker host address and ends with deny all.",
    ],
    "Admin endpoint is 403 from another IP": [
        "The same request from a different source address gets 403 Forbidden. That is the deny rule working.",
    ],
    "The config is valid": [
        "nginx -t checks syntax without touching the running server. Always run it before a reload.",
    ],
    "A config with a syntax error is rejected and rolled back": [
        "apply-nginx.sh keeps a backup, tests the new file and, if the test fails, puts the old file back. The site never went down.",
    ],
    "A valid config that breaks the site is also rolled back": [
        "Passing nginx -t is not enough: a file can be valid and still wrong. The script reloads and then calls the site. If that check fails, it rolls back.",
    ],
    "A missing file changes nothing": [
        "If the file you point it at does not exist, the script stops before touching anything.",
    ],
    # --- Tests
    "All tests pass": [
        "tests/run-tests.sh is the quick answer to: is everything healthy right now? Non-zero exit if any check fails, so it can run in CI or a cron job.",
    ],
    "All tests pass again": [
        "The same suite, run after all eight failures. It proves every fix really restored normal behaviour.",
    ],
    # --- Failures
    "Break: stopping the frontend gives 502": [
        "502 Bad Gateway means NGINX is fine but cannot get an answer from the service behind it.",
    ],
    "Investigate: status and logs": [
        "Which container is not running, and what did it say last? Start from docker ps -a, then docker logs.",
    ],
    "Fix and verify": [
        "Apply the smallest fix, then prove it with the same request that failed before.",
    ],
    "Break: NGINX points to the wrong port": [
        "The backend is healthy but NGINX forwards to 5001 instead of 5000. The error log says connection refused.",
    ],
    "Investigate: backend is healthy, NGINX says connection refused on 5001": [
        "Check the backend directly first. If it works there, the fault is between NGINX and it, which means the proxy config.",
    ],
    "Break: database recreated on the wrong volume, data is gone": [
        "The new database container mounted a different volume, so PostgreSQL started empty. The old data was never deleted, just not attached.",
    ],
    "Investigate: another volume is mounted, the old one still exists": [
        "docker inspect shows which volume a container uses; docker volume ls shows the old one is still there.",
    ],
    "Fix and verify: the data is back": [
        "Mount the original volume again and the records reappear. This is why volumes have fixed names.",
    ],
    "Break: backend removed from the front network": [
        "NGINX can no longer resolve the backend name, so the API fails even though the backend is running.",
    ],
    "Investigate: DNS and network membership": [
        "Does the name resolve from NGINX? Which networks is the container on? Both answers come from the Docker CLI.",
    ],
    "Fix: recreate so it rejoins with its service name": [
        "Recreating the service via Compose puts it back on the right networks with the right alias.",
    ],
    "Break: a wrong password gives 503": [
        "The database is running and the name resolves, but the credentials are rejected, so the backend reports not ready.",
    ],
    "Investigate: database ready, name resolves, password rejected": [
        "Work down the chain: is it up, can I reach it, can I log in. The first failing question is the cause.",
    ],
    "Break: an empty required setting makes it restart again and again": [
        "The app exits because a setting is empty; the restart policy starts it again; it exits again. That is a restart loop.",
    ],
    "Investigate: restart count, exit code, logs": [
        "RestartCount climbing and a non-zero exit code confirm the loop; the log line gives the cause.",
    ],
    "Second cause to know: killed for using too much memory (exit 137)": [
        "Exit 137 is 128 plus signal 9: the kernel killed the process. With a memory limit this means out of memory, not a code bug.",
    ],
    "Break: ports bound to 127.0.0.1 only": [
        "A published port bound to 127.0.0.1 answers only on the machine itself. Another computer cannot connect, even though everything is running.",
    ],
    "Investigate: what is listening, and where": [
        "ss -tlnp (or docker port) shows the address each port is bound to. 127.0.0.1 versus 0.0.0.0 is the whole answer.",
    ],
    "Fix and verify on the machine's real IP": [
        "Publish on 0.0.0.0 and test through the machine's real address, not localhost. In a cloud setup the security group must also allow the port.",
    ],
    "Break: a key that does not match the certificate": [
        "A new certificate with the old key: NGINX cannot load the pair and refuses to start.",
    ],
    "Investigate: restart loop, and the log gives the reason": [
        "The NGINX container keeps restarting and its log says the key values do not match. Compare the certificate and key public values to confirm.",
    ],
}
