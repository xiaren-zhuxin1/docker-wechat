#!/bin/sh
# Run after 10-nginx.sh; adds local bridge routes to the jlesage nginx server.
# The include line is added to /opt/base/etc/nginx/default_site.conf at build time.
set -eu

mkdir -p /var/tmp/nginx
cat > /var/tmp/nginx/wetypex.conf <<'CONF'
location ~ ^/(fit|resolution|im|clip|clip-image|paste|paste-image)$ {
	client_max_body_size 24m;
	proxy_pass http://127.0.0.1:6090;
	proxy_set_header Host $host;
	proxy_set_header X-Real-IP $remote_addr;
	proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
	proxy_set_header X-Forwarded-Proto $scheme;
	proxy_read_timeout 30s;
}
CONF
