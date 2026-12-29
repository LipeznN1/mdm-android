#!/bin/bash
# Generates the QR code of an APK already published in /painel/dl. Requires: qrencode zbar-tools aapt apksigner xxd
# Usage: 04-generate-qr.sh SERVER_IP APK_IN_DL PACKAGE CONFIGURATION_QR_KEY OUTPUT.png
set -eu
[ $# -eq 5 ] || { sed -n '2,3p' "$0"; exit 1; }
BASE="http://$1:8080"; url="$BASE/painel/dl/$2"; pkg=$3; cfg=$4; png=$5
tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
curl -sf --noproxy '*' -o "$tmp" "$url"
hex=$(apksigner verify --print-certs "$tmp" | grep 'Signer #1 certificate SHA-256 digest' | awk '{print $NF}')
sig=$(echo "$hex" | xxd -r -p | base64 | tr '+/' '-_' | tr -d '=')
apkpkg=$(aapt dump badging "$tmp" | sed -n "s/^package: name='\([^']*\)'.*/\1/p")
[ "$apkpkg" = "$pkg" ] || { echo "ERROR: package $apkpkg != $pkg"; exit 1; }
json=$(python3 -c '
import json,sys
pkg,url,sig,cfg,base=sys.argv[1:]
p="android.app.extra.PROVISIONING_"
print(json.dumps({p+"DEVICE_ADMIN_COMPONENT_NAME":pkg+"/com.hmdm.launcher.AdminReceiver",
p+"DEVICE_ADMIN_PACKAGE_DOWNLOAD_LOCATION":url,p+"DEVICE_ADMIN_SIGNATURE_CHECKSUM":sig,
p+"LEAVE_ALL_SYSTEM_APPS_ENABLED":True,p+"SKIP_ENCRYPTION":True,p+"LOCALE":"pt_BR",p+"TIME_ZONE":"America/Sao_Paulo",
p+"ADMIN_EXTRAS_BUNDLE":{"com.hmdm.CONFIG":cfg,"com.hmdm.BASE_URL":base,"com.hmdm.SERVER_PROJECT":""}},separators=(",",":")))' "$pkg" "$url" "$sig" "$cfg" "$BASE")
printf '%s' "$json" | qrencode -l M -s 8 -m 4 -o "$png"
[ "$(zbarimg -q --raw "$png")" = "$json" ] && echo "OK $png" || { echo "ERROR reading the QR code back"; exit 1; }
