#!/usr/bin/env bash
set -euo pipefail

LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$LIB_DIR/lib.sh"

require_tools bash python3 openclaw curl || exit 1

OPENCLAW_BIN="$(get_openclaw_bin)"
GATEWAY_LABEL="$(get_gateway_label)"
GATEWAY_PLIST="$(get_gateway_plist_path)"
WATCHDOG_LABEL="ai.openclaw.watchdog"
WATCHDOG_INSTALL_SCRIPT="$LIB_DIR/watchdog-install.sh"
LOG_DIR="${OPENCLAW_LOG_DIR:-$HOME/.openclaw/logs}"
LOG_FILE="$LOG_DIR/full-restart.log"

mkdir -p "$LOG_DIR"

ts() { date '+%Y-%m-%d %H:%M:%S'; }
log() { printf '[%s] %s\n' "$(ts)" "$1" | tee -a "$LOG_FILE"; }

log "Starting full restart"
log "Using OpenClaw binary: $OPENCLAW_BIN"

if [[ ! -f "$GATEWAY_PLIST" ]]; then
  log "Gateway plist missing; installing gateway service"
  "$OPENCLAW_BIN" gateway install | tee -a "$LOG_FILE"
else
  log "Gateway plist present: $GATEWAY_PLIST"
fi

RECOVERY_LOG="$(mktemp "/tmp/openclaw-ops-plus-full-restart.XXXXXX")"
cleanup() {
  rm -f "$RECOVERY_LOG"
}
trap cleanup EXIT

if RECOVERY_PATH="$(recover_gateway_service "$RECOVERY_LOG")"; then
  log "Recovery command completed via $RECOVERY_PATH"
else
  log "Recovery command failed; last output: $(tail_single_line "$RECOVERY_LOG")"
fi

sleep 5

HTTP_STATUS="$(gateway_http_status)"
if gateway_healthy "$HTTP_STATUS"; then
  log "Gateway healthy after recovery (HTTP $HTTP_STATUS)"
else
  log "Gateway still unhealthy after recovery (HTTP $HTTP_STATUS)"
fi

log "Running doctor --fix"
"$OPENCLAW_BIN" doctor --fix 2>&1 | tee -a "$LOG_FILE" || true

if [[ -f "$WATCHDOG_INSTALL_SCRIPT" ]]; then
  log "Refreshing watchdog LaunchAgent"
  bash "$WATCHDOG_INSTALL_SCRIPT" 2>&1 | tee -a "$LOG_FILE" || true
  launchctl kickstart -k "gui/$(id -u)/$WATCHDOG_LABEL" >>"$LOG_FILE" 2>&1 || true
fi

log "Final OpenClaw status"
"$OPENCLAW_BIN" status 2>&1 | tee -a "$LOG_FILE" || true
log "Full restart complete"
