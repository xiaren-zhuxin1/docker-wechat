#!/bin/sh
# Run after 10-nginx.sh; adds local bridge routes to the jlesage nginx server.
# The include line is added to /opt/base/etc/nginx/default_site.conf at build time.
set -eu

mkdir -p /var/tmp/nginx
CLIP_PORT="${WECHAT_WEB_CLIP_PORT:-${WECHAT_CLIP_PORT:-6090}}"
case "$CLIP_PORT" in
    ''|*[!0-9]*) echo "invalid WECHAT_WEB_CLIP_PORT=$CLIP_PORT, using 6090" >&2; CLIP_PORT=6090 ;;
esac
cat > /var/tmp/nginx/wetypex.conf <<'CONF'
location ~ ^/(fit|resolution|im|clip|clip-image|paste|paste-image)$ {
	client_max_body_size 24m;
	proxy_pass http://127.0.0.1:__CLIP_PORT__;
	proxy_set_header Host $host;
	proxy_set_header X-Real-IP $remote_addr;
	proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
	proxy_set_header X-Forwarded-Proto $scheme;
	proxy_read_timeout 30s;
}
CONF
sed -i "s/__CLIP_PORT__/${CLIP_PORT}/g" /var/tmp/nginx/wetypex.conf
