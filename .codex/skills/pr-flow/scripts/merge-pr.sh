#!/usr/bin/env bash
# pr-flow のマージとドラフト解除。条件を全部確かめてから、通常のマージコミットでマージする。
#
#   merge-pr.sh [--check|--ready] <PR> <HEAD_SHA>
#
# <HEAD_SHA> は呼び出し側が渡した、マージしてよい head（40 桁）。PR の headRefOid と一致しなければマージしない
# （push で head が変わったときも同じ）。--check は条件を確かめるだけで、マージしない。
#
# 確かめること: state が OPEN・ドラフトでない・コンフリクトなし（mergeable が MERGEABLE）・mergeStateStatus が CLEAN・
# head が <HEAD_SHA> と同じ・CI の全チェックが成功（failure・pending があればマージしない。チェックが 0 件ならそのまま）。
# マージは `gh pr merge <PR> --merge --match-head-commit <HEAD_SHA>` だけ（--squash・--rebase・--auto・--admin は使わない）。
# --ready はマージせず、ドラフトを解除するだけ。条件は OPEN・head が同じ・コンフリクトなし・CI の全チェックが成功
# （ドラフトと mergeStateStatus は見ない）。
#
# 出力と終了コード:
#   0   --check で条件を満たした: `OK: PR #<n> head=<sha>`
#   0   --ready でドラフトでなくなった: `READY: PR #<n> head=<sha>`（もともとドラフトでなければ末尾に `already`）
#   11  --ready で解除を確かめられなかった: `STOP: <理由>`
#   0   マージした: `MERGED: PR #<n> merge=<マージコミット> parents=<親 1>,<親 2>`
#       （マージ直後にマージコミットを読めなかったときは `merge=unknown parents=unknown`。マージはされている）
#   10  マージしない（条件を満たさない）: `STOP: <理由>`
#   11  マージを試みたが済まなかった（gh pr merge の失敗、またはマージ後も OPEN。読み直して確かめた）: `STOP: <理由>`
#   12  マージ操作のあとに state を読めず、マージされたか確認できない: `STOP: マージされたか確認できない（…）`
#       （マージしていないとは限らない。呼び出し側は「マージしていない」と報告せず、読み直すか判断待ちにする）
#   2   引数が不正（標準エラーに理由）
#   1   マージの前に gh pr view が読めなかった（STOP の行は出ない。マージはしていない）
set -euo pipefail

usage() {
    echo "使い方: $0 [--check|--ready] <PR> <HEAD_SHA>" >&2
    exit 2
}

mode=merge
case "${1:-}" in
--check | --ready)
    mode="${1#--}"
    shift
    ;;
esac
[[ $# -eq 2 ]] || usage
pr="$1"
sha="$2"
[[ "$pr" =~ ^[0-9]+$ ]] || usage
[[ "$sha" =~ ^[0-9a-f]{40}$ ]] || {
    echo "HEAD_SHA は 40 桁の小文字の SHA: $sha" >&2
    exit 2
}

stop() {
    echo "STOP: $1"
    exit "${2:-10}"
}

# GitHub は mergeable を遅れて計算する（UNKNOWN）。短く待って 3 回まで読み直す
view=""
for attempt in 1 2 3; do
    view="$(gh pr view "$pr" --json state,isDraft,mergeable,mergeStateStatus,headRefOid,statusCheckRollup)"
    [[ "$(jq -r '.mergeable' <<<"$view")" == "UNKNOWN" && "$attempt" -lt 3 ]] || break
    sleep "${PR_FLOW_RETRY_SLEEP:-5}"
done
field() { jq -r "$1" <<<"$view"; }

[[ "$(field .state)" == "OPEN" ]] || stop "PR #$pr は OPEN でない（$(field .state)）"
[[ "$mode" == "ready" || "$(field .isDraft)" == "false" ]] || stop "PR #$pr はドラフト"
actual="$(field .headRefOid)"
[[ "$actual" == "$sha" ]] || stop "head が渡された SHA と違う（渡された: $sha / いまの PR: ${actual}）"
case "$(field .mergeable)" in
MERGEABLE) ;;
CONFLICTING) stop "コンフリクトがある" ;;
*) stop "マージできるか分からない（mergeable=$(field .mergeable)）" ;;
esac
[[ "$mode" == "ready" || "$(field .mergeStateStatus)" == "CLEAN" ]] || stop "マージできる状態でない（mergeStateStatus=$(field .mergeStateStatus)）"

