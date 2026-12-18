#!/usr/bin/env bash
# merge-sweep の補助スクリプト（progress.sh / open-pr.sh / finish.sh）の共通部品。source して使う。
#
# 契約（nefos-base docs/architecture/dependencies.md §3.2）:
#   - 進み具合のコメントの stage は MS_STAGES の 10 個だけ。ほかの値（pr-batch の done・stopped など）は書かせない
#   - 結果のコメントの status は MS_STATUSES の 4 つだけ
#   - マーカー・JSON のキー・stage と status の値は変えない（Nefos Base が GitHub の取得で読む）

# 値は source した側が使う。ms_parse_opts が opt_* を入れる
# shellcheck disable=SC2034
MS_PROGRESS_MARKER='<!-- nefos-base:merge-sweep:progress -->'
MS_RESULT_MARKER='<!-- nefos-base:merge-sweep:result -->'
MS_STAGES='reviewing merging resolving-conflict fixing local-checks ci-waiting ci-fixing ready needs-decision failed'
MS_STATUSES='ready needs-decision failed no-pr'
MS_CIS='success failure pending none'

ms_die() {
    echo "merge-sweep: $*" >&2
    exit 2
}

# ms_in_list <値> "<空白区切りの一覧>"
ms_in_list() {
    [[ -n "$1" && "$1" != *[[:space:]]* ]] || return 1 # 空白入りの 1 引数（"a b"）が、隣り合う 2 語として通らないように
    case " $2 " in
    *" $1 "*) return 0 ;;
    esac
    return 1
}

ms_check_repo() {
    [[ "$1" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || ms_die "owner/repo の形でない: $1"
}

ms_check_pr() {
    [[ "$1" =~ ^[1-9][0-9]*$ ]] || ms_die "PR 番号は 1 以上の整数: $1"
}

# ms_nums_json <カンマ区切り> : 数の JSON 配列（空なら []）。重複は 1 つにまとめる
ms_nums_json() {
    local csv="$1" n out='[]'
    [[ -z "$csv" ]] && {
        echo '[]'
        return 0
    }
    local IFS=','
    for n in $csv; do
        [[ "$n" =~ ^[1-9][0-9]*$ ]] || ms_die "PR 番号は 1 以上の整数: ${n}"
        out="$(jq -c --argjson n "$n" 'if index($n) then . else . + [$n] end' <<<"$out")"
    done
    echo "$out"
}

# ms_one_line <文字列> : 改行を空白にして前後の空白を落とす（空なら失敗）
ms_one_line() {
    local s
    s="$(printf '%s' "$1" | tr '\r\n' '  ' | sed -e 's/^ *//' -e 's/ *$//')"
    [[ -n "$s" ]] || return 1
    printf '%s' "$s"
}

# ms_parse_opts "<許す旗>" "$@" : 旗を opt_* に入れる。許していない旗・値の無い旗は失敗
#   --current --included --pending --excluded(<pr>=<理由>、繰り返せる) --ci-fix --line
#   --base --branch --head-sha --ci --untested(繰り返せる) --decision
# shellcheck disable=SC2034
ms_parse_opts() {
    local allowed="$1" flag val pr reason
    shift
    opt_current=""
    opt_included=""
    opt_pending=""
    opt_excluded='[]'
    opt_ci_fix=0
    opt_line=""
    opt_base=""
    opt_branch=""
    opt_head_sha=""
    opt_ci=""
    opt_untested='[]'
    opt_decision=""
    while [[ $# -gt 0 ]]; do
        flag="$1"
        ms_in_list "$flag" "$allowed" || ms_die "不明な引数: ${flag}"
        [[ $# -ge 2 ]] || ms_die "${flag} に値が要る"
        val="$2"
        shift 2
        case "$flag" in
        --current) opt_current="$val" ;;
        --included) opt_included="$val" ;;
        --pending) opt_pending="$val" ;;
        --excluded)
            [[ "$val" == *=* ]] || ms_die "--excluded は <pr>=<理由>: ${val}"
            pr="${val%%=*}"
            reason="${val#*=}"
            ms_check_pr "$pr"
            reason="$(ms_one_line "$reason")" || ms_die "--excluded の理由が空: ${val}"
            opt_excluded="$(jq -c --argjson pr "$pr" --arg r "$reason" '. + [{pr: $pr, reason: $r}]' <<<"$opt_excluded")"
            ;;
        --ci-fix)
            [[ "$val" =~ ^[0-9]+$ ]] || ms_die "--ci-fix は 0 以上の整数: ${val}"
            opt_ci_fix=$((10#$val))
            ;;
        --line) opt_line="$(ms_one_line "$val")" || ms_die "--line が空" ;;
        --base) opt_base="$val" ;;
        --branch) opt_branch="$val" ;;
        --head-sha) opt_head_sha="$val" ;;
        --ci) opt_ci="$val" ;;
        --untested)
            val="$(ms_one_line "$val")" || ms_die "--untested が空"
            opt_untested="$(jq -c --arg u "$val" '. + [$u]' <<<"$opt_untested")"
            ;;
        --decision) opt_decision="$(ms_one_line "$val")" || ms_die "--decision が空" ;;
        esac
    done
}

# ms_comment_ids <owner/repo> <pr> <マーカー> : マーカーで始まる統合 PR のコメントの id（古い順、1 行に 1 つ）
ms_comment_ids() {
    gh api --paginate "repos/$1/issues/$2/comments" \
        --jq ".[]|select(.body|startswith(\"$3\"))|.id"
}

# ms_comment_body <owner/repo> <id> : コメントの本文
ms_comment_body() {
    gh api "repos/$1/issues/comments/$2" --jq .body
}

# ms_json_of_body : 標準入力のコメント本文から、最初の ```json コードブロックの中身を出す
ms_json_of_body() {
    tr -d '\r' | awk '$0 == "```json" { j = 1; next } j && $0 == "```" { exit } j { print }'
}
