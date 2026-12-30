#!/usr/bin/env bash
# Basic auth sur le seul bloc HTTPS test.synk-app.com du conteneur convers-nginx.
# Le bloc de redirection test-api + test ne doit pas porter l'auth, sinon le
# site répond 307 sans jamais demander de mot de passe. Diagnostic d'abord,
# insertion vérifiée, rollback si nginx refuse.
set -uo pipefail
CONF=/etc/nginx/conf.d/default.conf
C=convers-nginx
EXACT='server_name[[:space:]]+test\.synk-app\.com[[:space:]]*;'

echo "== Diagnostic =="
docker exec "$C" grep -nE "server_name|auth_basic" "$CONF" || { echo "ECHEC: aucun server_name dans $CONF"; exit 1; }

if ! docker exec "$C" grep -qE "$EXACT" "$CONF"; then
  echo "ECHEC: bloc server_name test.synk-app.com seul introuvable, rien touche"
  exit 1
fi

printf 'Mot de passe staging (tape le tien, il ne s affiche pas) : '
read -rs PASS; echo
[ -n "$PASS" ] || { echo "ECHEC: mot de passe vide"; exit 1; }
HASH=$(docker run --rm httpd:alpine htpasswd -nbB walson "$PASS") || { echo "ECHEC: htpasswd"; exit 1; }

docker exec "$C" cp "$CONF" "$CONF.bak-basic-auth" || { echo "ECHEC: sauvegarde"; exit 1; }
printf '%s\n' "$HASH" | docker exec -i "$C" sh -c 'cat > /etc/nginx/.htpasswd-staging' || { echo "ECHEC: ecriture htpasswd"; exit 1; }

# Retire l'auth du bloc de redirection, puis insere dans le seul bloc dont
# server_name est exactement test.synk-app.com. Ecrit par cat > pour
# respecter le bind mount, sed -i y echoue en Resource busy.
docker exec "$C" sh -c "
awk '
  /server_name[^;]*test-api\\.synk-app\\.com[^;]*test\\.synk-app\\.com/ { drop=1; print; next }
  drop && /^[[:space:]]*auth_basic/ { next }
  drop && !/^[[:space:]]*auth_basic/ { drop=0 }
  /server_name[[:space:]]+test\\.synk-app\\.com[[:space:]]*;/ && !done {
    print
    print \"    auth_basic \\\"Staging SYNK\\\";\"
    print \"    auth_basic_user_file /etc/nginx/.htpasswd-staging;\"
    done=1; skip=1; next
  }
  skip && /^[[:space:]]*auth_basic/ { next }
  skip && !/^[[:space:]]*auth_basic/ { skip=0 }
  { print }
' $CONF > /tmp/default.conf.new && cat /tmp/default.conf.new > $CONF
" || { echo "ECHEC: transformation"; docker exec "$C" sh -c "cat $CONF.bak-basic-auth > $CONF"; exit 1; }

echo "== Verification conf =="
docker exec "$C" grep -nE "server_name|auth_basic" "$CONF"

# L'auth doit etre apres le bloc exact et avant le server_name suivant,
# et absente du bloc de redirection.
if ! docker exec "$C" awk '
  /server_name[^;]*test-api\.synk-app\.com[^;]*test\.synk-app\.com/ { bloc="redir"; next }
  /server_name[[:space:]]+test\.synk-app\.com[[:space:]]*;/ { bloc="exact"; next }
  /server_name/ { bloc="autre" }
  /^[[:space:]]*auth_basic[[:space:]]/ { if (bloc=="exact") ok=1; else bad=1 }
  END { exit !(ok && !bad) }
' "$CONF"; then
  echo "ECHEC: auth pas uniquement dans le bloc exact, rollback"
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
if [ "$CODE" = "401" ]; then
  echo "OK basic auth actif, identifiant walson, reponse locale sans mot de passe: HTTP 401"
else
  echo "ECHEC: reponse locale HTTP $CODE, 401 attendu, conf en place mais auth non effective"
  exit 1
fi
