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
location ~ ^/(fit|resolution|im|clip|clip-image|paste|paste-image|vnc-password)$ {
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

# Serve the generated web certificate so users can import it into the OS trust
# store and get rid of the self-signed warning (mirrors the native /ca.crt).
cat > /var/tmp/nginx/wetypex-cert.conf <<'CONF'
location = /ca.crt {
	auth_request off;
	default_type application/x-x509-ca-cert;
	alias /config/certs/web-fullchain.pem;
}
CONF

# Keep the same private-network exposure policy as the native Caddy setup.
# Set WETY_ALLOW_PUBLIC=1 only when the host firewall / upstream proxy already
# provides equivalent access control.
# jlesage's nginx is built --without-http_access_module, so use the rewrite
# module's server-level `if` instead of allow/deny.
if [ "${WETY_ALLOW_PUBLIC:-0}" = "1" ]; then
    echo "# public access enabled via WETY_ALLOW_PUBLIC=1" > /var/tmp/nginx/wetypex-access.conf
else
    cat > /var/tmp/nginx/wetypex-access.conf <<'CONF'
if ($remote_addr !~ "^(127\.|10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|::1$|::ffff:127\.0\.0\.1$|fd[0-9a-fA-F]{2}:)") {
    return 403;
}
CONF
fi
