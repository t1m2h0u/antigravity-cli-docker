#!/usr/bin/env bash
set -euo pipefail

# Wrapper around the real Antigravity CLI binary (/usr/local/libexec/agy).
# Ensures commands run from `docker exec` or Synology Container Manager's
# root terminal execute with the configured PUID:PGID and HOME=/config so
# credentials and settings never get created with root ownership.

REAL_BIN="/usr/local/libexec/agy"
PUID="${PUID:-1000}"
PGID="${PGID:-1000}"

export HOME="${HOME:-/config}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"

if [ "$(id -u)" = "0" ] && [ "$PUID" != "0" ]; then
    exec gosu "${PUID}:${PGID}" env \
        "HOME=${HOME}" \
        "XDG_CONFIG_HOME=${XDG_CONFIG_HOME}" \
        "XDG_DATA_HOME=${XDG_DATA_HOME}" \
        "XDG_CACHE_HOME=${XDG_CACHE_HOME}" \
        "$REAL_BIN" "$@"
fi

exec "$REAL_BIN" "$@"
