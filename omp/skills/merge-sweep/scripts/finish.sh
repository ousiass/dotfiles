#!/usr/bin/env bash
# merge-sweep の「止まるとき」を 1 回で行う。成功・失敗・判断待ち・全部外れた、どの終わり方でも、最終報告の前に必ず実行する。
#
#   finish.sh <owner/repo|-> <統合 PR の番号|none> <status> --base <base> [--branch <branch>] [--head-sha <40 桁>] --ci <ci>
#       [--included 11,12] [--excluded <pr>=<理由>]... [--untested <文>]... [--decision <文>] [--ci-fix <N>]
#
# 統合 PR があるとき、次を順に行い、最後に GitHub から読み直して確かめる（足りなければ非 0 で終わる。直して実行し直せる）。
#   1. 進み具合のコメントを、止まる段階（status と同じ ready・needs-decision・failed）に書き換える（無ければ作る）
#   2. status が ready のときだけ、統合 PR のドラフトを外す（マージはしない）
#   3. 結果のコメント <!-- nefos-base:merge-sweep:result --> を 1 件足す（同じ内容がすでにあれば足さない）
#   4. 進み具合の stage・結果の JSON・（ready なら）ドラフトが外れていること・head_sha が統合 PR の head と同じことを確かめる
# 統合 PR が無いとき（none。no-pr か、最初の PR を取り込む前の failed など）は、GitHub には何も書かず、結果の JSON を出すだけ。
# 標準出力の最後の 1 行が、最終報告に入れる結果の JSON（1 行）。
# opt_* は ms_parse_opts（lib.sh）が入れる
# shellcheck disable=SC2154
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SELF_DIR}/lib.sh"

[[ $# -ge 3 ]] || ms_die "使い方: finish.sh <owner/repo|-> <統合 PR|none> <status> --base <base> --ci <ci> [旗…]"
repo="$1"
pr="$2"
status="$3"
shift 3
ms_in_list "$status" "$MS_STATUSES" || ms_die "status が不正（許されるのは ${MS_STATUSES} だけ）: ${status}"
ms_parse_opts '--base --branch --head-sha --ci --included --excluded --untested --decision --ci-fix' "$@"
ms_in_list "$opt_ci" "$MS_CIS" || ms_die "--ci が不正（許されるのは ${MS_CIS} だけ）: ${opt_ci}"

included_json="$(ms_nums_json "$opt_included")"
branch_json=null
[[ -n "$opt_branch" ]] && branch_json="$(jq -n --arg b "$opt_branch" '$b')"
head_json=null
if [[ -n "$opt_head_sha" ]]; then
    [[ "$opt_head_sha" =~ ^[0-9a-f]{40}$ ]] || ms_die "--head-sha はフル SHA（40 桁）: ${opt_head_sha}"
    head_json="$(jq -n --arg h "$opt_head_sha" '$h')"
fi
decision_json=null
case "$status" in
needs-decision | failed)
    [[ -n "$opt_decision" ]] || ms_die "status=${status} には --decision（利用者に決めてほしいこと・止まった理由）が要る"
    decision_json="$(jq -n --arg d "$opt_decision" '$d')"
    ;;
*) [[ -z "$opt_decision" ]] || ms_die "status=${status} では --decision を付けない（null にする）" ;;
esac

if [[ "$pr" == none ]]; then
    [[ "$status" != ready ]] || ms_die "ready は統合 PR が要る"
    [[ "$opt_ci" == none ]] || ms_die "統合 PR が無いときの --ci は none"
    [[ "$status" != no-pr || "$included_json" == '[]' ]] || ms_die "no-pr は取り込んだ PR が無いとき（--included を付けない）"
    pr_json=null
else
    ms_check_repo "$repo"
    ms_check_pr "$pr"
    [[ "$status" != no-pr ]] || ms_die "no-pr は統合 PR が無いときの status（番号は none）"
    [[ -n "$opt_base" && -n "$opt_branch" && -n "$opt_head_sha" ]] || ms_die "統合 PR があるときは --base・--branch・--head-sha が要る"
    [[ "$included_json" != '[]' ]] || ms_die "統合 PR があるときは --included（取り込んだ PR）が要る（結果の close_candidates になる）"
    pr_json="$pr"
fi
if [[ "$status" == no-pr ]]; then
    [[ -z "$opt_branch" && -z "$opt_head_sha" ]] || ms_die "no-pr はブランチを作らない（--branch・--head-sha を付けない）"
