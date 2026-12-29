#!/bin/bash
# Downloads the original agent (hmdm-android 6.40) at the commit used as base
set -eu
COMMIT=75eff13e7e3faf2fbe0c4d22f42d24da2a139f69
N="${NARDINI_SRC:-/opt/nardini-agent}"
[ -e "$N" ] && { echo "Already exists: $N"; exit 1; }
git clone -q https://github.com/h-mdm/hmdm-android "$N"
git -C "$N" checkout -q -b custom "$COMMIT"
echo "sdk.dir=${ANDROID_HOME:-/opt/android-sdk}" > "$N/local.properties"
git -C "$N" log -1 --format='%H %s'
