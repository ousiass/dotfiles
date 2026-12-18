#!/usr/bin/env bash
# issue-ready の結果を JSON 1 行で標準出力に出す。判定そのものはしない（判定はスキルの本文）。
#
#   emit-result.sh <number> <true|false|ready|not_ready|maybe_done|needs_verify> [<reason>...]
#
# 第 2 引数は区分（category）。`true` は `ready`、`false` は `not_ready` と同じ（旧い呼び方もそのまま使える）。
# 契約（nefos-base docs/architecture/dependencies.md §3.1）:
#   {"issue_ready": {"number": N, "ready": bool, "category": "<ready|not_ready|maybe_done|needs_verify>",
#                    "reasons": [...], "checked_at": "<UTC ISO 8601>"}}
#   - ready は category が ready のときだけ true。not_ready・maybe_done（閉じ忘れ候補）・needs_verify（確認待ち）は false。
#   - reasons は 1 件 200 字（文字数）まで、10 件まで。超えた分は切り捨てる。ready なら空。
#   - ready で reasons がある、ready 以外で reasons が無い、は矛盾なので出さずに失敗する。
# 何も書き込まない（issue・ラベル・リポジトリのどれにも触れない）。
set -euo pipefail

usage() {
    echo "使い方: $0 <number> <true|false|ready|not_ready|maybe_done|needs_verify> [<reason>...]" >&2
    exit 2
}

[[ $# -ge 2 ]] || usage
number="$1"
ready="$2"
shift 2

[[ "$number" =~ ^[1-9][0-9]*$ ]] || {
    echo "number は正の整数: $number" >&2
    exit 2
}

for reason in "$@"; do
    [[ -n "${reason//[[:space:]]/}" ]] || {
        echo "空の reason は渡せない" >&2
        exit 2
    }
done

case "$ready" in
true | ready)
    category=ready
    ready=true
    [[ $# -eq 0 ]] || {
        echo "ready のとき reasons は空にする" >&2
        exit 2
    }
    ;;
false | not_ready | maybe_done | needs_verify)
    category="$ready"
    [[ "$category" != false ]] || category=not_ready
    ready=false
    [[ $# -ge 1 ]] || {
        echo "$category のとき reasons に 1 件以上必要" >&2
        exit 2
    }
    ;;
*) usage ;;
esac

# jq の文字列の切り出しは文字（コードポイント）単位なので、日本語でも 200 字で切れる。
jq -nc \
    --argjson number "$number" \
    --argjson ready "$ready" \
    --arg category "$category" \
    --arg checked_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{issue_ready: {
        number: $number,
        ready: $ready,
        category: $category,
        reasons: ($ARGS.positional | map(gsub("\\s+"; " ") | sub("^ +"; "") | .[0:200] | sub(" +$"; "")) | .[0:10]),
        checked_at: $checked_at
    }}' --args "$@"
