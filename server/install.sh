#!/bin/bash
# Nardini MDM - automatic installer for Headwind MDM with the Nardini panel and agent.
#
# Runs on Ubuntu (22.04 or newer) or Debian 12: installs Java 17, PostgreSQL, Tomcat 9,
# Headwind MDM and the Nardini panel (/painel), then restores the configurations, apps and
# files of the package. APK and wallpaper links are changed to point to this server.
#
# Usage:
#   sudo ./install.sh [options]
#
# Options:
#   --address ADDRESS     fixed IP or domain used by the phones (default: IP of this machine)
#   --port PORT           port of the panel and of the server (default: 8080)
#   --no-data             clean installation, without restoring configurations/apps (login admin/admin)
#   --replace             deletes a previous Headwind installation on this machine (database and Tomcat)
#   --dynamic-ip          updates the address when the IP of the machine changes (for testing)
#   --open-firewall       opens the ports in the firewall (ufw), if it is active
#   -y                    does not ask anything
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
PKG="$HERE/package"
T=/var/lib/tomcat9
TOMCAT_DEFAULT=9.0.123
PORT=8080; ADDRESS=""; NO_DATA=0; REPLACE=0; DYNAMIC_IP=0; FIREWALL=0; YES=0
LOG=/var/log/nardini-installer.log

msg()   { echo -e "\n\033[1;36m==> $*\033[0m"; }
ok()    { echo -e "\033[0;32m    $*\033[0m"; }
warn() { echo -e "\033[0;33m    $*\033[0m"; }
fail()  { echo -e "\033[0;31m\nERROR: $*\033[0m" >&2; echo "    Details in $LOG" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --address) ADDRESS="${2:-}"; shift 2 ;;
    --port) PORT="${2:-}"; shift 2 ;;
    --no-data) NO_DATA=1; shift ;;
    --replace) REPLACE=1; shift ;;
    --dynamic-ip) DYNAMIC_IP=1; shift ;;
    --open-firewall) FIREWALL=1; shift ;;
    -y|--yes) YES=1; shift ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1 (see --help)"; exit 1 ;;
  esac
done

[ "$(id -u)" = 0 ] || { echo "Run as root:  sudo ./install.sh"; exit 1; }
[ -f "$PKG/system/ROOT.war" ] || { echo "package/system/ROOT.war not found next to install.sh"; exit 1; }
[[ "$PORT" =~ ^[0-9]+$ ]] || { echo "Invalid port: $PORT"; exit 1; }
. /etc/os-release
[[ "${ID:-}" == ubuntu || "${ID:-}" == debian || "${ID_LIKE:-}" == *debian* ]] || { echo "This installer is for Ubuntu or Debian."; exit 1; }
: > "$LOG"
SYSTEMD=0; [ -d /run/systemd/system ] && SYSTEMD=1
TOMCAT_VERSION=$(grep -oP '^tomcat=\K[0-9.]+' "$PKG/version.txt" 2>/dev/null || echo "$TOMCAT_DEFAULT")

if [ -z "$ADDRESS" ]; then
  ADDRESS=$( (ip -4 route get 1.1.1.1 2>/dev/null | grep -oP 'src \K[0-9.]+') || (hostname -I 2>/dev/null | awk '{print $1}') || true)
  [ -n "$ADDRESS" ] || { echo "Could not detect the IP. Use --address IP_OR_DOMAIN"; exit 1; }
fi
BASE="http://$ADDRESS:$PORT"

echo
echo "  Nardini MDM - installer"
echo "  -----------------------"
echo "  Server address : $BASE"
echo "  Panel          : $BASE/painel/"
echo "  Data           : $([ $NO_DATA = 1 ] && echo 'clean installation' || echo "restore from the package ($(grep -oP '^generated_at=\K.*' "$PKG/version.txt" 2>/dev/null || echo '?'))")"
echo "  System         : ${PRETTY_NAME:-$ID} $([ $SYSTEMD = 1 ] && echo '(systemd)' || echo '(no systemd)')"
if [ $YES = 0 ]; then
  read -r -p "  Continue? [Y/n] " r
  [[ "${r:-Y}" =~ ^[Nn] ]] && exit 0
fi

# --- previous installation -------------------------------------------------------------------
DB_EXISTS=0
if command -v psql >/dev/null 2>&1 && runuser -u postgres -- psql -Atc "select 1 from pg_database where datname='hmdm'" 2>/dev/null | grep -q 1; then DB_EXISTS=1; fi
if { [ $DB_EXISTS = 1 ] || [ -d "$T/webapps" ]; } && [ $REPLACE = 0 ]; then
  echo
  echo "  There is already a Headwind installation on this machine."
  echo "  Run again with --replace to delete it and install over it."
  exit 1
fi