fi
if [[ "$status" == ready ]]; then
    [[ "$opt_ci" == success ]] || ms_die "ready は --ci success のとき（全ジョブが通ったとき）だけ"
fi

result_json="$(jq -n --arg status "$status" --arg base "$opt_base" --argjson branch "$branch_json" \
    --argjson pr "$pr_json" --argjson head "$head_json" --arg ci "$opt_ci" --argjson inc "$included_json" \
    --argjson exc "$opt_excluded" --argjson unt "$opt_untested" --argjson dec "$decision_json" \
    '{version: 1, status: $status, base: $base, branch: $branch, integration_pr: $pr, head_sha: $head, ci: $ci,
      included: $inc, excluded: $exc, close_candidates: $inc, untested: $unt, decision_needed: $dec}')"

if [[ "$pr" != none ]]; then
    # head_sha は「結果を書いたときの統合 PR の head」。違うまま書くと Nefos Base が「マージする」を出さない
    actual_head="$(gh pr view "$pr" -R "$repo" --json headRefOid --jq .headRefOid)"
    [[ "$actual_head" == "$opt_head_sha" ]] || ms_die "--head-sha が統合 PR の head と違う（PR: ${actual_head}）。push 済みの先頭を渡すこと"

    # 実行ごとに作る一時ファイル（共有の固定名にしない）
    result_md="$(mktemp "${TMPDIR:-/tmp}/merge-sweep-result.XXXXXX")"
    trap 'rm -f "$result_md"' EXIT

    # 1. 進み具合を止まる段階へ（無ければ作る）。取り込み済み・外した PR は結果と同じ内容にする
    progress_args=(--included "$opt_included" --ci-fix "$opt_ci_fix")
    while IFS= read -r ex; do
        progress_args+=(--excluded "$ex")
    done < <(jq -r '.[] | "\(.pr)=\(.reason)"' <<<"$opt_excluded")
    progress_id="$("${SELF_DIR}/progress.sh" "$repo" "$pr" "$status" "${progress_args[@]}")"

    # 2. ready のときだけドラフトを外す（マージはしない）
    if [[ "$status" == ready ]]; then
        gh pr ready "$pr" -R "$repo" >/dev/null
    fi

    # 3. 結果のコメントを 1 件足す（書き換えない）。同じ JSON がすでにあれば足さない（実行し直しで増やさない）
    printf '%s\n```json\n%s\n```\n' "$MS_RESULT_MARKER" "$(jq . <<<"$result_json")" >"$result_md"
    result_id=""
    result_ids="$(ms_comment_ids "$repo" "$pr" "$MS_RESULT_MARKER")" # gh が失敗したら、ここで止まる（プロセス置換では止まらない）
    while IFS= read -r cid; do
        [[ -n "$cid" ]] || continue
        if [[ "$(ms_comment_body "$repo" "$cid" | ms_json_of_body | jq -cS . 2>/dev/null)" == "$(jq -cS . <<<"$result_json")" ]]; then
            result_id="$cid"
        fi
    done <<<"$result_ids"
    if [[ -z "$result_id" ]]; then
        result_id="$(gh api "repos/${repo}/issues/${pr}/comments" -F "body=@${result_md}" --jq .id)"
    fi

    # 4. 読み直して確かめる
    problems=""
    stage_now="$(ms_comment_body "$repo" "$progress_id" | ms_json_of_body | jq -r .stage 2>/dev/null || true)"
    [[ "$stage_now" == "$status" ]] || problems="${problems} 進み具合の stage が ${status} でない（${stage_now:-読めない}）。"
    saved="$(ms_comment_body "$repo" "$result_id" | ms_json_of_body | jq -cS . 2>/dev/null || true)"
    [[ "$saved" == "$(jq -cS . <<<"$result_json")" ]] || problems="${problems} 結果のコメントが読み直せない・内容が違う。"
    if [[ "$status" == ready ]]; then
        draft="$(gh pr view "$pr" -R "$repo" --json isDraft --jq .isDraft)"
        [[ "$draft" == false ]] || problems="${problems} 統合 PR のドラフトが外れていない。"
    fi
    if [[ -n "$problems" ]]; then
        echo "merge-sweep: 止まるときの書き込みを確かめられなかった:${problems} 直して finish.sh を同じ引数で実行し直すこと" >&2
        exit 1
    fi
fi

jq -c . <<<"$result_json"
