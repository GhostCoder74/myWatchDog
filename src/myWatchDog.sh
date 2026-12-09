#!/bin/bash
# --------------------------------------------------------------------
# myWatchDog – Advanced Service & Process Monitor
# Copyright (C) 2025 Christian Klose <ghostcoder@gmx.de>
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.
# --------------------------------------------------------------------

# =====================================================================
# myWatchDog.sh – Universal Monitoring Script
# Config: /etc/myWatchDog/main.conf
# Services: /etc/myWatchDog/services/*.conf
# Params:
#  --test / -t           : Test mode (no real restarts)
#  --restart / -r        : Force restart (works in test)
#  --mode / -m <mode>    : daily | weekly | monthly
#  --get-chatid / -i     : Start OTP pairing workflow for Telegram
#  -h / --help           : show help
# =====================================================================

# Info Stuff
SCRIPT_NAME="myWatchDog.sh"
VERSION_MANUAL="v2026.12.06-1"
EMAIL="<ghostcoder@gmx.de>"
AUTHOR="Christian Klose"
LICENSE="GPL-3.0-or-later"
SPDX_ID="SPDX-License-Identifier: $LICENSE"
YEAR_NOW="$(date +%Y)"
((YEAR_NOW++))
YEARS="2025-$YEAR_NOW"
COPYRIGHT="Copyright (c) $YEARS $AUTHOR"

# Config Stuff
BASECONFIG="/etc/myWatchDog/main.conf"
SERVICE_DIR="/etc/myWatchDog/services"
STATE_DIR="/run/myWatchDog"
umask 077
mkdir -p "$STATE_DIR" || exit 1

TEST_MODE=0
FORCE_RESTART=0
MODE=""           # "daily" / "weekly" / "monthly"
MODE_SUFFIX=""    # computed from MODE: "", "_daily", ...

NL=$'\n'
TESTMODE_STR="!!! TESTMODE !!!"

SECRET_FILE="$STATE_DIR/myWatchDog.otp"

# ------------------------------
# Helper: help
# ------------------------------
show_help() {
cat <<EOF
Usage: $0 [options]

Options:
  --dry-run               No restarts or Telegram; check scripts still execute
  --service NAME          Select config basename (without .conf)
  --notify PREFIX MESSAGE Send direct notification
  --test-telegram         Send test message
  --test, -t              Test mode (no real restarts)
  --restart, -r           Force restart in test mode
  --mode, -m MODE         Mode: daily, weekly, monthly
  --get-chatid, -i        Start OTP pairing to get chat id via Telegram
  -h, --help              Show this help
EOF
}
# ---------------------------------------------------------------------------
# VERSION & INFO SYSTEM
# ---------------------------------------------------------------------------

# Automatische Versionserkennung
get_version() {
    local DATE=$(date +%Y.%m.%d)
    local TAG=$(git describe --tags --match "v${DATE}*" --abbrev=0 2>/dev/null)

    if [ -z "$TAG" ]; then
        echo "v${DATE}-1"
    else
        local NR=$(echo "$TAG" | sed 's/.*-\([0-9]\+\)$/\1/')
        NR=$((NR + 1))
        echo "v${DATE}-${NR}"
    fi
}

show_version() {
    local GIT_VERSION="$(git -C "$(dirname "$(readlink -f "$0")")" rev-parse --short HEAD 2>/dev/null)"
    local VERSION="$VERSION_MANUAL"

    local BUILD_DATE="$(date -r "$0" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date '+%Y-%m-%d %H:%M:%S')"

    echo ""
    echo "────────────────────────────────────────────────────────────"
    echo "  $SCRIPT_NAME – Version Information"
    echo "────────────────────────────────────────────────────────────"
    echo "SPDX-License-Identifier : $SPDX_ID"
    echo "Program Name            : $SCRIPT_NAME"
    echo "Version                 : $VERSION"
    echo "Author                  : $AUTHOR"
    echo "License                 : $LICENSE"
    echo "Copyright               : $COPYRIGHT"
    echo "Build Timestamp         : $BUILD_DATE"
    echo "Git Commit              : ${GIT_VERSION:-n/a}"
    echo "Script Path             : $(readlink -f "$0")"
    echo "────────────────────────────────────────────────────────────"
    echo ""
}

