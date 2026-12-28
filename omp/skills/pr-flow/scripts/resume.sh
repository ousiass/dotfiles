#!/usr/bin/env bash
# pr-flow の再開の判定と、そのための記録。
#
#   resume.sh check <PR> [<HEAD_SHA>]                # PR の最新の head とドラフトを読み直して判定する
#   resume.sh push <PR> <ブランチ> <いまの head>      # 作業の worktree の中で実行。記録してから push する
#   resume.sh record-ready <PR> <HEAD_SHA>           # ドラフトを解除した head を記録する（merge-pr.sh が呼ぶ）
#
# <HEAD_SHA> は呼び出し側が渡した、マージしてよい head（40 桁）。
# 記録は <git の共通ディレクトリ>/pr-flow/<PR>.log（追記だけ。worktree を消しても残る）:
#   push <push 前の head> <push する head>   # push の前に書く。push の直後に中断しても、自分の push だと分かる
#   ready <ドラフトを解除した head>
#
# check の出力と終了コード:
#   0   `RESUME=<種類>`・`HEAD=<いまの head>`・`DRAFT=true|false` の 3 行
#         approved  いまの head が <HEAD_SHA> と同じ
#         own-push  いまの head は pr-flow 自身の push（<HEAD_SHA> を渡したときは、そこから自分の push だけでたどれる）
#         none      <HEAD_SHA> なしで、いまの head が自分の push でない
#   10  想定外の更新がある: `STOP: <理由>` と、その差分（コミットと変更ファイル）
# push の出力と終了コード: 0 `PUSHED: head=<sha>` / 10 PR のブランチが動いている（push しない）/ 11 push が拒否された
# 引数が不正なら 2、gh・git の読み取りに失敗したら 1。
set -euo pipefail

usage() {
    echo "使い方: $0 check <PR> [<HEAD_SHA>] | push <PR> <ブランチ> <いまの head> | record-ready <PR> <HEAD_SHA>" >&2
    exit 2
}

is_sha() { [[ "$1" =~ ^[0-9a-f]{40}$ ]]; }

[[ $# -ge 2 ]] || usage
cmd="$1"
pr="$2"
shift 2
[[ "$pr" =~ ^[0-9]+$ ]] || usage

common="$(git rev-parse --path-format=absolute --git-common-dir)"
log="$common/pr-flow/$pr.log"

record() {
    mkdir -p "${log%/*}"
    printf '%s\n' "$1" >>"$log"
}

# <from> から push した先（同じ <from> から複数回あれば、後の push。前の push は届いていない）
pushed_from() {
    [[ -f "$log" ]] || return 0
    awk -v f="$1" '$1 == "push" && $2 == f { n = $3 } END { print n }' "$log"
}

has_line() { [[ -f "$log" ]] && grep -qx -- "$1" "$log"; }

case "$cmd" in
check)
    [[ $# -le 1 ]] || usage
    sha="${1:-}"
    [[ -z "$sha" ]] || is_sha "$sha" || usage
    view="$(gh pr view "$pr" --json headRefOid,isDraft)"
    now="$(jq -r '.headRefOid' <<<"$view")"
    draft="$(jq -r '.isDraft' <<<"$view")"
    is_sha "$now" || exit 1

    if [[ -z "$sha" ]]; then
        kind=none
        if has_line "push [0-9a-f]* $now"; then kind=own-push; fi
    else
        # <HEAD_SHA> から自分の push をたどって、いまの head に着くか
        known=("$sha")
        cur="$sha"
        while [[ "$cur" != "$now" ]]; do
            next="$(pushed_from "$cur")"
            [[ -n "$next" && " ${known[*]} " != *" $next "* ]] || break
            cur="$next"
            known+=("$cur")
        done

        if [[ "$cur" != "$now" ]]; then
            git fetch -q origin "refs/pull/$pr/head" >&2 || true
            # 差分の起点は、把握している head のうち、いまの head の祖先でいちばん新しいもの
            from="$sha"
            for k in "${known[@]}"; do
                if git merge-base --is-ancestor "$k" "$now" 2>/dev/null; then from="$k"; fi
            done
            echo "STOP: pr-flow 以外の更新がある（把握している head: $from / いまの PR: ${now}）"
            git log --oneline "$from..$now" 2>/dev/null && git diff --stat "$from" "$now" 2>/dev/null ||
                echo "差分を手元で読めない。gh api repos/{owner}/{repo}/compare/$from...$now で確かめる"
            exit 10
        fi
        if [[ "$draft" == "true" ]] && has_line "ready $now"; then
            echo "STOP: pr-flow がドラフトを解除したあと、ドラフトに戻されている（head: ${now}）"
            exit 10
        fi
        kind=own-push
        [[ "$now" != "$sha" ]] || kind=approved
    fi
    printf 'RESUME=%s\nHEAD=%s\nDRAFT=%s\n' "$kind" "$now" "$draft"
    ;;
push)
    [[ $# -eq 2 ]] || usage
    branch="$1"
    expected="$2"
    is_sha "$expected" || usage
    remote="$(git ls-remote origin "refs/heads/$branch" | cut -f1)"
    [[ "$remote" == "$expected" ]] || {
        echo "STOP: push しない。PR のブランチが動いている（想定: $expected / いま: ${remote:-なし}）"
        exit 10
    }
    to="$(git rev-parse HEAD)"
    record "push $expected $to"
    git push origin "HEAD:refs/heads/$branch" >&2 || {
        echo "STOP: push が拒否された（force しない）"
        exit 11
    }
    echo "PUSHED: head=$to"
    ;;
record-ready)
    [[ $# -eq 1 ]] && is_sha "$1" || usage
    record "ready $1"
    ;;
*) usage ;;
esac
