#!/usr/bin/env bash
#ddev-generated
# Supervised by DDEV (web_extra_daemons). Without a .outpost.yml there is
# nothing to serve, so idle instead of crash-looping.
cd /var/www/html || exit 1
if [ ! -f .outpost.yml ]; then
  echo "outpost: no .outpost.yml in the project root; the daemon is idle"
  exec sleep infinity
fi
if [ ! -x .ddev/outpost/bin/outpostd ]; then
  echo "outpost: .ddev/outpost/bin/outpostd missing; re-run ddev add-on get jtarleton/ddev-outpost"
  exec sleep infinity
fi
exec .ddev/outpost/bin/outpostd serve --addr :8765
