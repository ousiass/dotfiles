#!/usr/bin/env bash
# merge-sweep の進み具合のコメントを、統合 PR に 1 件だけ作る・書き換える（なければ作り、あれば同じコメントを書き換える）。
# 進み具合のコメントは必ずこのスクリプトを通して書く（stage を許可リストで検証するため）。
#
#   progress.sh <owner/repo> <統合 PR の番号> <stage>
#       [--current <pr>] [--included 11,12] [--pending 14,15] [--excluded <pr>=<理由>]... [--ci-fix <N>] [--line <人向けの 1 行>]
#
# - stage は reviewing・merging・resolving-conflict・fixing・local-checks・ci-waiting・ci-fixing・ready・needs-decision・failed だけ
# - --current は reviewing・merging・resolving-conflict・fixing のときだけ必須、それ以外では付けられない
# - 標準出力にコメントの id を 1 行で出す
# - 環境変数 MS_VALIDATE_ONLY を付けると、引数の検証だけして GitHub には何も書かずに終わる
# opt_* は ms_parse_opts（lib.sh）が入れる
# shellcheck disable=SC2154
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SELF_DIR}/lib.sh"

[[ $# -ge 3 ]] || ms_die "使い方: progress.sh <owner/repo> <統合 PR> <stage> [--current N] [--included 1,2] [--pending 3] [--excluded N=理由] [--ci-fix N] [--line 文]"
repo="$1"
pr="$2"
stage="$3"
shift 3
ms_check_repo "$repo"
ms_check_pr "$pr"
ms_in_list "$stage" "$MS_STAGES" || ms_die "stage が不正（許されるのは ${MS_STAGES} だけ）: ${stage}"
ms_parse_opts '--current --included --pending --excluded --ci-fix --line' "$@"

if ms_in_list "$stage" 'reviewing merging resolving-conflict fixing'; then
    [[ -n "$opt_current" ]] || ms_die "stage=${stage} には --current（いま扱っている元の PR）が要る"
    ms_check_pr "$opt_current"
    current_json="$opt_current"
else
    [[ -z "$opt_current" ]] || ms_die "stage=${stage} では --current を付けない"
    current_json=null
fi
# 検証だけして終わる（open-pr.sh が、PR を作る前に引数を確かめるため）
[[ -z "${MS_VALIDATE_ONLY:-}" ]] || {
    ms_nums_json "$opt_included" >/dev/null
    ms_nums_json "$opt_pending" >/dev/null
    exit 0
}
included_json="$(ms_nums_json "$opt_included")"
pending_json="$(ms_nums_json "$opt_pending")"
n_inc="$(jq 'length' <<<"$included_json")"
n_exc="$(jq 'length' <<<"$opt_excluded")"

line="$opt_line"
if [[ -z "$line" ]]; then
    case "$stage" in
    reviewing) line="元の PR #${opt_current} をレビューしています。" ;;
    merging) line="元の PR #${opt_current} をまとめのブランチへ取り込んでいます。" ;;
    resolving-conflict) line="元の PR #${opt_current} のコンフリクトを解消しています。" ;;
    fixing) line="元の PR #${opt_current} の指摘を直しています。" ;;
    local-checks) line="ローカルで build・lint・test を確かめています（取り込み ${n_inc} 本・外し ${n_exc} 本）。" ;;
    ci-waiting) line="統合 PR の CI を待っています（取り込み ${n_inc} 本・外し ${n_exc} 本）。" ;;
    ci-fixing) line="統合 PR の CI が落ちたので直しています（直した回数 ${opt_ci_fix}）。" ;;
    ready) line="統合 PR の CI がすべて成功しました（取り込み ${n_inc} 本・外し ${n_exc} 本）。マージは Nefos Base から行います。" ;;
    needs-decision) line="判断待ちで止まりました（取り込み ${n_inc} 本・外し ${n_exc} 本）。最終報告を見てください。" ;;
    failed) line="続けられず止まりました（取り込み ${n_inc} 本・外し ${n_exc} 本）。最終報告を見てください。" ;;
    esac
fi

json="$(jq -n --arg stage "$stage" --argjson cur "$current_json" --argjson inc "$included_json" \
    --argjson exc "$opt_excluded" --argjson pend "$pending_json" --argjson fix "$opt_ci_fix" \
    --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{version: 1, stage: $stage, current_pr: $cur, included: $inc, excluded: $exc, pending: $pend, ci_fix_count: $fix, updated_at: $at}')"

# 実行ごとに作る一時ファイル（共有の固定名にしない。同時に走る別の実行と混ざらない）
body_md="$(mktemp "${TMPDIR:-/tmp}/merge-sweep-progress.XXXXXX")"
trap 'rm -f "$body_md"' EXIT
printf '%s\n```json\n%s\n```\n%s\n' "$MS_PROGRESS_MARKER" "$json" "$line" >"$body_md"

id="$(ms_comment_ids "$repo" "$pr" "$MS_PROGRESS_MARKER" | sed -n 1p)"
if [[ -z "$id" ]]; then
    id="$(gh api "repos/${repo}/issues/${pr}/comments" -F "body=@${body_md}" --jq .id)"
else
    gh api -X PATCH "repos/${repo}/issues/comments/${id}" -F "body=@${body_md}" >/dev/null
fi
echo "$id"