# JSON-Ausgabe für Version
show_version_json() {
    local GIT_VERSION="$(git -C "$(dirname "$(readlink -f "$0")")" rev-parse --short HEAD 2>/dev/null)"
    local VERSION="$VERSION_MANUAL"
    local BUILD_DATE="$(date -r "$0" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date '+%Y-%m-%d %H:%M:%S')"

    cat <<EOF
{
  "name": "$SCRIPT_NAME",
  "version": "$VERSION",
  "license": "$LICENSE",
  "spdx": "$SPDX_ID",
  "author": "$AUTHOR $EMAIL",
  "copyright": "$YEARS",
  "build_timestamp": "$BUILD_DATE",
  "git_version": "${GIT_VERSION:-n/a}",
  "script_path": "$(readlink -f "$0")"
}
EOF
}

# System-Informationsanzeige
show_info() {
    local SERVICE_DIR="/etc/myWatchDog/services"
    local CRON_LIST="$(grep -E 'myWatchDog\.sh' /etc/crontab)"

    echo ""
    echo "─────────────────────────────────────────────"
    echo "  myWatchDog – System Information"
    echo "─────────────────────────────────────────────"
    echo "Hostname              : $(hostname)"
    echo "OS                    : $(lsb_release -ds 2>/dev/null || echo $(uname -o))"
    echo "Kernel                : $(uname -r)"
    echo "Bash Version          : $BASH_VERSION"
    echo "Script Path           : $(readlink -f "$0")"
    echo ""
    echo "Services Directory    : $SERVICE_DIR"
    echo "Service Files Count   : $(ls -1 $SERVICE_DIR/*.conf 2>/dev/null | wc -l)"
    echo "Service Files:"
    ls -1 $SERVICE_DIR/*.conf 2>/dev/null | sed 's/^/  - /'
    echo ""
    echo "Cron Jobs:"
    if [ -n "$CRON_LIST" ]; then
        echo "$CRON_LIST"
    else
        echo "  (Keine Cronjobs für myWatchDog gefunden)"
    fi
    echo "─────────────────────────────────────────────"
    echo ""
}


# ------------------------------
# Parse args
# ------------------------------
while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run)
            DRY_RUN=1; TEST_MODE=1; shift ;;
        --service)
            [[ $# -ge 2 ]] || exit 2
            ONLY_SERVICE="$2"; shift 2 ;;
        --notify)
            [[ $# -ge 3 ]] || exit 2
            NOTIFY_PREFIX="$2"; NOTIFY_MESSAGE="$3"; shift 3 ;;
        --test-telegram)
            NOTIFY_PREFIX="Telegram-Test"; NOTIFY_MESSAGE="myWatchDog Verbindungstest"; shift ;;
        --test|-t)
            TEST_MODE=1
            shift
            ;;
        --restart|-r)
            FORCE_RESTART=1
            shift
            ;;
        --mode|-m)
            if [[ ${2:-} =~ ^(daily|weekly|monthly)$ ]]; then
                MODE="$2"
                MODE_SUFFIX="_$MODE"
                shift 2
            else
                echo "Error: --mode requires an argument (daily|weekly|monthly)"
                exit 2
            fi
            ;;
        --get-chatid|-i)
            SECRET=1
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        -v|--version)
            show_version
            exit 0
            ;;
        -j|--json)
            show_version_json
            exit 0
            ;;
        -s|--system-info)
            show_info
            exit 0
            ;;
            *)
            echo "Unknown option: $1"
            show_help
            exit 2
            ;;
    esac
done

# ------------------------------
# Utils
# ------------------------------
timestamp() { date '+%Y-%m-%d %H:%M:%S'; }

# Log into journalctl
log() {
    local TAG="$1"; shift
    local MSG="$*"
    logger -t "$TAG" "$MSG"
    echo "[$(timestamp)] $TAG: $MSG"
}

# Send telegram and parse response
send_telegram() {
    local PREFIX="$1"; shift
    local MSG="$*"
    [[ ${ALERT_ENABLED:-true} == false ]] && return 0
    if [[ ${DRY_RUN:-0} == 1 ]]; then
        printf 'DRY RUN: %s: %s\n' "$PREFIX" "$MSG"
        return 0
    fi
    local FULLMSG="📡 <b>Watchdog: </b><code>${PREFIX}</code>$NL$NL <b>Server:</b>$NL<pre>$(hostname -f)</pre>$NL<b>$(timestamp)</b>$NL$NL${MSG}"

    if [ -z "$TELEGRAM_BOT_TOKEN" ] || [ -z "$TELEGRAM_CHAT_ID" ]; then
        log telegram-watchdog "Telegram configuration missing"
        return 1
    fi

    local json_result
    json_result=$(curl -sS --connect-timeout 5 --max-time 20 -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
        -d chat_id="${TELEGRAM_CHAT_ID}" \
        --data-urlencode text="$FULLMSG" \
        -d parse_mode="HTML") || { log telegram-watchdog "Telegram transport failed"; return 1; }

    # parse success or error
    # If success -> [, ok:true, result.message_id]
    # If error   -> [, ok:false, error_code, description]
    local tg_result
    tg_result=($(jq -r '
        if .ok == true then
            [(.ok|tostring), (.result.message_id|tostring)]
        else
            [(.ok|tostring), (.error_code|tostring), (.description)]
        end | @tsv' <<< "$json_result"))

    if [ "${tg_result[0]}" = "true" ]; then
        log "telegram-watchdog[${PREFIX}]" "TG send ok, msg_id=${tg_result[1]}"
    else
        log "telegram-watchdog[${PREFIX}]" "TG send failed"
        return 1
    fi
}

# ------------------------------
# INI parser (robust against spaces around '=')
# ------------------------------
get_ini_value() {
    local file="$1"
    local section="$2"
    local key="$3"
        
    awk -F'=' -v section="[$section]" -v key="$key" '
        function trim(s) {
            sub(/^[ \t\r\n]+/, "", s)
            sub(/[ \t\r\n]+$/, "", s)
            return s
        }
        $0 == section { in_section=1; next }
        /^\[.*\]/ { in_section=0 }
        in_section {
            k = trim($1)
            v = trim(substr($0, index($0,"=")+1))
            if (k == key) {
                print v
                exit
            }
        }   
    ' "$file"
} 

# ------------------------------
# OTP / pairing
# ------------------------------
get_secret() {
    # loop: generate OTP, wait for user to confirm "GESENDET"
    while true; do
        OTP=$(shuf -i 100000-999999 -n 1)
        EXPIRE=$(( $(date +%s) + 120 ))
        echo "${OTP}:${EXPIRE}" > "$SECRET_FILE"
        chmod 600 "$SECRET_FILE"

        echo ""
        echo "Bitte das in der Telegram Gruppe senden, wo Sie Ihren myWatchDog Bot hinzugefügt haben:"
        echo ""
        echo "   /getchatid $OTP"
        echo ""
        echo "Das Secret ist 2 Minuten gültig (bis: $(date -d @$EXPIRE))."
        echo -n 'Wenn gesendet, bitte GESENDET eingeben (in Großbuchstaben): '

        read -r USER_INPUT

        NOW=$(date +%s)
        if [ "$NOW" -ge "$EXPIRE" ]; then
            echo ""
            echo "⛔ Zeit überschritten! Secret war nur 2 Minuten gültig. Erzeuge neues Secret..."
            continue    # new OTP and new timeout
        fi

        if [ "$USER_INPUT" = "GESENDET" ]; then
            get_chat_id "$OTP"
            return $?
        else
            echo "❌ Ungültige Eingabe! Versuche es erneut (neues Secret wird erzeugt)."
            continue    # regenerate OTP per your earlier requirement
        fi
    done
}

# ------------------------------
# get_chat_id: looks up the /getchatid <OTP> message in updates
# ------------------------------
get_chat_id() {
    local secret="$1"
    local PREFIX="Get-Chat-Id"
    if [ -z "$secret" ]; then
        echo "ERROR: No SECRET given!"
        return 1
    fi
    local json_result
    json_result=$(curl -s -X GET "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/getUpdates")
    # select last matching message with exact text "/getchatid <secret>"
    chat_id=$(jq -r --arg sec "$secret" '
        [.result[] | select(.message and (.message.text == ("/getchatid " + $sec))) | .message.chat.id]
        | if length>0 then .[-1] else "" end' <<< "$json_result")
    chat_title=$(jq -r --arg sec "$secret" '
        [.result[] | select(.message and (.message.text == ("/getchatid " + $sec))) | .message.chat.title]
        | if length>0 then .[-1] else "" end' <<< "$json_result")

    if [ -z "$chat_id" ]; then
        echo "ERROR: No SECRET found in bot updates."
        return 1
    fi

    log "telegram-watchdog[${PREFIX}]" "Found chat_id=${chat_id} title='${chat_title}' for secret=${secret}"
    echo "Die Chat-ID lautet: \"$chat_id\""
    echo "Der Chat-Titel lautet: \"$chat_title\""

    rm -f "$SECRET_FILE"
    return 0
}

# ------------------------------
# perform_cmd / perform_restart
# ------------------------------
perform_cmd() {
    local name="$1"; local tag="$2"; local prefix="$3"; shift 3
    local cmd="$*"

    local jq_filter='
        def display: gsub("%0[Aa]"; "\n") | gsub("%20"; " ");
        if has("message") then .message | display
        else to_entries | map("<b>" + .key + "</b>: " + (.value | display)) | join("\n")
        end'
    local result
    local raw rc=0
    [[ -n "$cmd" ]] || { log "$tag" "No script configured"; return 1; }
    raw=$(timeout 180 bash -c "$cmd") || rc=$?
    if ! result=$(jq -er "$jq_filter" <<< "$raw" 2>/dev/null); then
        result="Invalid JSON from $name"; rc=1
    fi
    if (( rc != 0 )); then
        send_telegram "$prefix" "❌ $name: check failed (exit $rc)"
        return 1
    fi

    if [[ ${DRY_RUN:-0} == 1 ]] || { [ "$TEST_MODE" -eq 1 ] && [ "$FORCE_RESTART" -eq 0 ]; }; then
        log "$tag" "$TESTMODE_STR: simulated run of $name"
        send_telegram "$prefix${MODE_SUFFIX}" "$TESTMODE_STR$NL<pre>$name simulated</pre>$NL$result"
    else
        log "$tag" "run: $cmd"
        log "$tag" "result: $result"
        send_telegram "$prefix${MODE_SUFFIX}" "<pre>$name executed</pre>$NL$result"
    fi
}

perform_restart() {
    local name="$1"; local cmd="$2"; local tag="$3"; local prefix="$4"
    if [[ "$AUTO_RESTART" != true || -z "$cmd" ]]; then
        send_telegram "$prefix" "❌ $name: Fehler erkannt; automatischer Neustart deaktiviert."
        return
    fi

    if [[ ${DRY_RUN:-0} == 1 ]] || { [ "$TEST_MODE" -eq 1 ] && [ "$FORCE_RESTART" -eq 0 ]; }; then
        log "$tag" "$TESTMODE_STR: simulated restart of $name"
        send_telegram "$prefix${MODE_SUFFIX}" "$TESTMODE_STR$NL<pre>Restart simulated: $name</pre>"
    else
        log "$tag" "restart: $cmd"
        if timeout 120 bash -c "$cmd"; then
            send_telegram "$prefix${MODE_SUFFIX}" "🔁<pre>$name restarted</pre>$NL Dienstzustand separat prüfen."
        else
            send_telegram "$prefix${MODE_SUFFIX}" "❌ Neustartbefehl für $name fehlgeschlagen."
            return 1
        fi
    fi
}

# ------------------------------
# check_systemd_service -> returns 0=OK,1=warn(stalled),2=restart needed
# ------------------------------
check_systemd_service() {
    local SVC="$1"

    local ACTIVE
    ACTIVE=$(systemctl is-active "$SVC" 2>/dev/null)
    local FAILED
    FAILED=$(systemctl is-failed "$SVC" 2>/dev/null)
    local SUB
    SUB=$(systemctl show -p SubState "$SVC" | cut -d= -f2)

    local PID
    PID=$(systemctl show -p MainPID "$SVC" | cut -d= -f2)

    [[ "$ACTIVE" == activating ]] && return 1
    [[ "$ACTIVE" == active ]] || return 2
    [[ "$SUB" == exited ]] && return 0
    [[ "$PID" =~ ^[1-9][0-9]*$ ]] || return 2
    local state
    state=$(ps -o s= -p "$PID" 2>/dev/null) || return 2
    [[ "$state" == Z ]] && return 2
    [[ "$state" == D ]] && return 1
    return 0
}

check_process() {
    local pid state
    while read -r pid; do
        state=$(ps -o s= -p "$pid" 2>/dev/null) || continue
        [[ "$state" == Z ]] && continue
        [[ "$state" == D ]] && continue
        return 0
    done < <(pgrep -x -- "$1")
    return 2
}

# ------------------------------
# Load main config
# ------------------------------
if [ ! -f "$BASECONFIG" ]; then
    echo "❌ Fehler: $BASECONFIG nicht gefunden!"
    exit 1
fi

LOG_TAG=$(get_ini_value "$BASECONFIG" "General" "log_tag")
TELEGRAM_BOT_TOKEN=$(get_ini_value "$BASECONFIG" "Telegram" "bot_token")
# pick chat id by mode suffix (empty, _daily, _weekly, _monthly)
TELEGRAM_CHAT_ID=$(get_ini_value "$BASECONFIG" "Telegram" "chat_id${MODE_SUFFIX}")
DBG_TG_JSON=$(get_ini_value "$BASECONFIG" "Telegram" "dbg_json")
DBG_TG_JSON=${DBG_TG_JSON:-false}
CPU_DEFAULT=$(get_ini_value "$BASECONFIG" "Defaults" "cpu_threshold")
[ -z "$LOG_TAG" ] && LOG_TAG="mywatchdog"

if [[ -n ${NOTIFY_PREFIX:-} ]]; then
    send_telegram "$NOTIFY_PREFIX" "$NOTIFY_MESSAGE"
    exit $?
fi

# If user asked for OTP flow
if [ -n "${SECRET:-}" ]; then
    get_secret
    exit $?
fi

# ------------------------------
# Main loop: iterate services
# ------------------------------
for CONF in "$SERVICE_DIR"/*.conf; do
    [ ! -f "$CONF" ] && continue
    [[ -z ${ONLY_SERVICE:-} || $(basename "$CONF" .conf) == "$ONLY_SERVICE" ]] || continue

    # defaults (global)
    NOTIFY_SUCCESS=$(get_ini_value "$BASECONFIG" "Telegram" "notify_success")
    NOTIFY_SUCCESS=${NOTIFY_SUCCESS:-false}
    LOG_NOTIFY_SUCCESS=$(get_ini_value "$BASECONFIG" "Logging" "notify_success")
    LOG_NOTIFY_SUCCESS=${LOG_NOTIFY_SUCCESS:-false}

    SECTION=$(grep -o '^\[[A-Za-z]\+\]' "$CONF" | head -1 | tr -d '[]')

    SERVICE_NAME=$(get_ini_value "$CONF" "Service" "name")
    PROCESS_NAME=$(get_ini_value "$CONF" "Process" "name")
    TYPE=$(get_ini_value "$CONF" "Service" "type")
    [ -z "$TYPE" ] && TYPE=$(get_ini_value "$CONF" "Process" "type")

    CPU_THRESHOLD=$(get_ini_value "$CONF" "Service" "cpu_threshold")
    [ -z "$CPU_THRESHOLD" ] && CPU_THRESHOLD=$(get_ini_value "$CONF" "Process" "cpu_threshold")
    [ -z "$CPU_THRESHOLD" ] && CPU_THRESHOLD="$CPU_DEFAULT"

    RESTART_CMD=$(get_ini_value "$CONF" "Service" "restart_cmd")
    [ -z "$RESTART_CMD" ] && RESTART_CMD=$(get_ini_value "$CONF" "Process" "restart_cmd")

    SCRIPT_CMD=$(get_ini_value "$CONF" "Service" "script_cmd${MODE_SUFFIX}")
    [ -z "$SCRIPT_CMD" ] && SCRIPT_CMD=$(get_ini_value "$CONF" "Script" "script_cmd${MODE_SUFFIX}")

    [ -z "$SCRIPT_CMD" ] && SCRIPT_CMD=$(get_ini_value "$CONF" "Service" "script_cmd")
    ALERT_PREFIX=$(get_ini_value "$CONF" "Alert" "message_prefix")
    ALERT_ENABLED=$(get_ini_value "$CONF" "Alert" "enabled")
    AUTO_RESTART=$(get_ini_value "$CONF" "Service" "auto_restart")
    [ -z "$AUTO_RESTART" ] && AUTO_RESTART=$(get_ini_value "$CONF" "Process" "auto_restart")
    AUTO_RESTART=${AUTO_RESTART:-false}
    TAG=$(get_ini_value "$CONF" "Logging" "tag")
    [ -z "$TAG" ] && TAG="$LOG_TAG"

    STATEFILE="$STATE_DIR/$(basename "$CONF" .conf).state"

    # per-service override of notify flags
    if [[ "$(get_ini_value "$CONF" "Telegram" "notify_success")" == "true" ]]; then
        NOTIFY_SUCCESS="true"
    fi
    if [[ "$(get_ini_value "$CONF" "Logging" "notify_success")" == "true" ]]; then
        LOG_NOTIFY_SUCCESS="true"
    fi

    # Security: skip if no name configured
    if [ -z "$SERVICE_NAME" ] && [ -z "$PROCESS_NAME" ]; then
        log "$TAG" "⚠ Kein Name in $CONF gefunden, übersprungen"
        continue
    fi

    # ------------------------------
    # systemd
    # ------------------------------
    if [ "$TYPE" = "systemd" ]; then
        CHECK=0
        check_systemd_service "$SERVICE_NAME" || CHECK=$?
        case "$CHECK" in
            0)
                [ "$NOTIFY_SUCCESS" = "true" ] && send_telegram "$ALERT_PREFIX" "✅ Service $SERVICE_NAME läuft normal"
                [ "$LOG_NOTIFY_SUCCESS" = "true" ] && log "$TAG" "✅ Service $SERVICE_NAME läuft normal"
                ;;
            1)
                log "$TAG" "⚠ $SERVICE_NAME ist im Übergang oder wartet auf I/O"
                ;;
            2)
                log "$TAG" "❌ $SERVICE_NAME Fehler erkannt"
                perform_restart "$SERVICE_NAME" "$RESTART_CMD" "$TAG" "$ALERT_PREFIX"
                ;;
            *)
                log "$TAG" "❓ Unbekannter Fehlercode: $CHECK"
                ;;
        esac
        # cleanup per-service statefiles: keep cputime for next run, remove stalled if OK
        # statefiles are maintained inside check_ functions; do not overwrite here
        continue
    fi

    # ------------------------------
    # script type
    # ------------------------------
    if [ "$TYPE" = "script" ]; then
        log "$TAG" "$SERVICE_NAME wird nun ausgeführt!"
        perform_cmd "$SERVICE_NAME" "$TAG" "$ALERT_PREFIX" "$SCRIPT_CMD"
        continue
    fi

    # ------------------------------
    # process
    # ------------------------------
    if [ "$TYPE" = "process" ]; then
        CHECK=0
        check_process "$PROCESS_NAME" || CHECK=$?
        case "$CHECK" in
            0)
                [ "$NOTIFY_SUCCESS" = "true" ] && send_telegram "$ALERT_PREFIX" "✅ Prozess $PROCESS_NAME läuft normal"
                [ "$LOG_NOTIFY_SUCCESS" = "true" ] && log "$TAG" "✅ Prozess $PROCESS_NAME läuft normal"
                ;;
            1)
                log "$TAG" "⚠ Prozess $PROCESS_NAME wartet auf I/O"
                ;;
            2)
                log "$TAG" "❌ Prozess $PROCESS_NAME Fehler erkannt"
                perform_restart "$PROCESS_NAME" "$RESTART_CMD" "$TAG" "$ALERT_PREFIX"
                ;;
            *)
                log "$TAG" "❓ Unbekannter Fehlercode: $CHECK"
                ;;
        esac
        continue
    fi

done

exit 0
