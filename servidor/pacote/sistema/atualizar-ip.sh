#!/bin/bash
# Atualiza o endereco do servidor Headwind MDM para o IP atual (ou o IP passado como argumento):
# o base.url do ROOT.xml e os links de download no banco (agente, apps, papel de parede).
# Uso: atualizar-ip.sh [IP] [--sem-reiniciar]
CONF=/var/lib/tomcat9/conf/Catalina/localhost/ROOT.xml
IP="$1"
if [ -z "$IP" ]; then
  for i in $(seq 1 15); do
    IP=$(ip -4 route get 1.1.1.1 2>/dev/null | grep -oP 'src \K[0-9.]+')
    [ -n "$IP" ] && break; sleep 2
  done
fi
[ -z "$IP" ] && { echo "Nao foi possivel detectar o IP"; exit 1; }
# Keep the port the server already uses
PORTA=$(grep -oP 'name="base.url" value="https?://[^":/]+:\K[0-9]+' "$CONF")
PORTA=${PORTA:-8080}

MUDOU=0
ATUAL=$(grep -oP 'name="base.url" value="http://\K[0-9.a-z]+' "$CONF")
if [ "$ATUAL" = "$IP" ]; then
  echo "IP ja configurado: $IP"
else
  cp "$CONF" "$CONF.bak"
  sed -i -E \
    -e "s|(name=\"base.url\" value=\")[^\"]*|\1http://$IP:$PORTA|" \
    -e "s|(name=\"swagger.host\" value=\")[^\"]*|\1$IP:$PORTA|" \
    "$CONF"
  echo "Servidor atualizado: $ATUAL -> $IP"
  MUDOU=1
fi

# Download links pointing to a private address (or the emulator's 10.0.2.2) follow the server:
# a phone can only download the agent and the apps from an address it can reach.
PSQL=(runuser -u postgres -- psql -d hmdm -X -q)
for i in $(seq 1 30); do "${PSQL[@]}" -Atc "select 1" >/dev/null 2>&1 && break; sleep 2; done
if "${PSQL[@]}" -Atc "select 1" >/dev/null 2>&1; then
  RE='^https?://(10\.0\.2\.2|localhost|127\.0\.0\.1|192\.168\.[0-9.]+|10\.[0-9.]+|172\.(1[6-9]|2[0-9]|3[01])\.[0-9.]+)(:[0-9]+)?/files/'
  REP="http://$IP:$PORTA/files/"
  TOTAL=0
  for tc in applicationversions.url applicationversions.urlarm64 applicationversions.urlarmeabi \
            configurations.backgroundimageurl configurations.launcherurl settings.backgroundimageurl \
            uploadedfiles.externalurl configurationfiles.externalurl; do
    t=${tc%.*}; c=${tc#*.}
    n=$(echo "WITH u AS (UPDATE $t SET $c = regexp_replace($c, :'re', :'rep')
                         WHERE $c ~ :'re' AND regexp_replace($c, :'re', :'rep') <> $c RETURNING 1)
              SELECT count(*) FROM u;" | "${PSQL[@]}" -At -v re="$RE" -v rep="$REP" 2>/dev/null || echo 0)
    TOTAL=$((TOTAL + ${n:-0}))
  done
  if [ "$TOTAL" -gt 0 ]; then echo "$TOTAL links de download atualizados para $REP"; else echo "Links de download ja apontam para $REP"; fi
else
  echo "Banco de dados indisponivel: links de download nao conferidos"
fi

if [ $MUDOU = 1 ] && [ "$2" != "--sem-reiniciar" ] && systemctl is-active -q tomcat9; then
  systemctl restart tomcat9; echo "Tomcat reiniciado"
fi
exit 0
