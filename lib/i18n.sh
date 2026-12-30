#!/bin/bash
# Locale detection and message catalog for universal-boot-repair.
#
# Supports: en (default), zh_CN (Simplified Chinese), zh_TW (Traditional Chinese).
# Detection order: BOOT_REPAIR_LANG > LANGUAGE > LC_ALL > LC_MESSAGES > LANG > locale.
# BOOT_REPAIR_LANG is also passed across sudo/pkexec elevation so that the UI
# language stays the same after privileges are raised.

declare -A UBR_MSG=()

ubr_normalize_lang() {
    local raw="${1,,}"
    raw="${raw//-/_}"
    raw="${raw%%.*}"
    raw="${raw%%@*}"
    case "$raw" in
        zh_tw*|zh_hk*|zh_mo*|zh_hant*|cmn_hant*|zh_*hant*) printf 'zh_TW' ;;
        zh_cn*|zh_sg*|zh_hans*|cmn_hans*|zh_*hans*|zh)     printf 'zh_CN' ;;
        en*|c|posix|*)                                      printf 'en' ;;
    esac
}

ubr_detect_lang() {
    if [[ -n "${BOOT_REPAIR_LANG:-}" ]]; then
        ubr_normalize_lang "$BOOT_REPAIR_LANG"
        return 0
    fi
    local candidate
    # LANGUAGE may contain a colon-separated priority list, e.g. zh_TW:zh_CN:en
    if [[ -n "${LANGUAGE:-}" ]]; then
        IFS=: read -r -a _ubr_langs <<< "$LANGUAGE"
        for candidate in "${_ubr_langs[@]}"; do
            [[ -n "$candidate" ]] || continue
            candidate="$(ubr_normalize_lang "$candidate")"
            [[ "$candidate" == en ]] || { printf '%s\n' "$candidate"; return 0; }
        done
    fi
    for candidate in "${LC_ALL:-}" "${LC_MESSAGES:-}" "${LANG:-}"; do
        [[ -n "$candidate" ]] || continue
        candidate="$(ubr_normalize_lang "$candidate")"
        [[ "$candidate" == en ]] || { printf '%s\n' "$candidate"; return 0; }
        # First non-empty candidate decides; do not fall through to LANG if
        # LC_ALL/LC_MESSAGES is explicitly set to English.
        printf '%s\n' "$candidate"
        return 0
    done
    candidate="$(locale 2>/dev/null | sed -n 's/^LANG=//p' | head -1 || true)"
    ubr_normalize_lang "${candidate:-en}"
}

UBR_LANG="$(ubr_detect_lang)"
UBR_LOCALE_DIR="${UBR_LOCALE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/locale}"

# Load English as the fallback, then override with the detected locale.
if [[ -f "$UBR_LOCALE_DIR/en.sh" ]]; then
    # shellcheck source=locale/en.sh
    source "$UBR_LOCALE_DIR/en.sh"
fi
if [[ "$UBR_LANG" != en && -f "$UBR_LOCALE_DIR/$UBR_LANG.sh" ]]; then
    declare -A UBR_MSG_EN=()
    for _ubr_k in "${!UBR_MSG[@]}"; do UBR_MSG_EN[$_ubr_k]="${UBR_MSG[$_ubr_k]}"; done
    # shellcheck source=locale/zh_CN.sh
    source "$UBR_LOCALE_DIR/$UBR_LANG.sh"
fi

# tr KEY              -> localized string (falls back to English, then to KEY)
# trf KEY arg1 arg2   -> localized format string rendered with printf
tr() {
    printf '%s' "${UBR_MSG[$1]:-${UBR_MSG_EN[$1]:-$1}}"
}
trf() {
    local key="$1"
    shift
    printf "$(tr "$key")" "$@"
}
