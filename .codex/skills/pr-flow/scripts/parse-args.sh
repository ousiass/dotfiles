#!/usr/bin/env bash
# pr-flow の引数を読み、選択を KEY=VALUE の行で標準出力に出す（何も実行しない）。
#
#   parse-args.sh "<PR> [--fix] [--post-comments] [--merge] [--head <SHA>]"
#   parse-args.sh <<'ARGS'          # 引数を標準入力で渡してもよい（シェルに展開されない。SKILL.md はこちらを使う）
#   <PR> [--fix] ...
#   ARGS
#
# 呼び出し側（Nefos Base）の契約: 旗は選んだものだけ付く（安全側の選択は旗を付けない）。
# 旗のあとに条件の行が続くことがあるので、最初の 1 行だけを読む。
#
# 出力（成功時。値に空白は入らない）:
#   PR=<番号>  FIX=0|1  POST_COMMENTS=0|1  MERGE=0|1  HEAD=<40 桁の小文字 SHA か空>
#   MERGE_STOP=no-head   （--merge があるのに --head が無いとき。マージしない。無ければ空）
# 引数が読めない（PR が無い・複数・番号でない、未知の引数、--head が 40 桁でない・値が無い・重複）ときは、
# 理由を標準エラーに出して終了コード 2（何も出力しない）。
set -euo pipefail
set -f # 引数を glob 展開しない

die() {
    echo "pr-flow: $1" >&2
    exit 2
}

if [[ $# -eq 0 && ! -t 0 ]]; then
    input="$(cat)"
else
    input="$*"
fi
line="${input%%$'\n'*}"
line="${line%$'\r'}"

pr="" fix=0 post=0 merge=0 head="" head_seen=0

set_head() {
    [[ "$head_seen" -eq 0 ]] || die "--head が重複しています"
    [[ "$1" =~ ^[0-9a-fA-F]{40}$ ]] || die "--head は 40 桁の SHA: $1"
    head_seen=1
    head="$(printf '%s' "$1" | tr 'A-F' 'a-f')"
}

# shellcheck disable=SC2086 # 空白で分けるために展開する（set -f で glob は無効）
set -- $line
while [[ $# -gt 0 ]]; do
    case "$1" in
    --fix) fix=1 ;;
    --post-comments) post=1 ;;
    --merge) merge=1 ;;
    --head)
        [[ $# -ge 2 ]] || die "--head に値がありません"
        shift
        set_head "$1"
        ;;
    --head=*) set_head "${1#--head=}" ;;
    -*) die "未知の引数: $1" ;;
    *)
        [[ -z "$pr" ]] || die "PR 番号は 1 つだけ: $pr と $1"
        [[ "$1" =~ ^#?[0-9]{1,9}$ ]] || die "PR 番号が読めません: $1"
        pr="$((10#${1#\#}))"
        [[ "$pr" -ge 1 ]] || die "PR 番号は 1 以上: $1"
        ;;
    esac
    shift
done

[[ -n "$pr" ]] || die "PR 番号がありません"

stop=""
if [[ "$merge" -eq 1 && -z "$head" ]]; then
    stop="no-head"
fi

printf 'PR=%s\nFIX=%s\nPOST_COMMENTS=%s\nMERGE=%s\nHEAD=%s\nMERGE_STOP=%s\n' "$pr" "$fix" "$post" "$merge" "$head" "$stop"
