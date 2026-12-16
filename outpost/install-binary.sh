#!/usr/bin/env bash
#ddev-generated
# Installs outpostd into .ddev/outpost/bin, verifying the release checksum.
# Runs on the host from the .ddev directory.
#
#   OUTPOST_VERSION=v0.1.0   pin a release (default: latest)
#   OUTPOST_RELEASE_BASE=url download from a mirror (holding the same assets)
#   OUTPOST_BINARY=/path     use a locally built linux binary instead
#                            (GOOS=linux GOARCH=arm64 CGO_ENABLED=0 go build ./cmd/outpostd)
set -euo pipefail

repo="jtarleton/outpost"
dest="outpost/bin"
mkdir -p "$dest"

if [ -n "${OUTPOST_BINARY:-}" ]; then
  install -m 0755 "$OUTPOST_BINARY" "$dest/outpostd"
  echo "installed outpostd from $OUTPOST_BINARY"
  exit 0
fi

# The web container's architecture matches the Docker host's.
machine="$(docker info --format '{{.Architecture}}' 2>/dev/null | tr -d '[:space:]' || true)"
[ -n "$machine" ] || machine="$(uname -m)"
case "$machine" in
  x86_64|amd64) arch=amd64 ;;
  aarch64|arm64) arch=arm64 ;;
  *) echo "unsupported architecture: $machine" >&2; exit 1 ;;
esac

version="${OUTPOST_VERSION:-latest}"
if [ -n "${OUTPOST_RELEASE_BASE:-}" ]; then
  base="$OUTPOST_RELEASE_BASE"
elif [ "$version" = "latest" ]; then
  base="https://github.com/$repo/releases/latest/download"
else
  base="https://github.com/$repo/releases/download/$version"
fi
asset="outpostd_linux_${arch}.tar.gz"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 -o "$tmp/$asset" "$base/$asset"
curl -fsSL --retry 3 -o "$tmp/checksums.txt" "$base/checksums.txt"

want="$(awk -v a="$asset" '$2 == a {print $1}' "$tmp/checksums.txt")"
if command -v sha256sum >/dev/null; then
  got="$(sha256sum "$tmp/$asset" | awk '{print $1}')"
else
  got="$(shasum -a 256 "$tmp/$asset" | awk '{print $1}')"
fi
if [ -z "$want" ] || [ "$want" != "$got" ]; then
  echo "checksum mismatch for $asset; refusing to install" >&2
  exit 1
fi

tar -xzf "$tmp/$asset" -C "$tmp" outpostd
install -m 0755 "$tmp/outpostd" "$dest/outpostd"
echo "installed outpostd ($version, linux/$arch)"
