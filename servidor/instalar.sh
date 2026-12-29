#!/bin/bash
# Nardini MDM - instalador automatico do Headwind MDM com o painel e o agente Nardini.
#
# Instala num Ubuntu (22.04 ou mais novo) ou Debian 12: Java 17, PostgreSQL, Tomcat 9,
# Headwind MDM, o painel Nardini (/painel) e restaura as configuracoes, apps e arquivos
# do pacote. Os links dos APKs e do papel de parede passam a apontar para este servidor.
#
# Uso:
#   sudo ./instalar.sh [opcoes]
#
# Opcoes:
#   --endereco ENDERECO   IP fixo ou dominio que os celulares usam (padrao: IP desta maquina)
#   --porta PORTA         porta do painel e do servidor (padrao: 8080)
#   --sem-dados           instalacao limpa, sem restaurar configuracoes/apps (login admin/admin)
#   --substituir          apaga uma instalacao anterior do Headwind nesta maquina (banco e Tomcat)
#   --ip-dinamico         atualiza o endereco sozinho quando o IP da maquina mudar (para teste)
#   --abrir-firewall      libera as portas no firewall (ufw), se ele estiver ativo
#   -y                    nao pergunta nada
set -euo pipefail

AQUI="$(cd "$(dirname "$0")" && pwd)"
PAC="$AQUI/pacote"
T=/var/lib/tomcat9
TOMCAT_PADRAO=9.0.123
PORTA=8080; ENDERECO=""; SEM_DADOS=0; SUBSTITUIR=0; IP_DINAMICO=0; FIREWALL=0; SIM=0
LOG=/var/log/nardini-instalador.log

msg()   { echo -e "\n\033[1;36m==> $*\033[0m"; }
ok()    { echo -e "\033[0;32m    $*\033[0m"; }
aviso() { echo -e "\033[0;33m    $*\033[0m"; }
erro()  { echo -e "\033[0;31m\nERRO: $*\033[0m" >&2; echo "    Detalhes em $LOG" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --endereco) ENDERECO="${2:-}"; shift 2 ;;
    --porta) PORTA="${2:-}"; shift 2 ;;
    --sem-dados) SEM_DADOS=1; shift ;;
    --substituir) SUBSTITUIR=1; shift ;;
    --ip-dinamico) IP_DINAMICO=1; shift ;;
    --abrir-firewall) FIREWALL=1; shift ;;
    -y|--sim) SIM=1; shift ;;
    -h|--ajuda) sed -n '2,22p' "$0"; exit 0 ;;
    *) echo "Opcao desconhecida: $1 (veja --ajuda)"; exit 1 ;;
  esac
done

[ "$(id -u)" = 0 ] || { echo "Rode como root:  sudo ./instalar.sh"; exit 1; }
[ -f "$PAC/sistema/ROOT.war" ] || { echo "A pasta 'pacote' nao esta ao lado do instalar.sh"; exit 1; }
[[ "$PORTA" =~ ^[0-9]+$ ]] || { echo "Porta invalida: $PORTA"; exit 1; }
. /etc/os-release
[[ "${ID:-}" == ubuntu || "${ID:-}" == debian || "${ID_LIKE:-}" == *debian* ]] || { echo "Este instalador e para Ubuntu ou Debian."; exit 1; }
: > "$LOG"
SYSTEMD=0; [ -d /run/systemd/system ] && SYSTEMD=1
TOMCAT_VERSAO=$(grep -oP '^tomcat=\K[0-9.]+' "$PAC/versao.txt" 2>/dev/null || echo "$TOMCAT_PADRAO")

if [ -z "$ENDERECO" ]; then
  ENDERECO=$( (ip -4 route get 1.1.1.1 2>/dev/null | grep -oP 'src \K[0-9.]+') || (hostname -I 2>/dev/null | awk '{print $1}') || true)
  [ -n "$ENDERECO" ] || { echo "Nao consegui descobrir o IP. Use --endereco IP_OU_DOMINIO"; exit 1; }
fi
BASE="http://$ENDERECO:$PORTA"

