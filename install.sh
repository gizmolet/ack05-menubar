#!/bin/sh
# Builds the app, puts it into Applications and starts it. A copy that was there before moves to previous/.
# macOS ties the permissions to the exact build. A new build therefore needs them again, and the old entries of this app (only this one) are cleared.
cd "$(dirname "$0")" || exit 1; N="build/ACK05 Remote.app"; D="${APPS:-/Applications}"; T="$D/ACK05 Remote.app"
[ -w "$D" ] || { echo "Cannot write to $D, nothing changed"; exit 1; }
sh build.sh || { echo "The build failed, nothing changed"; exit 1; }
pkill -x ACK05Remote; sleep 1
for O in "$T" "$D/ACK05Remote.app"; do  # the second name is from the first builds
  if [ -d "$O" ]; then mkdir -p previous; mv "$O" "previous/$(basename "$O" .app)-$(date +%Y%m%d-%H%M%S)" || { echo "Cannot move the old copy, nothing changed"; open "$O"; exit 1; }; fi
done
mv "$N" "$T" || { echo "Cannot put the new copy into $D"; exit 1; }
for s in ListenEvent PostEvent Accessibility BluetoothAlways; do tccutil reset $s local.ack05.remote >/dev/null 2>&1; done
open "$T" && echo "Done. Switch ACK05 Remote on in both lists, then press Restart in its window."
