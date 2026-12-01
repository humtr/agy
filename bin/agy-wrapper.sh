#!/usr/bin/env bash
# agy termux managed launcher
set -euo pipefail

official_agy="$HOME/.local/lib/agy/official/agy"
profile_root="${AGY_PROFILE_ROOT:-$HOME/.agy-profiles}"

usage_error() {
    printf '%s\n' "$1" >&2
    exit 2
}

set_timezone() {
    if [[ -z ${TZ:-} && -x /system/bin/getprop ]]; then
        local timezone
        if timezone=$(/system/bin/getprop persist.sys.timezone) && [[ -n "$timezone" ]]; then
            export TZ="$timezone"
        fi
    fi
}

filter_startup_warning() {
    local first_line
    local timezone_warning='^ERROR: logging before google[.]Init: I[0-9]{4} [0-9:.]+[[:space:]]+[0-9]+ server_zerog[.]go:[0-9]+] Initialized Android local timezone to [[:alnum:]_+./-]+$'
    # After the first line, stream stderr as bytes, including TUI escape sequences.
    if IFS= read -r first_line; then
        if [[ ! "$first_line" =~ $timezone_warning ]]; then
            printf '%s\n' "$first_line"
        fi
    elif [[ -n "$first_line" ]]; then
        printf '%s' "$first_line"
    fi
    exec cat
}

run_official() {
    if [[ ! -f "$official_agy" || ! -x "$official_agy" || -L "$official_agy" ]]; then
        printf 'agy: official CLI missing at %s. Run agy setup.\n' "$official_agy" >&2
        exit 1
    fi
    set_timezone
    if [[ ${AGY_SHOW_STARTUP_TIMEZONE:-0} == 1 ]]; then
        exec "$official_agy" "$@"
    fi
    exec "$official_agy" "$@" 2> >(filter_startup_warning >&2)
}

valid_profile_name() {
    case "$1" in
        ''|termux|-*|.*|*/*|*..*|*[[:space:]]*) return 1 ;;
    esac
}

apply_profile() {
    local directory="$1"
    [[ -d "$directory" ]] || usage_error "agy profile: directory not found: $directory"
    export HOME="$directory"
    export XDG_CONFIG_HOME="$directory/.config"
    export XDG_CACHE_HOME="$directory/.cache"
    export XDG_DATA_HOME="$directory/.local/share"
    export XDG_STATE_HOME="$directory/.local/state"
}

run_user_cli() {
    if [[ -n ${AGY_PROFILE_HOME:-} ]]; then
        apply_profile "$AGY_PROFILE_HOME"
    fi
    run_official "$@"
}

run_interactive() {
    if [[ ${AGY_MOUSE:-1} != 0 && -t 0 && -t 1 ]] && command -v tmux >/dev/null; then
        exec env -u TMUX -u TMUX_PANE tmux -L "agy-mouse-$$-$RANDOM" -f /dev/null \
            new-session "$0" --settings '{"altScreenMode":"always"}' \; \
            set-option -g mouse on \; set-option -g status off \; set-option -g prefix None
    fi
    run_user_cli
}

read_profile_choice() {
    local count="$1" first rest=''
    printf 'profile> ' >&2
    IFS= read -rsN 1 first || return 1
    case "$first" in
        $'\e') printf '\n' >&2; return 130 ;;
        $'\n'|$'\r') printf '\n' >&2; return 1 ;;
    esac
    printf '%s' "$first" >&2
    if [[ ! "$first" =~ ^[1-9]$ || "$count" -gt 9 ]]; then
        IFS= read -r rest || return 1
    else
        printf '\n' >&2
    fi
    printf '%s%s\n' "$first" "$rest"
}

select_profile() {
    local name="${1:-}" directory i=0
    local -a names=()
    if [[ -z "$name" ]]; then
        for directory in "$profile_root"/*; do
            name=${directory##*/}
            if [[ -d "$directory" && "$name" != default ]] && valid_profile_name "$name"; then
                names+=("$name")
                i=$((i + 1))
                if [[ ! -t 0 || "$i" -le 9 ]]; then
                    printf '  %d. %s\n' "$i" "$name"
                fi
            fi
        done
        [[ -t 0 && ${#names[@]} -gt 0 ]] || return 0
        if [[ "$i" -gt 9 ]]; then
            printf 'Use agy profile NAME for more choices.\n' >&2
        fi
        name=$(read_profile_choice "$i") || exit $?
        if [[ "$name" =~ ^[1-9][0-9]*$ ]]; then
            if [[ ${#name} -gt ${#i} || $name -gt $i ]]; then
                usage_error 'agy profile: invalid selection'
            fi
            name=${names[name-1]}
        fi
    fi
    valid_profile_name "$name" || usage_error 'agy profile: invalid profile name'
    directory="$profile_root/$name"
    [[ -d "$directory" ]] || usage_error "agy profile: directory not found: $directory"
    AGY_PROFILE_HOME="$directory" run_interactive
}

show_version() {
    local version
    version=$(run_official --version)
    printf 'agy : %s\nwrapper : %s\n' "$version" "${AGY_WRAPPER_REVISION:-source}"
}

case "${1:-}" in
    setup)
        [[ $# == 1 ]] || usage_error 'usage: agy setup'
        curl -fsSL --max-time 30 https://raw.githubusercontent.com/humtr/agy/main/install.sh \
            | AGY_USE_CWD_SOURCE=0 bash
        ;;
    profile)
        [[ $# -le 2 ]] || usage_error 'usage: agy profile [NAME]'
        select_profile "${2:-}"
        ;;
    version)
        [[ $# == 1 ]] || usage_error 'usage: agy version'
        show_version
        ;;
    doctor)
        [[ $# == 1 ]] || usage_error 'usage: agy doctor'
        set_timezone
        printf 'official CLI: %s\n' "$official_agy"
        show_version
        sha256sum "$official_agy"
        printf 'timezone: %s\n' "${TZ:-system default}"
        ;;
    remove)
        [[ $# == 1 && -t 0 ]] || usage_error 'agy remove: use an interactive terminal'
        printf 'Remove the managed launcher and official CLI? [y/N] ' >&2
        IFS= read -r answer || exit 1
        case "$answer" in
            y|Y|yes|YES) rm -f -- "$official_agy" "$0" ;;
            *) exit 1 ;;
        esac
        ;;
    update)
        run_official "$@"
        ;;
    *)
        if [[ $# == 0 ]]; then
            run_interactive
        fi
        run_user_cli "$@"
        ;;
esac
