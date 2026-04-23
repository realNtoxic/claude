#!/usr/bin/env bash
# Beispiel-Quelldatei mit verschiedenen Bash-Funktionen

greet_user() {
    local name="${1:-Welt}"
    echo "Hallo, ${name}!"
}

show_date() {
    echo "Aktuelles Datum: $(date '+%d.%m.%Y %H:%M:%S')"
}

system_info() {
    echo "Hostname:   $(hostname)"
    echo "Kernel:     $(uname -r)"
    echo "Uptime:     $(uptime -p 2>/dev/null || uptime)"
    echo "CPU-Kerne:  $(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo '?')"
    echo "RAM (gesamt): $(free -h 2>/dev/null | awk '/^Mem:/{print $2}' || echo '?')"
}

list_large_files() {
    local dir="${1:-.}"
    local min_size="${2:-1M}"
    echo "Dateien größer als ${min_size} in '${dir}':"
    find "$dir" -maxdepth 3 -type f -size "+${min_size}" 2>/dev/null \
        | sort | head -20
}

function countdown() {
    local secs="${1:-5}"
    echo "Countdown von ${secs}:"
    for (( i = secs; i > 0; i-- )); do
        printf '\r  %d…  ' "$i"
        sleep 1
    done
    printf '\r  Fertig!   \n'
}

random_password() {
    local length="${1:-16}"
    local charset='A-Za-z0-9!@#$%^&*()'
    LC_ALL=C tr -dc "$charset" </dev/urandom 2>/dev/null | head -c "$length"
    echo
}

function show_disk_usage() {
    echo "Festplattennutzung:"
    df -h 2>/dev/null | grep -v tmpfs | grep -v udev | head -15
}

check_command() {
    local cmd="${1:-ls}"
    if command -v "$cmd" &>/dev/null; then
        echo "✓ Kommando '${cmd}' ist verfügbar: $(command -v "$cmd")"
    else
        echo "✗ Kommando '${cmd}' ist NICHT verfügbar."
        return 1
    fi
}

repeat_string() {
    local str="${1:-=}"
    local count="${2:-40}"
    printf '%s' "$(printf '%*s' "$count" | tr ' ' "$str")"
    echo
}

show_environment() {
    echo "Ausgewählte Umgebungsvariablen:"
    for var in HOME USER SHELL PATH TERM LANG; do
        printf '  %-8s = %s\n' "$var" "${!var:-<nicht gesetzt>}"
    done
}
