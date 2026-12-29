#!/bin/bash
# Baixa o codigo do agente original (hmdm-android 6.40) na versao usada como base
set -eu
COMMIT=75eff13e7e3faf2fbe0c4d22f42d24da2a139f69
N="${NARDINI_SRC:-/opt/agente-nardini-novo}"
[ -e "$N" ] && { echo "Ja existe: $N"; exit 1; }
git clone -q https://github.com/h-mdm/hmdm-android "$N"
git -C "$N" checkout -q -b personalizado "$COMMIT"
echo "sdk.dir=${ANDROID_HOME:-/opt/android-sdk}" > "$N/local.properties"
git -C "$N" log -1 --format='%H %s'
