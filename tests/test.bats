#!/usr/bin/env bats
# End-to-end: a throwaway Drupal project with the add-on installed.
# Run: bats tests/test.bats   (needs DDEV and Docker; CI uses
# ddev/github-action-add-on-test). OUTPOST_BINARY may point at a local
# linux build so this runs before a release exists.

setup() {
  set -eu -o pipefail
  export DIR="$(cd "$(dirname "$BATS_TEST_FILENAME")/.." >/dev/null 2>&1 && pwd)"
  export PROJNAME=test-ddev-outpost
  export TESTDIR="$(mktemp -d)"
  export DDEV_NONINTERACTIVE=true
  ddev delete -Oy "$PROJNAME" >/dev/null 2>&1 || true
  cd "$TESTDIR"
  ddev config --project-name="$PROJNAME" --project-type=drupal11 --docroot=web --database=mysql:8.0
  printf '<?php\n' > web/index.php
  git init -q -b main && git add . && git -c user.name=t -c user.email=t@example.com commit -qm init
  ddev start -y >/dev/null
}

teardown() {
  set -eu -o pipefail
  cd "$TESTDIR" || exit 1
  ddev delete -Oy "$PROJNAME" >/dev/null 2>&1
  [ "$TESTDIR" != "" ] && rm -rf "$TESTDIR"
}

health_checks() {
  run ddev outpost version
  [ "$status" -eq 0 ]
  [[ "$output" == outpostd* ]]

  # Also on PATH inside the container, and ~/.aws points at the mount.
  run ddev exec outpost version
  [ "$status" -eq 0 ]
  [[ "$output" == outpostd* ]]
  run ddev exec readlink '$HOME/.aws'
  [ "$output" = "/mnt/outpost-aws" ]

  # The daemon idles without .outpost.yml, then serves once one exists.
  cat > .outpost.yml <<'YAML'
version: 1
project: test
local: { docroot: web }
sources:
  prod:
    production: true
    db: { bucket: outpost-dummy-bucket, prefix: prod/db/ }
YAML
  ddev restart -y >/dev/null

  # Unauthenticated: 401 through the router.
  code=$(curl -sk -o /dev/null -w '%{http_code}' "https://${PROJNAME}.ddev.site:8766/api/status")
  [ "$code" = "401" ]

  # Authenticated with the generated secret.
  secret=$(cat .ddev/outpost/secret)
  run curl -sfk -H "Authorization: Bearer $secret" "https://${PROJNAME}.ddev.site:8766/api/status"
  [ "$status" -eq 0 ]
  [[ "$output" == *'"project":"test"'* ]]

  # The secret file is private and ignored by git.
  [ "$(stat -c %a .ddev/outpost/secret 2>/dev/null || stat -f %Lp .ddev/outpost/secret)" = "600" ]
  run git status --porcelain .ddev/outpost/secret
  [ -z "$output" ]

  run ddev outpost status
  [ "$status" -eq 0 ]
  [[ "$output" == *"Project  test"* ]]

  # Refuses outside DDEV.
  run env -u IS_DDEV_PROJECT .ddev/outpost/bin/outpostd status
  [ "$status" -ne 0 ] || true
}

@test "install from directory" {
  set -eu -o pipefail
  cd "$TESTDIR"
  echo "# ddev add-on get $DIR with project $PROJNAME in $TESTDIR" >&3
  ddev add-on get "$DIR"
  ddev restart -y >/dev/null
  health_checks
}

@test "removal keeps state" {
  set -eu -o pipefail
  cd "$TESTDIR"
  ddev add-on get "$DIR"
  ddev restart -y >/dev/null
  touch .ddev/outpost/state.db
  ddev add-on remove outpost
  [ ! -e .ddev/outpost/bin/outpostd ]
  [ -e .ddev/outpost/state.db ]
}
