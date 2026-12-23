#!/usr/bin/env bash
# omp の thinking レベルの方針（実装系サブエージェントは medium、主セッション等は high）の回帰テスト。
#
#   ./tests/omp_model_roles_test.sh
#
# モデルの版数は固定せず、セレクタ末尾の ':' より後ろだけを見る。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

# "modelRoles.<ロール> <セレクタ>" と、retry.fallbackChains.task の先頭要素を取り出す。
# トップレベルの task:（サブエージェント設定）は対象外。
values="$(awk '
    /^[[:space:]]*#/ { next }
    /^[^ ]/ { top = $1; second = ""; third = ""; next }
    top == "modelRoles:" && /^  [^ ]/ { print "modelRoles." substr($1, 1, length($1) - 1), $2; next }
    top != "retry:" { next }
    /^  [^ ]/ { second = $1; third = ""; next }
    /^    [^ ]/ { third = $1; first = 1; next }
    second == "fallbackChains:" && third == "task:" && $1 == "-" && first { print "fallbackChains.task", $2; first = 0 }
' "$DOTFILES_DIR/omp/config.yml")"

# check <キー> <期待する thinking レベル>
check() {
    local value
    value="$(printf '%s\n' "$values" | awk -v key="$1" '$1 == key { print $2 }')"
    if [ -z "$value" ]; then
        ng "$1 が見つからない"
    elif [ "${value##*:}" = "$2" ]; then
        ok "$1 の thinking が $2"
    else
        ng "$1 の thinking が $2 でない: $value"
    fi
}

check modelRoles.task medium
check fallbackChains.task medium
for role in default plan advisor slow vision; do
    check "modelRoles.$role" high
done

exit "$fail"
