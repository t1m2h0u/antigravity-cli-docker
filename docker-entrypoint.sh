#!/usr/bin/env bash
set -euo pipefail

REAL_BIN="/usr/local/libexec/agy"
PUID="${PUID:-1000}"
PGID="${PGID:-1000}"
WAIT_FOR_LOGIN="${AGY_WAIT_FOR_LOGIN:-true}"
LOGIN_POLL_INTERVAL="${AGY_LOGIN_POLL_INTERVAL:-5}"

export HOME="${HOME:-/config}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"

log() {
    printf '[%s] [antigravity-cli] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*"
}

run_as_user() {
    if [ "$(id -u)" = "0" ] && [ "$PUID" != "0" ]; then
        gosu "${PUID}:${PGID}" env \
            "HOME=${HOME}" \
            "XDG_CONFIG_HOME=${XDG_CONFIG_HOME}" \
            "XDG_DATA_HOME=${XDG_DATA_HOME}" \
            "XDG_CACHE_HOME=${XDG_CACHE_HOME}" \
            "$@"
    else
        "$@"
    fi
}

exec_as_user() {
    if [ "$(id -u)" = "0" ] && [ "$PUID" != "0" ]; then
        exec gosu "${PUID}:${PGID}" env \
            "HOME=${HOME}" \
            "XDG_CONFIG_HOME=${XDG_CONFIG_HOME}" \
            "XDG_DATA_HOME=${XDG_DATA_HOME}" \
            "XDG_CACHE_HOME=${XDG_CACHE_HOME}" \
            "$@"
    else
        exec "$@"
    fi
}

setup_user_and_dirs() {
    mkdir -p "$HOME" /workspace

    if [ "$(id -u)" != "0" ]; then
        return 0
    fi

    if [ "$PUID" != "0" ]; then
        # Reuse existing group if PGID already exists (e.g. GID 100 "users" on Synology NAS)
        local group_name
        group_name="$(getent group "$PGID" | cut -d: -f1 || true)"
        if [ -z "$group_name" ]; then
            groupadd -g "$PGID" agy
            group_name="agy"
        fi

        # Reuse existing user if PUID already exists, otherwise create "agy"
        local user_name
        user_name="$(getent passwd "$PUID" | cut -d: -f1 || true)"
        if [ -z "$user_name" ]; then
            useradd -M -u "$PUID" -g "$PGID" -d "$HOME" -s /bin/bash agy
        else
            usermod -d "$HOME" -g "$PGID" "$user_name" 2>/dev/null || true
        fi

        # Ensure /config and standard XDG subdirectories are owned by PUID:PGID
        # without touching user files in /workspace
        chown "$PUID:$PGID" "$HOME"
        for dir in "$HOME/.gemini" "$HOME/.local" "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME"; do
            mkdir -p "$dir"
            chown -R "$PUID:$PGID" "$dir"
        done
    else
        mkdir -p "$XDG_CONFIG_HOME" "$XDG_DATA_HOME" "$XDG_CACHE_HOME"
    fi
}

configure_instance_name() {
    local config_dir="$HOME/.gemini/config"
    local config_file="$config_dir/config.json"

    if [ -n "${AGY_INSTANCE_NAME:-}" ]; then
        run_as_user mkdir -p "$config_dir"
        local tmp_file
        tmp_file="$(run_as_user mktemp "${config_dir}/config.json.XXXXXX")"
        if [ -s "$config_file" ] && jq empty "$config_file" >/dev/null 2>&1; then
            run_as_user jq --arg name "$AGY_INSTANCE_NAME" \
                '.userSettings = (.userSettings // {}) | .userSettings.cliRemoteControlHostname = $name' \
                "$config_file" > "$tmp_file"
        else
            jq -n --arg name "$AGY_INSTANCE_NAME" \
                '{userSettings: {cliRemoteControlHostname: $name}}' > "$tmp_file"
        fi
        if [ "$(id -u)" = "0" ] && [ "$PUID" != "0" ]; then
            chown "$PUID:$PGID" "$tmp_file"
        fi
        chmod 600 "$tmp_file"
        mv "$tmp_file" "$config_file"
        log "Configured Remote Control instance name: ${AGY_INSTANCE_NAME}"
    elif [ -s "$config_file" ]; then
        local existing_name
        existing_name="$(jq -r '.userSettings.cliRemoteControlHostname // empty' "$config_file" 2>/dev/null || true)"
        if [ -n "$existing_name" ]; then
            log "Using saved Remote Control instance name: ${existing_name}"
        fi
    fi
}

wait_for_login() {
    if run_as_user "$REAL_BIN" login --status >/dev/null 2>&1; then
        return 0
    fi

    log "Antigravity CLI is not signed in yet."
    log "Sign in by running the following command in another terminal (or Synology Container Manager Terminal):"
    log ""
    log "  docker exec -it <container-name> agy login --no-browser"
    log ""
    log "Then open the printed URL in your browser and paste the authorization code."

    case "$(printf '%s' "$WAIT_FOR_LOGIN" | tr '[:upper:]' '[:lower:]')" in
        false|0|no)
            log "AGY_WAIT_FOR_LOGIN=${WAIT_FOR_LOGIN}; exiting now."
            exit 1
            ;;
    esac

    local sleep_pid=""
    cleanup_wait() {
        log "Received shutdown signal while waiting for sign-in. Exiting."
        [ -n "$sleep_pid" ] && kill "$sleep_pid" 2>/dev/null || true
        exit 0
    }
    trap cleanup_wait TERM INT

    log "Waiting for sign-in to complete (checking every ${LOGIN_POLL_INTERVAL}s)..."
    while ! run_as_user "$REAL_BIN" login --status >/dev/null 2>&1; do
        sleep "$LOGIN_POLL_INTERVAL" &
        sleep_pid=$!
        wait "$sleep_pid" || true
        sleep_pid=""
    done

    trap - TERM INT
    log "Sign-in detected! Starting Remote Control headless daemon..."
}

setup_user_and_dirs

# Allow overriding CMD to run arbitrary commands (e.g. `docker compose run --rm agy agy login --no-browser`)
if [ "$#" -gt 0 ] && [ "$1" != "serve" ]; then
    exec_as_user "$@"
fi

log "Antigravity CLI version: $(run_as_user "$REAL_BIN" --version 2>&1 || echo unknown)"
log "Running as UID=${PUID} GID=${PGID} HOME=${HOME} WORKDIR=$(pwd)"

configure_instance_name
wait_for_login

# Re-apply AGY_INSTANCE_NAME if login created or modified config.json
configure_instance_name

log "Launching Antigravity Remote Control headless daemon (foreground)..."
log "Once connected, open https://antigravity.google.com and select this machine in the instance switcher."

exec_as_user "$REAL_BIN" remote-control serve
