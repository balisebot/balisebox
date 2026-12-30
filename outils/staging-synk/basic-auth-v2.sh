#!/usr/bin/env bash
# Basic auth sur le seul bloc test.synk-app.com du conteneur convers-nginx.
# Diagnostic d'abord, insertion vérifiée, rollback si nginx refuse.
set -uo pipefail
CONF=/etc/nginx/conf.d/default.conf
C=convers-nginx

echo "== Diagnostic =="
docker exec "$C" grep -n "server_name" "$CONF" || { echo "ECHEC: aucun server_name dans $CONF"; exit 1; }
docker exec "$C" grep -n "auth_basic" "$CONF" || echo "(aucun auth_basic pour l'instant)"

if docker exec "$C" grep -A3 "test\.synk-app\.com" "$CONF" | grep -q "auth_basic"; then
  echo "DEJA EN PLACE: auth_basic présent près du bloc staging, rien à faire."
  docker exec "$C" nginx -t && docker exec "$C" nginx -s reload
  exit 0
fi

printf 'Mot de passe staging (tape le tien, il ne s affiche pas) : '
read -rs PASS; echo
[ -n "$PASS" ] || { echo "ECHEC: mot de passe vide"; exit 1; }
HASH=$(docker run --rm httpd:alpine htpasswd -nbB walson "$PASS") || { echo "ECHEC: htpasswd"; exit 1; }

docker exec "$C" cp "$CONF" "$CONF.bak-basic-auth" || { echo "ECHEC: sauvegarde"; exit 1; }
printf '%s\n' "$HASH" | docker exec -i "$C" sh -c 'cat > /etc/nginx/.htpasswd-staging' || { echo "ECHEC: ecriture htpasswd"; exit 1; }

# Insertion apres la ligne server_name qui contient test.synk-app.com,
# ecrite par cat > pour respecter le bind mount (sed -i y echoue).
docker exec "$C" sh -c "
awk '/server_name[^;]*test\\.synk-app\\.com/ && !done {
       print; print \"    auth_basic \\\"Staging SYNK\\\";\";
       print \"    auth_basic_user_file /etc/nginx/.htpasswd-staging;\"; done=1; next }
     { print }' $CONF > /tmp/default.conf.new && cat /tmp/default.conf.new > $CONF
" || { echo "ECHEC: insertion"; exit 1; }

if ! docker exec "$C" grep -A3 "test\.synk-app\.com" "$CONF" | grep -q "auth_basic"; then
  echo "ECHEC: insertion non retrouvee dans la conf, rollback"
  docker exec "$C" sh -c "cat $CONF.bak-basic-auth > $CONF"
  exit 1
fi

if ! docker exec "$C" nginx -t; then
  echo "ECHEC: nginx -t refuse, rollback"
  docker exec "$C" sh -c "cat $CONF.bak-basic-auth > $CONF"
  docker exec "$C" nginx -t
  exit 1
fi
docker exec "$C" nginx -s reload || { echo "ECHEC: reload"; exit 1; }
sleep 1
CODE=$(curl -sk -o /dev/null -w '%{http_code}' --resolve test.synk-app.com:443:127.0.0.1 https://test.synk-app.com/ || echo 000)
echo "OK basic auth actif, identifiant walson, reponse locale sans mot de passe: HTTP $CODE (401 attendu)"