# チェックの結果を ok / pending / fail に分ける（CheckRun と StatusContext の両方）
checks="$(jq -r '[.statusCheckRollup[]?
    | if .__typename == "StatusContext" then
        (if .state == "SUCCESS" then "ok" elif (.state == "PENDING" or .state == "EXPECTED") then "pending" else "fail" end)
      elif .status != "COMPLETED" then "pending"
      elif (.conclusion | IN("SUCCESS", "NEUTRAL", "SKIPPED")) then "ok"
      else "fail" end]
    | "\(map(select(. == "fail")) | length) \(map(select(. == "pending")) | length)"' <<<"$view")"
failed="${checks% *}"
pending="${checks#* }"
[[ "$failed" -eq 0 ]] || stop "CI が失敗しているチェックが $failed 件ある"
[[ "$pending" -eq 0 ]] || stop "CI が終わっていないチェックが $pending 件ある"

if [[ "$mode" == "check" ]]; then
    echo "OK: PR #$pr head=$sha"
    exit 0
fi

if [[ "$mode" == "ready" ]]; then
    if [[ "$(field .isDraft)" == "false" ]]; then
        echo "READY: PR #$pr head=$sha already"
        exit 0
    fi
    # gh の終了コードだけでは決めず、読み直して確かめる
    gh pr ready "$pr" >&2 || echo "gh pr ready が失敗を返した" >&2
    after="$(gh pr view "$pr" --json isDraft 2>/dev/null || true)"
    [[ "$(jq -r '.isDraft' <<<"$after" 2>/dev/null || true)" == "false" ]] || stop "PR #$pr のドラフトを解除できたか確認できない" 11
    "$(dirname "${BASH_SOURCE[0]}")/resume.sh" record-ready "$pr" "$sha"
    echo "READY: PR #$pr head=$sha"
    exit 0
fi

# gh pr merge の終了コードは、すぐ判定せず控える。サーバー側ではマージが済んでいて、応答だけ失敗することがある
# （タイムアウトなど）。「マージしていない」と決めつけず、state を読み直して決める。
merge_rc=0
gh pr merge "$pr" --merge --match-head-commit "$sha" >&2 || merge_rc=$?

# マージ後の state と mergeCommit を、読めるまで 3 回まで読み直す（mergeCommit は遅れて付くことがある）。
# gh pr view が失敗しても state は空のままにして、後で「確認できない」と区別する。
state=""
merge_sha=""
for attempt in 1 2 3; do
    merged="$(gh pr view "$pr" --json state,mergeCommit 2>/dev/null || true)"
    state="$(jq -r '.state // empty' <<<"$merged" 2>/dev/null || true)"
    merge_sha="$(jq -r '.mergeCommit.oid // empty' <<<"$merged" 2>/dev/null || true)"
    case "$state" in
    OPEN | CLOSED) break ;; # 読めて、マージされていない
    MERGED) [[ -z "$merge_sha" ]] || break ;;
    esac
    [[ "$attempt" -lt 3 ]] && sleep "${PR_FLOW_RETRY_SLEEP:-5}"
done

case "$state" in
MERGED) ;;
OPEN | CLOSED)
    if [[ "$merge_rc" -ne 0 ]]; then
        echo "gh pr merge の終了コード=${merge_rc}（読み直した state=${state}）" >&2
        stop "gh pr merge が失敗した" 11
    fi
    stop "マージ後の state が MERGED でない（${state}）" 11
    ;;
*)
    # マージされたかどうか分からない。「マージしていない」とは言わない
    stop "マージされたか確認できない（マージ操作のあとに gh pr view が読めない。gh pr merge の終了コード=${merge_rc}）" 12
    ;;
esac

# マージ済みなのに SHA だけ読めないときは、マージしたことを隠さない（STOP にしない）
[[ -n "$merge_sha" ]] || {
    echo "MERGED: PR #$pr merge=unknown parents=unknown"
    exit 0
}
parents="$(gh api "repos/{owner}/{repo}/commits/$merge_sha" --jq '[.parents[].sha] | join(",")' || echo unknown)"
echo "MERGED: PR #$pr merge=$merge_sha parents=$parents"