# --- packages -------------------------------------------------------------------------------
msg "Installing Java 17, PostgreSQL and tools (this may take a few minutes)"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q >>"$LOG" 2>&1 || fail "apt-get update failed (no internet?)"
if ! apt-cache show aapt >/dev/null 2>&1 && [ "$ID" = ubuntu ]; then
  apt-get install -y -q software-properties-common >>"$LOG" 2>&1 && add-apt-repository -y universe >>"$LOG" 2>&1 && apt-get update -q >>"$LOG" 2>&1
fi
apt-get install -y -q openjdk-17-jre-headless postgresql curl ca-certificates unzip aapt iproute2 openssl >>"$LOG" 2>&1 \
  || fail "could not install the packages"
JAVA_HOME=$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")
ok "Java in $JAVA_HOME, $(psql --version | head -1)"

# --- PostgreSQL ----------------------------------------------------------------------------
msg "Preparing the database"
if [ $SYSTEMD = 1 ]; then
  systemctl enable --now postgresql >>"$LOG" 2>&1
else
  pg_lsclusters -h | while read -r ver name _; do pg_ctlcluster "$ver" "$name" start >>"$LOG" 2>&1 || true; done
fi
for i in $(seq 1 30); do runuser -u postgres -- psql -Atc "select 1" >/dev/null 2>&1 && break; sleep 1; [ "$i" = 30 ] && fail "PostgreSQL did not start"; done

if [ $REPLACE = 1 ]; then
  if [ $SYSTEMD = 1 ]; then systemctl stop tomcat9 >>"$LOG" 2>&1 || true; else pkill -u tomcat -f catalina >>"$LOG" 2>&1 || true; fi
  sleep 2
fi
DBPASS=$(openssl rand -hex 16)
runuser -u postgres -- psql -v ON_ERROR_STOP=1 >>"$LOG" 2>&1 <<SQL || fail "could not create the database"
DROP DATABASE IF EXISTS hmdm;
DROP ROLE IF EXISTS hmdm;
CREATE ROLE hmdm LOGIN PASSWORD '$DBPASS';
CREATE DATABASE hmdm OWNER hmdm;
SQL
ok "hmdm database created"

PSQL_HMDM=(env PGPASSWORD="$DBPASS" psql -h 127.0.0.1 -U hmdm -d hmdm -q)
if [ $NO_DATA = 0 ] && [ -f "$PKG/database/hmdm.sql.gz" ]; then
  msg "Restoring configurations, apps and devices"
  # \restrict lines only exist in dumps from newer pg_dump versions; older psql does not know them
  gunzip -c "$PKG/database/hmdm.sql.gz" | grep -v -E '^\\(un)?restrict ' | "${PSQL_HMDM[@]}" >>"$LOG" 2>&1 || true
  N=$("${PSQL_HMDM[@]}" -Atc "select count(*) from configurations" 2>>"$LOG" || echo 0)
  [ "${N:-0}" -gt 0 ] || fail "the database restore failed"
  ok "$N configurations, $("${PSQL_HMDM[@]}" -Atc "select count(*) from applications") apps, $("${PSQL_HMDM[@]}" -Atc "select count(*) from devices") devices"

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
  ok "$TOTAL links updated to $BASE/files/"
fi

# --- Tomcat --------------------------------------------------------------------------------
msg "Installing Tomcat $TOMCAT_VERSION"
id tomcat >/dev/null 2>&1 || useradd -r -U -d "$T" -s /usr/sbin/nologin tomcat
if [ -d "$T" ]; then mv "$T" "$T.old.$(date +%s)"; warn "previous installation moved to $T.old.*"; fi
mkdir -p "$T"
if [ -f "$PKG/system/tomcat.tar.gz" ]; then
  # Tomcat copied from the source server (no download needed; some networks block apache.org)
  tar xzf "$PKG/system/tomcat.tar.gz" -C "$T"
else
  TGZ=$(mktemp); DOWNLOADED=0
  for SITE in https://dlcdn.apache.org https://archive.apache.org/dist; do
    URL="$SITE/tomcat/tomcat-9/v$TOMCAT_VERSION/bin/apache-tomcat-$TOMCAT_VERSION.tar.gz"
    if curl -fsSL -o "$TGZ" "$URL" >>"$LOG" 2>&1; then
      SHA=$(curl -fsSL "$URL.sha512" 2>>"$LOG" | awk '{print $1}')
      if [ -n "$SHA" ] && echo "$SHA  $TGZ" | sha512sum -c - >>"$LOG" 2>&1; then DOWNLOADED=1; break; fi
    fi
  done
  [ $DOWNLOADED = 1 ] || fail "could not download Tomcat $TOMCAT_VERSION (apache.org blocked?)"
  tar xzf "$TGZ" -C "$T" --strip-components=1; rm -f "$TGZ"
