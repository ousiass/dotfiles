#!/usr/bin/env bash
# pr-batch の進み具合のコメント（1 行）を標準出力に出す。PR へ付けるのは呼び出し側（gh pr comment）。
#
#   progress-comment.sh <batch> <step> <attempt>
#
# 契約（nefos-base docs/architecture/dependencies.md §3.2、F-PR-16）:
#   <!-- nefos-base:pr-batch {"batch": "pr-batch/20261210-1002", "step": "ci", "attempt": 1} -->
#   - step は ai_review・fix・conflict・gather・ci・ci_fix・merge・done・stopped のどれか
#   - Nefos Base が GitHub の取得でこの 1 行を読むので、形を変えない
set -euo pipefail

usage() {
    echo "使い方: $0 <batch> <step> <attempt>" >&2
    exit 2
}

[[ $# -eq 3 ]] || usage
batch="$1"
step="$2"
attempt="$3"

[[ "$batch" =~ ^pr-batch/[0-9]{8}-([0-9]{4}|[0-9]{6})$ ]] || {
    echo "batch は pr-batch/<YYYYmmdd-HHMM[SS]> の形: $batch" >&2
    exit 2
}

case "$step" in
ai_review | fix | conflict | gather | ci | ci_fix | merge | done | stopped) ;;
*)
    echo "step が不正: $step" >&2
    exit 2
    ;;
esac

[[ "$attempt" =~ ^[0-9]+$ ]] || {
    echo "attempt は 0 以上の整数: $attempt" >&2
    exit 2
}

printf '<!-- nefos-base:pr-batch {"batch": "%s", "step": "%s", "attempt": %s} -->\n' "$batch" "$step" "$((10#$attempt))"
