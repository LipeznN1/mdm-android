#!/bin/bash
# Compila o agente. Exige /root/nardini-hash.secret e /root/nardini-signing.properties (nao mostrar).
# Extras vao para o gradle, ex.: 03-build.sh -PverCode=15412
set -eu
AQUI="$(cd "$(dirname "$0")/.." && pwd)"
N="${NARDINI_SRC:-/opt/agente-nardini-novo}"
chmod 700 "$N"; cd "$N"
git checkout -q -- app; git clean -fdq app/src
NARDINI_SRC="$N" python3 "$AQUI/scripts/02-aplicar.py"
cp -r "$AQUI/visual/icones/." app/src/main/res/
NARDINI_SRC="$N" python3 "$AQUI/visual/nardini_ui.py"
export JAVA_HOME="${JAVA_HOME:-/usr/lib/jvm/java-17-openjdk-amd64}" ANDROID_HOME="${ANDROID_HOME:-/opt/android-sdk}"
set +e
"${GRADLE:-/opt/gradle-8.13/bin/gradle}" --no-daemon -q clean assembleOpensourceRelease "$@" > "$N/build.log" 2>&1
E=$?
echo "EXIT=$E"
grep -nE 'error:|FAILED|What went wrong' -A4 "$N/build.log" | grep -viE 'secret|password' | head -60
[ $E -eq 0 ] && ls -l app/build/outputs/apk/opensource/release/*.apk
exit $E