echo
echo "  Nardini MDM - instalador"
echo "  ------------------------"
echo "  Endereco do servidor : $BASE"
echo "  Painel               : $BASE/painel/"
echo "  Dados                : $([ $SEM_DADOS = 1 ] && echo 'instalacao limpa' || echo "restaurar do pacote ($(grep -oP '^gerado_em=\K.*' "$PAC/versao.txt" 2>/dev/null || echo '?'))")"
echo "  Sistema              : ${PRETTY_NAME:-$ID} $([ $SYSTEMD = 1 ] && echo '(systemd)' || echo '(sem systemd)')"
if [ $SIM = 0 ]; then
  read -r -p "  Continuar? [S/n] " r
  [[ "${r:-S}" =~ ^[Nn] ]] && exit 0
fi

# --- instalacao anterior -------------------------------------------------------------------
EXISTE_DB=0
if command -v psql >/dev/null 2>&1 && runuser -u postgres -- psql -Atc "select 1 from pg_database where datname='hmdm'" 2>/dev/null | grep -q 1; then EXISTE_DB=1; fi
if { [ $EXISTE_DB = 1 ] || [ -d "$T/webapps" ]; } && [ $SUBSTITUIR = 0 ]; then
  echo
  echo "  Ja existe uma instalacao do Headwind nesta maquina."
  echo "  Rode de novo com --substituir para apaga-la e instalar por cima."
  exit 1
fi

# --- pacotes -------------------------------------------------------------------------------
msg "Instalando Java 17, PostgreSQL e ferramentas (pode demorar alguns minutos)"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q >>"$LOG" 2>&1 || erro "apt-get update falhou (sem internet?)"
if ! apt-cache show aapt >/dev/null 2>&1 && [ "$ID" = ubuntu ]; then
  apt-get install -y -q software-properties-common >>"$LOG" 2>&1 && add-apt-repository -y universe >>"$LOG" 2>&1 && apt-get update -q >>"$LOG" 2>&1
fi
apt-get install -y -q openjdk-17-jre-headless postgresql curl ca-certificates unzip aapt iproute2 openssl >>"$LOG" 2>&1 \
  || erro "nao consegui instalar os pacotes"
JAVA_HOME=$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")
ok "Java em $JAVA_HOME, $(psql --version | head -1)"

# --- PostgreSQL ----------------------------------------------------------------------------
msg "Preparando o banco de dados"
if [ $SYSTEMD = 1 ]; then
  systemctl enable --now postgresql >>"$LOG" 2>&1
else
  pg_lsclusters -h | while read -r ver name _; do pg_ctlcluster "$ver" "$name" start >>"$LOG" 2>&1 || true; done
fi
for i in $(seq 1 30); do runuser -u postgres -- psql -Atc "select 1" >/dev/null 2>&1 && break; sleep 1; [ "$i" = 30 ] && erro "o PostgreSQL nao iniciou"; done

if [ $SUBSTITUIR = 1 ]; then
  if [ $SYSTEMD = 1 ]; then systemctl stop tomcat9 >>"$LOG" 2>&1 || true; else pkill -u tomcat -f catalina >>"$LOG" 2>&1 || true; fi
  sleep 2
fi
DBPASS=$(openssl rand -hex 16)
runuser -u postgres -- psql -v ON_ERROR_STOP=1 >>"$LOG" 2>&1 <<SQL || erro "nao consegui criar o banco"
DROP DATABASE IF EXISTS hmdm;
DROP ROLE IF EXISTS hmdm;
CREATE ROLE hmdm LOGIN PASSWORD '$DBPASS';
CREATE DATABASE hmdm OWNER hmdm;
SQL
ok "banco hmdm criado"

