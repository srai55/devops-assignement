# Who may open /api/admin. Everyone else gets 403.
allow 127.0.0.1;
allow 172.28.0.1;     # the Docker host, as NGINX sees it on frontnet
deny  all;