fi
mkdir -p "$T/webapps" "$T/logs" "$T/temp" "$T/work"
rm -rf "$T/webapps/"*
sed -i -E "0,/<Connector port=\"8080\"/s//<Connector port=\"$PORT\"/" "$T/conf/server.xml"
ok "Tomcat in $T (port $PORT)"

msg "Installing Headwind MDM and the Nardini panel"
mkdir -p "$T/conf/Catalina/localhost" "$T/work/files" "$T/work/plugins" "$T/work/logs"
cp "$PKG/system/ROOT.xml.template" "$T/conf/Catalina/localhost/ROOT.xml"
sed -i -E \
  -e "s|(name=\"JDBC.password\" +value=\")[^\"]*|\1$DBPASS|" \
  -e "s|(name=\"JDBC.url\" +value=\")[^\"]*|\1jdbc:postgresql://localhost:5432/hmdm|" \
  -e "s|(name=\"base.url\" +value=\")[^\"]*|\1$BASE|" \
  -e "s|(name=\"swagger.host\" +value=\")[^\"]*|\1$ADDRESS:$PORT|" \
  "$T/conf/Catalina/localhost/ROOT.xml"
cp "$PKG/system/log4j-hmdm.xml" "$T/work/"
[ $NO_DATA = 0 ] && tar xzf "$PKG/files/files.tar.gz" -C "$T/work/files"
cp "$PKG/system/ROOT.war" "$T/webapps/ROOT.war"
mkdir -p "$T/webapps/painel"; cp "$PKG/panel/index.html" "$T/webapps/painel/"
chown -R tomcat:tomcat "$T"
chmod 750 "$T/conf" "$T/work"; chmod 640 "$T/conf/Catalina/localhost/ROOT.xml"
ok "$(ls "$T/work/files" | wc -l) files in $T/work/files"

# --- services ------------------------------------------------------------------------------
msg "Starting the server"
if [ $SYSTEMD = 1 ]; then
  sed -e "s|^Environment=JAVA_HOME=.*|Environment=JAVA_HOME=$JAVA_HOME|" "$PKG/system/tomcat9.service" > /etc/systemd/system/tomcat9.service
  if [ $DYNAMIC_IP = 1 ] && [ -f "$PKG/system/update-ip.sh" ]; then
    mkdir -p /opt/hmdm
    sed "s/:8080/:$PORT/g" "$PKG/system/update-ip.sh" > /opt/hmdm/update-ip.sh; chmod +x /opt/hmdm/update-ip.sh
    cp "$PKG/system/hmdm-ip.service" /etc/systemd/system/
    systemctl daemon-reload; systemctl enable hmdm-ip >>"$LOG" 2>&1
    ok "automatic address enabled (hmdm-ip)"
  fi
  systemctl daemon-reload
  systemctl enable --now tomcat9 >>"$LOG" 2>&1 || fail "Tomcat did not start"
else
  runuser -u tomcat -- env JAVA_HOME="$JAVA_HOME" CATALINA_HOME="$T" CATALINA_BASE="$T" \
    CATALINA_PID="$T/temp/tomcat.pid" CATALINA_OPTS="-Xms256M -Xmx1024M" "$T/bin/startup.sh" >>"$LOG" 2>&1 \
    || fail "Tomcat did not start"
  warn "no systemd: the server does not start by itself when the machine restarts"
fi

echo -n "    Waiting for Headwind to finish starting"
READY=0
for i in $(seq 1 120); do
  code=$(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:$PORT/rest/public/name" 2>/dev/null || true)
  if [ "$code" = 200 ] && curl -sf -o /dev/null "http://127.0.0.1:$PORT/painel/"; then READY=1; break; fi
  echo -n "."; sleep 3
done
echo
[ $READY = 1 ] || fail "Headwind did not respond within 6 minutes (see $T/logs/catalina.out)"
ok "Headwind is responding"

# --- firewall ------------------------------------------------------------------------------
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
  if [ $FIREWALL = 1 ]; then
    ufw allow "$PORT/tcp" >>"$LOG" 2>&1; ufw allow 31000/tcp >>"$LOG" 2>&1; ok "ports $PORT and 31000 opened in ufw"
  else
    warn "The firewall (ufw) is active. Open ports $PORT and 31000/tcp for the phones:"
    warn "  sudo ufw allow $PORT/tcp && sudo ufw allow 31000/tcp"
  fi
fi

echo
echo -e "\033[1;32m  Installation complete!\033[0m"
echo
echo "  Nardini panel : $BASE/painel/"
echo "  Classic panel : $BASE/"
if [ $NO_DATA = 1 ]; then
  echo "  Login         : admin / admin  (change the password on first access)"
else
  echo "  Login         : same users and passwords as the source server"
fi
echo "  Phones        : must reach $ADDRESS on ports $PORT and 31000"
echo "  Log           : $LOG"
echo
echo "  Phones enrolled on the old server must be enrolled again"
echo "  with the QR code (Enroll phone in the panel)."
