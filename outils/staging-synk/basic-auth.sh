#!/usr/bin/env bash
set -euo pipefail
CONF=/etc/nginx/conf.d/default.conf
docker exec convers-nginx cp "$CONF" "$CONF.bak-basic-auth"
printf 'Mot de passe staging (tape le tien, il ne s affiche pas) : '
read -rs PASS; echo
HASH=$(docker run --rm httpd:alpine htpasswd -nbB walson "$PASS")
docker exec convers-nginx sh -c "printf '%s\n' '$HASH' > /etc/nginx/.htpasswd-staging"
docker exec convers-nginx sh -c "grep -q 'auth_basic' $CONF || { sed '/server_name test.synk-app.com;/a\    auth_basic \"Staging SYNK\";\n    auth_basic_user_file /etc/nginx/.htpasswd-staging;' $CONF > /tmp/default.conf && cat /tmp/default.conf > $CONF; }"
docker exec convers-nginx nginx -t
docker exec convers-nginx nginx -s reload
echo "OK basic auth actif sur test.synk-app.com, identifiant walson"
