#!/usr/bin/env bash
# omp の thinking レベルの方針（実装系サブエージェントは medium、主セッション・
# bundled の reviewer / security-reviewer 等は high）の回帰テスト。
#
#   ./tests/omp_model_roles_test.sh
#
# モデルの版数は固定せず、セレクタ末尾の ':' より後ろだけを見る。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

# "modelRoles.<ロール> <セレクタ>"、"fallbackChains.<ロール> <先頭要素>"、
# "agentModelOverrides.<agent> <指定>" を取り出す。
values="$(awk '
    /^[[:space:]]*#/ { next }
    /^[^ ]/ { top = $1; second = ""; third = ""; next }
    top == "modelRoles:" && /^  [^ ]/ { print "modelRoles." substr($1, 1, length($1) - 1), $2; next }
    top != "retry:" && top != "task:" { next }
    /^  [^ ]/ { second = $1; third = ""; next }
    top == "task:" && second == "agentModelOverrides:" && /^    [^ ]/ {
        gsub(/"/, "", $2); print "agentModelOverrides." substr($1, 1, length($1) - 1), $2; next
    }
    top != "retry:" { next }
    /^    [^ ]/ { third = $1; first = 1; next }
    second == "fallbackChains:" && $1 == "-" && first { print "fallbackChains." substr(third, 1, length(third) - 1), $2; first = 0 }
' "$DOTFILES_DIR/omp/config.yml")"

lookup() { printf '%s\n' "$values" | awk -v key="$1" '$1 == key { print $2 }'; }

# check <キー> <期待する thinking レベル> [表示名]
check() {
    local value label="${3:-$1}"
    value="$(lookup "$1")"
    if [ -z "$value" ]; then
        ng "${label} が見つからない"
    elif [ "${value##*:}" = "$2" ]; then
        ok "${label} の thinking が $2"
    else
        ng "${label} の thinking が $2 でない: $value"
    fi
}

# check_agent <bundled agent> <期待する thinking レベル>
# agentModelOverrides の "@<ロール>" をたどり、本線とフォールバック先頭の両方を見る。
check_agent() {
    local ref role
    ref="$(lookup "agentModelOverrides.$1")"
    case "$ref" in
        @*) role="${ref#@}" ;;
        *) ng "agentModelOverrides.$1 が @<ロール> でない: ${ref:-（無し）}"; return ;;
    esac
    check "modelRoles.$role" "$2" "$1（modelRoles.${role}）"
    check "fallbackChains.$role" "$2" "$1（fallbackChains.${role}）"
}

check modelRoles.task medium
check fallbackChains.task medium
for role in default plan advisor slow vision; do
    check "modelRoles.$role" high
done
check_agent task medium
check_agent reviewer high
check_agent security-reviewer high

exit "$fail"
