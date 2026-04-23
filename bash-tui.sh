#!/usr/bin/env bash
# TUI zum Browsen und Ausführen von Bash-Funktionen aus einer Quelldatei.
set -euo pipefail

# ── Farben & Styles ───────────────────────────────────────────────────────────
C_RESET='\033[0m'
C_BOLD='\033[1m'
C_DIM='\033[2m'
C_REV='\033[7m'
C_GREEN='\033[0;32m'
C_YELLOW='\033[1;33m'
C_CYAN='\033[0;36m'
C_RED='\033[0;31m'
C_BLUE='\033[0;34m'

# ── Terminal-Steuerung ────────────────────────────────────────────────────────
_mv()         { printf '\033[%d;%dH' "$1" "$2"; }
_clear_all()  { printf '\033[2J\033[H'; }
_hide_cur()   { printf '\033[?25l'; }
_show_cur()   { printf '\033[?25h'; }
_alt_on()     { tput smcup; }
_alt_off()    { tput rmcup; }

get_term_size() {
    TERM_ROWS=$(tput lines)
    TERM_COLS=$(tput cols)
}

# ── Box-Zeichnen ──────────────────────────────────────────────────────────────
# draw_box ROW COL HEIGHT WIDTH [TITLE]
draw_box() {
    local row=$1 col=$2 h=$3 w=$4 title="${5:-}"
    local bot=$(( row + h - 1 ))
    local right=$(( col + w - 1 ))
    local inner=$(( w - 2 ))

    _mv "$row" "$col"
    if [[ -n "$title" ]]; then
        local tlen=$(( ${#title} + 2 ))
        local lpad=$(( (inner - tlen) / 2 ))
        local rpad=$(( inner - tlen - lpad ))
        printf '┌'
        printf '─%.0s' $(seq 1 "$lpad")
        printf ' %s ' "$title"
        printf '─%.0s' $(seq 1 "$rpad")
        printf '┐'
    else
        printf '┌'; printf '─%.0s' $(seq 1 "$inner"); printf '┐'
    fi

    for (( r = row + 1; r < bot; r++ )); do
        _mv "$r" "$col";   printf '│'
        _mv "$r" "$right"; printf '│'
    done

    _mv "$bot" "$col"
    printf '└'; printf '─%.0s' $(seq 1 "$inner"); printf '┘'
}

# ── Funktionen aus Datei extrahieren ─────────────────────────────────────────
extract_functions() {
    local file=$1
    # Erkennt: "function foo", "foo()", "function foo()"
    grep -E '^[[:space:]]*(function[[:space:]]+[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*(\(\))?|[a-zA-Z_][a-zA-Z0-9_]*[[:space:]]*\(\))[[:space:]]*\{?' \
        "$file" \
        | sed -E 's/^[[:space:]]*(function[[:space:]]+)?([a-zA-Z_][a-zA-Z0-9_]*)[[:space:]]*(\(\))?.*$/\2/' \
        | grep -v '^$' \
        | sort -u
}

# ── Header ────────────────────────────────────────────────────────────────────
draw_header() {
    local title="Bash Function TUI  ─  ${SOURCE_FILE}"
    local pad=$(( (TERM_COLS - ${#title} - 4) / 2 ))
    _mv 1 1
    printf "${C_BOLD}${C_CYAN}"
    printf '═%.0s' $(seq 1 "$TERM_COLS")
    _mv 2 1
    printf '%*s' "$pad" ''
    printf '  %s  ' "$title"
    _mv 3 1
    printf '═%.0s' $(seq 1 "$TERM_COLS")
    printf "${C_RESET}"
}

# ── Footer ────────────────────────────────────────────────────────────────────
draw_footer() {
    local help=" [↑↓] Navigieren  [Enter] Ausführen  [/] Suchen  [Esc] Suche löschen  [q] Beenden"
    _mv $(( TERM_ROWS - 1 )) 1
    printf "${C_DIM}"
    printf '─%.0s' $(seq 1 "$TERM_COLS")
    _mv "$TERM_ROWS" 1
    printf '%s' "$help"
    printf "${C_RESET}"
}

# ── Sucheingabe am unteren Rand ───────────────────────────────────────────────
draw_search_bar() {
    local search=$1
    _mv $(( TERM_ROWS - 1 )) 1
    printf "${C_YELLOW}${C_BOLD}"
    printf '─%.0s' $(seq 1 "$TERM_COLS")
    _mv "$TERM_ROWS" 1
    printf " Suche: %s█%s" "$search" "${C_RESET}"
    printf '%*s' $(( TERM_COLS - ${#search} - 10 )) ''
}

# ── Funktionsliste ────────────────────────────────────────────────────────────
# Schreibt in globale FILTERED_FUNCTIONS
draw_list() {
    local selected=$1 search=$2
    local list_top=4
    local list_h=$(( TERM_ROWS - 6 ))
    local list_w=$(( TERM_COLS / 2 - 1 ))

    # Filtern
    FILTERED_FUNCTIONS=()
    for fn in "${FUNCTIONS[@]}"; do
        [[ -z "$search" || "$fn" == *"$search"* ]] && FILTERED_FUNCTIONS+=("$fn")
    done

    # selected klemmen
    local count=${#FILTERED_FUNCTIONS[@]}
    (( selected >= count && count > 0 )) && selected=$(( count - 1 ))

    local title="Funktionen (${count})"
    draw_box "$list_top" 1 $(( list_h + 2 )) $(( list_w + 2 )) "$title"

    local scroll=0
    (( selected >= list_h )) && scroll=$(( selected - list_h + 1 ))

    local inner=$(( list_w - 1 ))
    for (( i = 0; i < list_h; i++ )); do
        local idx=$(( i + scroll ))
        _mv $(( list_top + 1 + i )) 2
        if (( idx < count )); then
            local fn="${FILTERED_FUNCTIONS[$idx]}"
            local disp="$fn"
            (( ${#disp} > inner - 4 )) && disp="${disp:0:$(( inner - 7 ))}..."
            if (( idx == selected )); then
                printf "${C_REV}${C_GREEN} ► %-*s${C_RESET}" $(( inner - 3 )) "$disp"
            else
                printf "   %-*s" $(( inner - 3 )) "$disp"
            fi
        else
            printf '%*s' "$inner" ''
        fi
    done
}

# ── Vorschau-Pane ─────────────────────────────────────────────────────────────
draw_preview() {
    local func_name=$1
    local pv_top=4
    local pv_left=$(( TERM_COLS / 2 + 1 ))
    local pv_h=$(( TERM_ROWS - 6 ))
    local pv_w=$(( TERM_COLS - pv_left + 1 ))
    local inner_w=$(( pv_w - 2 ))

    local title="${func_name:-─ keine Auswahl ─}"
    draw_box "$pv_top" "$pv_left" $(( pv_h + 2 )) "$pv_w" "$title"

    [[ -z "$func_name" ]] && return

    local lines=()
    while IFS= read -r line; do
        lines+=("$line")
    done < <(declare -f "$func_name" 2>/dev/null || echo "(nicht geladen)")

    local max_lines=$pv_h
    for (( i = 0; i < max_lines && i < ${#lines[@]}; i++ )); do
        _mv $(( pv_top + 1 + i )) $(( pv_left + 1 ))
        local line="${lines[$i]}"
        # Syntax-Highlighting light: Keywords
        line=$(printf '%s' "$line" | sed \
            -e "s/\b\(function\|return\|local\|if\|then\|fi\|for\|do\|done\|while\|case\|esac\|in\|echo\|printf\)\b/$(printf '\033[0;33m')\1$(printf '\033[0;36m')/g")
        local raw="${lines[$i]}"
        (( ${#raw} > inner_w )) && line="${line:0:$(( inner_w + 50 ))}${C_DIM}…${C_RESET}"
        printf "${C_CYAN}%s${C_RESET}" "$line"
        printf '%*s' $(( inner_w - ${#raw} < 0 ? 0 : inner_w - ${#raw} )) ''
    done
}

# ── Funktion ausführen ────────────────────────────────────────────────────────
execute_function() {
    local func_name=$1

    _show_cur
    _alt_off

    printf '\n%b%b Ausführen: %s%b\n' "${C_BOLD}" "${C_GREEN}" "$func_name" "${C_RESET}"
    printf '%b' "${C_DIM}"
    printf '─%.0s' $(seq 1 60)
    printf '%b\n\n' "${C_RESET}"

    # Prüfen ob Argumente erwartet werden (einfache Heuristik: $1 $2 etc.)
    local body
    body=$(declare -f "$func_name" 2>/dev/null)
    local needs_args=false
    grep -qE '\$\{?[1-9]' <<< "$body" && needs_args=true

    local args=()
    if $needs_args; then
        printf '%bFunktion erwartet Argumente.%b\n' "${C_YELLOW}" "${C_RESET}"
        printf 'Argumente eingeben (leer lassen für keine): '
        read -r arg_input
        [[ -n "$arg_input" ]] && read -ra args <<< "$arg_input"
    fi

    printf '\n'
    "$func_name" "${args[@]}"
    local rc=$?
    printf '\n'
    printf '%b' "${C_DIM}"
    printf '─%.0s' $(seq 1 60)
    printf '%b\n' "${C_RESET}"
    if (( rc == 0 )); then
        printf '%bErfolgreich beendet (Exit-Code: %d)%b\n' "${C_GREEN}" "$rc" "${C_RESET}"
    else
        printf '%bFunktion beendet mit Exit-Code: %d%b\n' "${C_RED}" "$rc" "${C_RESET}"
    fi

    printf '\n%bBelieige Taste drücken zum Zurückkehren…%b' "${C_YELLOW}" "${C_RESET}"
    read -rsn1

    _alt_on
    _hide_cur
}

# ── Haupt-Schleife ────────────────────────────────────────────────────────────
main_tui() {
    local selected=0
    local search=""
    local search_mode=false

    _alt_on
    _hide_cur

    # Cleanup bei Exit
    trap '_show_cur; _alt_off; exit 0' EXIT INT TERM WINCH

    # Bei WINCH neu zeichnen (Resize)
    trap 'get_term_size; draw_screen' WINCH

    draw_screen() {
        get_term_size
        _clear_all
        draw_header
        if $search_mode; then
            draw_search_bar "$search"
        else
            draw_footer
        fi
        draw_list "$selected" "$search"
        local cur_func=""
        (( ${#FILTERED_FUNCTIONS[@]} > 0 && selected < ${#FILTERED_FUNCTIONS[@]} )) \
            && cur_func="${FILTERED_FUNCTIONS[$selected]}"
        draw_preview "$cur_func"
    }

    while true; do
        draw_screen

        # Eingabe lesen
        local key
        IFS= read -rsn1 key

        if $search_mode; then
            # Im Such-Modus: Zeichen akkumulieren
            if [[ "$key" == $'\x1b' ]]; then
                # Escape: Suche leeren und verlassen
                search=""
                search_mode=false
                selected=0
            elif [[ "$key" == $'\x7f' || "$key" == $'\b' ]]; then
                [[ -n "$search" ]] && search="${search:0:-1}"
                selected=0
            elif [[ "$key" == "" ]]; then
                # Enter: Such-Modus verlassen, Auswahl behalten
                search_mode=false
            else
                search+="$key"
                selected=0
            fi
            continue
        fi

        # Normal-Modus
        if [[ "$key" == $'\x1b' ]]; then
            local seq
            IFS= read -rsn2 -t 0.15 seq || true
            case "$seq" in
                '[A') # Pfeil hoch
                    (( selected > 0 )) && (( selected-- ))
                    ;;
                '[B') # Pfeil runter
                    local max=$(( ${#FILTERED_FUNCTIONS[@]} - 1 ))
                    (( selected < max )) && (( selected++ ))
                    ;;
                '[5') # Page Up
                    IFS= read -rsn1 -t 0.05 _ || true  # tilde wegessen
                    (( selected -= 10 ))
                    (( selected < 0 )) && selected=0
                    ;;
                '[6') # Page Down
                    IFS= read -rsn1 -t 0.05 _ || true
                    local max=$(( ${#FILTERED_FUNCTIONS[@]} - 1 ))
                    (( selected += 10 ))
                    (( selected > max )) && selected=$max
                    ;;
            esac

        elif [[ "$key" == "" ]]; then
            # Enter: Funktion ausführen
            if (( ${#FILTERED_FUNCTIONS[@]} > 0 )); then
                local fn="${FILTERED_FUNCTIONS[$selected]}"
                execute_function "$fn"
            fi

        elif [[ "$key" == "/" ]]; then
            search_mode=true

        elif [[ "$key" == "g" ]]; then
            selected=0

        elif [[ "$key" == "G" ]]; then
            selected=$(( ${#FILTERED_FUNCTIONS[@]} - 1 ))
            (( selected < 0 )) && selected=0

        elif [[ "$key" == "q" || "$key" == "Q" ]]; then
            break
        fi
    done
}

# ── Einstiegspunkt ────────────────────────────────────────────────────────────
main() {
    if [[ $# -lt 1 ]]; then
        printf 'Verwendung: %s <quelldatei.sh>\n' "$0" >&2
        printf 'Beispiel:   %s meine_funktionen.sh\n' "$0" >&2
        exit 1
    fi

    SOURCE_FILE="$1"

    if [[ ! -f "$SOURCE_FILE" ]]; then
        printf 'Fehler: Datei "%s" nicht gefunden.\n' "$SOURCE_FILE" >&2
        exit 1
    fi

    # Datei sourcen
    # shellcheck disable=SC1090
    if ! source "$SOURCE_FILE" 2>/tmp/bash-tui-source-err; then
        printf 'Warnung: Fehler beim Sourcen von "%s":\n' "$SOURCE_FILE" >&2
        cat /tmp/bash-tui-source-err >&2
    fi

    # Funktionen extrahieren
    mapfile -t FUNCTIONS < <(extract_functions "$SOURCE_FILE")

    if (( ${#FUNCTIONS[@]} == 0 )); then
        printf 'Keine Funktionen in "%s" gefunden.\n' "$SOURCE_FILE" >&2
        exit 1
    fi

    FILTERED_FUNCTIONS=("${FUNCTIONS[@]}")

    main_tui
}

main "$@"
