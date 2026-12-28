#!/bin/sh
# Build QQ-GatekeeperTEE-Recovery.zip from the recovery installer source.
set -e
cd "$(dirname "$0")"
rm -f QQ-GatekeeperTEE-Recovery.zip
chmod +x META-INF/com/google/android/update-binary
zip -r QQ-GatekeeperTEE-Recovery.zip META-INF >/dev/null
echo "Built QQ-GatekeeperTEE-Recovery.zip"