PSQL_HMDM=(env PGPASSWORD="$DBPASS" psql -h 127.0.0.1 -U hmdm -d hmdm -q)
if [ $SEM_DADOS = 0 ] && [ -f "$PAC/banco/hmdm.sql.gz" ]; then
  msg "Restaurando configuracoes, apps e dispositivos"
  # \restrict lines only exist in dumps from newer pg_dump versions; older psql does not know them
  gunzip -c "$PAC/banco/hmdm.sql.gz" | grep -v -E '^\\(un)?restrict ' | "${PSQL_HMDM[@]}" >>"$LOG" 2>&1 || true
  N=$("${PSQL_HMDM[@]}" -Atc "select count(*) from configurations" 2>>"$LOG" || echo 0)
  [ "${N:-0}" -gt 0 ] || erro "a restauracao do banco falhou"
  ok "$N configuracoes, $("${PSQL_HMDM[@]}" -Atc "select count(*) from applications") aplicativos, $("${PSQL_HMDM[@]}" -Atc "select count(*) from devices") dispositivos"

  # Links to the old server (emulator, localhost or private IPs) now point to this server
  RE='^https?://(10\.0\.2\.2|localhost|127\.0\.0\.1|192\.168\.[0-9.]+|10\.[0-9.]+|172\.(1[6-9]|2[0-9]|3[01])\.[0-9.]+)(:[0-9]+)?/files/'
  TOTAL=0
  for tc in applicationversions.url applicationversions.urlarm64 applicationversions.urlarmeabi \
            configurations.backgroundimageurl configurations.launcherurl settings.backgroundimageurl \
            uploadedfiles.externalurl configurationfiles.externalurl; do
    t=${tc%.*}; c=${tc#*.}
    n=$(echo "WITH u AS (UPDATE $t SET $c = regexp_replace($c, :'re', :'rep') WHERE $c ~ :'re' RETURNING 1) SELECT count(*) FROM u;" \
        | "${PSQL_HMDM[@]}" -At -v re="$RE" -v rep="$BASE/files/" 2>>"$LOG" || echo 0)
    TOTAL=$((TOTAL + ${n:-0}))
  done
  ok "$TOTAL links atualizados para $BASE/files/"
fi

# --- Tomcat --------------------------------------------------------------------------------
msg "Instalando o Tomcat $TOMCAT_VERSAO"
id tomcat >/dev/null 2>&1 || useradd -r -U -d "$T" -s /usr/sbin/nologin tomcat
if [ -d "$T" ]; then mv "$T" "$T.antigo.$(date +%s)"; aviso "instalacao anterior movida para $T.antigo.*"; fi
mkdir -p "$T"
if [ -f "$PAC/sistema/tomcat.tar.gz" ]; then
  # Tomcat copied from the source server (no download needed; some networks block apache.org)
  tar xzf "$PAC/sistema/tomcat.tar.gz" -C "$T"
else
  TGZ=$(mktemp); BAIXOU=0
  for SITE in https://dlcdn.apache.org https://archive.apache.org/dist; do
    URL="$SITE/tomcat/tomcat-9/v$TOMCAT_VERSAO/bin/apache-tomcat-$TOMCAT_VERSAO.tar.gz"
    if curl -fsSL -o "$TGZ" "$URL" >>"$LOG" 2>&1; then
      SHA=$(curl -fsSL "$URL.sha512" 2>>"$LOG" | awk '{print $1}')
      if [ -n "$SHA" ] && echo "$SHA  $TGZ" | sha512sum -c - >>"$LOG" 2>&1; then BAIXOU=1; break; fi
    fi
  done
  [ $BAIXOU = 1 ] || erro "nao consegui baixar o Tomcat $TOMCAT_VERSAO (apache.org bloqueado?)"
  tar xzf "$TGZ" -C "$T" --strip-components=1; rm -f "$TGZ"
fi
mkdir -p "$T/webapps" "$T/logs" "$T/temp" "$T/work"
rm -rf "$T/webapps/"*
sed -i -E "0,/<Connector port=\"8080\"/s//<Connector port=\"$PORTA\"/" "$T/conf/server.xml"
ok "Tomcat em $T (porta $PORTA)"

msg "Instalando o Headwind MDM e o painel Nardini"
mkdir -p "$T/conf/Catalina/localhost" "$T/work/files" "$T/work/plugins" "$T/work/logs"
cp "$PAC/sistema/ROOT.xml.modelo" "$T/conf/Catalina/localhost/ROOT.xml"
sed -i -E \
  -e "s|(name=\"JDBC.password\" +value=\")[^\"]*|\1$DBPASS|" \
  -e "s|(name=\"JDBC.url\" +value=\")[^\"]*|\1jdbc:postgresql://localhost:5432/hmdm|" \
  -e "s|(name=\"base.url\" +value=\")[^\"]*|\1$BASE|" \
  -e "s|(name=\"swagger.host\" +value=\")[^\"]*|\1$ENDERECO:$PORTA|" \
  "$T/conf/Catalina/localhost/ROOT.xml"
cp "$PAC/sistema/log4j-hmdm.xml" "$T/work/"
[ $SEM_DADOS = 0 ] && tar xzf "$PAC/arquivos/files.tar.gz" -C "$T/work/files"
cp "$PAC/sistema/ROOT.war" "$T/webapps/ROOT.war"
mkdir -p "$T/webapps/painel"; cp "$PAC/painel/index.html" "$T/webapps/painel/"
chown -R tomcat:tomcat "$T"
chmod 750 "$T/conf" "$T/work"; chmod 640 "$T/conf/Catalina/localhost/ROOT.xml"
ok "$(ls "$T/work/files" | wc -l) arquivos em $T/work/files"

# --- servicos ------------------------------------------------------------------------------
msg "Iniciando o servidor"
if [ $SYSTEMD = 1 ]; then
  sed -e "s|^Environment=JAVA_HOME=.*|Environment=JAVA_HOME=$JAVA_HOME|" "$PAC/sistema/tomcat9.service" > /etc/systemd/system/tomcat9.service
  if [ $IP_DINAMICO = 1 ] && [ -f "$PAC/sistema/atualizar-ip.sh" ]; then
    mkdir -p /opt/hmdm
    sed "s/:8080/:$PORTA/g" "$PAC/sistema/atualizar-ip.sh" > /opt/hmdm/atualizar-ip.sh; chmod +x /opt/hmdm/atualizar-ip.sh
    cp "$PAC/sistema/hmdm-ip.service" /etc/systemd/system/
    systemctl daemon-reload; systemctl enable hmdm-ip >>"$LOG" 2>&1
    ok "endereco automatico ligado (hmdm-ip)"
  fi
  systemctl daemon-reload
  systemctl enable --now tomcat9 >>"$LOG" 2>&1 || erro "o Tomcat nao iniciou"
else
  runuser -u tomcat -- env JAVA_HOME="$JAVA_HOME" CATALINA_HOME="$T" CATALINA_BASE="$T" \
    CATALINA_PID="$T/temp/tomcat.pid" CATALINA_OPTS="-Xms256M -Xmx1024M" "$T/bin/startup.sh" >>"$LOG" 2>&1 \
    || erro "o Tomcat nao iniciou"
  aviso "sem systemd: o servidor nao liga sozinho quando a maquina reiniciar"
fi

echo -n "    Esperando o Headwind terminar de iniciar"
PRONTO=0
for i in $(seq 1 120); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORTA/rest/public/name" 2>/dev/null || true)
  if [ "$code" = 200 ] && curl -sf -o /dev/null "http://127.0.0.1:$PORTA/painel/"; then PRONTO=1; break; fi
  echo -n "."; sleep 3
done
echo
[ $PRONTO = 1 ] || erro "o Headwind nao respondeu em 6 minutos (veja $T/logs/catalina.out)"
ok "Headwind respondendo"

# --- firewall ------------------------------------------------------------------------------
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
  if [ $FIREWALL = 1 ]; then
    ufw allow "$PORTA/tcp" >>"$LOG" 2>&1; ufw allow 31000/tcp >>"$LOG" 2>&1; ok "portas $PORTA e 31000 liberadas no ufw"
  else
    aviso "O firewall (ufw) esta ativo. Libere as portas $PORTA e 31000/tcp para os celulares:"
    aviso "  sudo ufw allow $PORTA/tcp && sudo ufw allow 31000/tcp"
  fi
fi

echo
echo -e "\033[1;32m  Instalacao concluida!\033[0m"
echo
echo "  Painel Nardini : $BASE/painel/"
echo "  Painel classico: $BASE/"
if [ $SEM_DADOS = 1 ]; then
  echo "  Login          : admin / admin  (troque a senha no primeiro acesso)"
else
  echo "  Login          : os mesmos usuarios e senhas do servidor de origem"
fi
echo "  Celulares      : precisam alcancar $ENDERECO nas portas $PORTA e 31000"
echo "  Registro       : $LOG"
echo
echo "  Celulares ja cadastrados no servidor antigo precisam ser cadastrados de novo"
echo "  pelo QR code (Cadastrar celular no painel)."
