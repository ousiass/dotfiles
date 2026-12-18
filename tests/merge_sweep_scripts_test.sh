#!/usr/bin/env bash
# merge-sweep の補助スクリプト（progress.sh / open-pr.sh / finish.sh）の回帰テスト。
# gh は PATH 上のスタブに差し替える（GitHub にも ~/dotfiles にも触らない）。フレームワークは使わず bash だけで完結させる。
#
#   ./tests/merge_sweep_scripts_test.sh
#
# 守るもの（ousiass-license #166・nefos-base #93 / #100・mam #1273 で起きた不具合）:
#   1. 進み具合のコメントの stage が許可の 10 個だけになること（done・stopped など別の語を書けない）。
#      許可リストが SKILL.md の stage の表と一致すること。
#   2. 進み具合のコメントが 1 件だけで、同じコメントを書き換えること（足りなければ作る）。
#   3. open-pr.sh が統合 PR をドラフトで作ると同時に最初の進み具合のコメントを作ること（PR が 1 本だけのときも）。
#   4. finish.sh が、どの終わり方でも進み具合の最終段階・結果のコメントを書き、読み直して確かめること。
#      結果のコメントを書かないまま終わらない（書けていなければ非 0）。実行し直しても結果のコメントは増えない。
#   5. PR 本文・コメント本文の一時ファイルが実行ごとの mktemp で、同時に走る実行と混ざらないこと。
#   6. .claude・.codex・omp/skills の 3 版が同じ文面・同じスクリプトであること（.codex の SKILL.md は前書きの 2 行だけ違う）。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPTS="$DOTFILES_DIR/.claude/skills/merge-sweep/scripts"
SKILL="$DOTFILES_DIR/.claude/skills/merge-sweep/SKILL.md"

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }
check() {
    if [[ "$2" == "$3" ]]; then ok "$1"; else ng "$1 (期待: $2 / 実際: $3)"; fi
}

tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT
export TMPDIR="$tmp/tmpdir"
mkdir -p "$TMPDIR" "$tmp/bin"

# --- gh のスタブ ----------------------------------------------------------------------------
# 状態は $FAKE_GH_DIR に置く。呼び出しは calls.log に 1 行ずつ残す。
#   FAKE_GH_HEAD        : gh pr view --json headRefOid の答え
#   FAKE_GH_SLEEP       : 本文のファイルを読む前に待つ秒数（共有の一時ファイルなら混ざる）
#   FAKE_GH_DROP_RESULT : 結果のコメントを（成功を返して）保存しない
#   FAKE_GH_NO_READY    : gh pr ready を（成功を返して）何もしない
cat >"$tmp/bin/gh" <<'STUB'
#!/usr/bin/env bash
d="$FAKE_GH_DIR"
mkdir -p "$d"
echo "$*" >>"$d/calls.log"
[[ -f "$d/comments.json" ]] || echo '[]' >"$d/comments.json"
next_id() {
    local n=1000
    [[ -f "$d/counter" ]] && n="$(cat "$d/counter")"
    n=$((n + 1))
    echo "$n" >"$d/counter"
    echo "$n"
}
body_arg() {
    local a
    for a in "$@"; do
        [[ "$a" == body=@* ]] && {
            [[ -n "${FAKE_GH_SLEEP:-}" ]] && sleep "$FAKE_GH_SLEEP"
            cat "${a#body=@}"
            return
        }
    done
}
case "$1" in
api)
    shift
    if [[ "$1" == --paginate ]]; then # コメントの一覧
        path="$2"
        jqf=""
        [[ "$3" == --jq ]] && jqf="$4"
        repo="$(cut -d/ -f2-3 <<<"$path")"
        pr="$(cut -d/ -f5 <<<"$path")"
        jq -c --arg r "$repo" --argjson n "$pr" '[.[] | select(.repo == $r and .pr == $n) | {id, body}]' "$d/comments.json" | jq -r "$jqf"
    elif [[ "$1" == -X && "$2" == PATCH ]]; then
        id="$(basename "$3")"
        body="$(body_arg "$@")"
        jq --argjson id "$id" --arg b "$body" 'map(if .id == $id then .body = $b else . end)' "$d/comments.json" >"$d/c.tmp" && mv "$d/c.tmp" "$d/comments.json"
    elif [[ "$1" == */issues/comments/* ]]; then # 1 件読む
        id="$(basename "$1")"
        jq -r --argjson id "$id" '.[] | select(.id == $id) | .body' "$d/comments.json"
    else # 作る
        path="$1"
        repo="$(cut -d/ -f2-3 <<<"$path")"
        pr="$(cut -d/ -f5 <<<"$path")"
        body="$(body_arg "$@")"
        id="$(next_id)"
        if [[ -n "${FAKE_GH_DROP_RESULT:-}" && "$body" == *'merge-sweep:result'* ]]; then
            echo "$id"
            exit 0
        fi
        jq --argjson id "$id" --arg r "$repo" --argjson n "$pr" --arg b "$body" '. + [{id: $id, repo: $r, pr: $n, body: $b}]' "$d/comments.json" >"$d/c.tmp" && mv "$d/c.tmp" "$d/comments.json"
        echo "$id"
    fi
    ;;
pr)
    sub="$2"
    case "$sub" in
    create)
        shift 2
        repo=""
        while [[ $# -gt 0 ]]; do
            case "$1" in
            -R) repo="$2"; shift 2 ;;
            --body-file) cp "$2" "$d/created-body.md"; shift 2 ;;
            *) shift ;;
            esac
        done
        n="${FAKE_GH_PR:-7}"
        echo true >"$d/draft-$n"
        echo "https://github.com/${repo}/pull/${n}"
        ;;
    ready)
        [[ -n "${FAKE_GH_NO_READY:-}" ]] || echo false >"$d/draft-$3"
        ;;
    view)
        n="$3"
        case "$*" in
        *headRefOid*) echo "${FAKE_GH_HEAD:-}" ;;
        *isDraft*) cat "$d/draft-$n" ;;
        esac
        ;;
    esac
    ;;
esac
STUB
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH"

# 新しいスタブの状態（実行ごとに空にする）
fresh() {
    FAKE_GH_DIR="$tmp/state-$1"
    export FAKE_GH_DIR
    rm -rf "$FAKE_GH_DIR"
    mkdir -p "$FAKE_GH_DIR"
    unset FAKE_GH_HEAD FAKE_GH_SLEEP FAKE_GH_DROP_RESULT FAKE_GH_NO_READY FAKE_GH_PR
}
# comments_with <マーカー> : 統合 PR 7 のコメントのうち、マーカーで始まるものの件数
comments_with() { jq --arg m "$1" '[.[] | select(.pr == 7 and (.body | startswith($m)))] | length' "$FAKE_GH_DIR/comments.json" 2>/dev/null || echo 0; }
calls() { cat "$FAKE_GH_DIR/calls.log" 2>/dev/null || true; }
# fails <説明> <コマンド...> : 終了コードが 0 以外で、標準出力に何も出さない
fails() {
    local desc="$1" out rc
    shift
    out="$("$@" 2>/dev/null)"
    rc=$?
    if [[ "$rc" -ne 0 && -z "$out" ]]; then ok "$desc"; else ng "$desc (rc=${rc} out=${out})"; fi
}

PROGRESS_MARKER='<!-- nefos-base:merge-sweep:progress -->'
RESULT_MARKER='<!-- nefos-base:merge-sweep:result -->'
R=o/r
SHA=0123456789abcdef0123456789abcdef01234567

# --- 1. stage の許可リスト ------------------------------------------------------------------

# shellcheck source=/dev/null
source "$SCRIPTS/lib.sh"
doc_stages="$(awk '$0 == "| stage | 段階 |" { t = 1; getline; next } t && !/^\|/ { t = 0 } t { s = $0; sub(/^\| `/, "", s); sub(/` \|.*$/, "", s); printf "%s ", s }' "$SKILL" | sed 's/ $//')"
check "許可リストは SKILL.md の stage の表と同じ（順も同じ）" "$doc_stages" "$MS_STAGES"

fresh bad
for bad in 'done' stopped ci ci_fix merge success Ready 'ready ' 'ci-waiting ci-fixing' 'ready needs-decision' ' ' ''; do
    fails "stage「${bad}」は書けない" "$SCRIPTS/progress.sh" "$R" 7 "$bad"
done
check "不正な stage のときは GitHub を一度も呼ばない" '' "$(calls)"

for stage in local-checks ci-waiting ci-fixing ready needs-decision failed; do
    fresh ok
    out="$("$SCRIPTS/progress.sh" "$R" 7 "$stage" --included 11,12 2>&1)"
    check "stage=${stage} は書ける（コメントの id が返る）" '1001' "$out"
done
for stage in reviewing merging resolving-conflict fixing; do
    fresh ok
    fails "stage=${stage} は --current が無いと書けない" "$SCRIPTS/progress.sh" "$R" 7 "$stage"
    out="$("$SCRIPTS/progress.sh" "$R" 7 "$stage" --current 13 2>&1)"
    check "stage=${stage} は --current 付きで書ける" '1001' "$out"
done
fails "stage=ci-waiting に --current は付けられない" "$SCRIPTS/progress.sh" "$R" 7 ci-waiting --current 13
fails "--ci-fix が整数でないと書けない" "$SCRIPTS/progress.sh" "$R" 7 ci-waiting --ci-fix one
fails "PR 番号が数字でないと書けない" "$SCRIPTS/progress.sh" "$R" abc ci-waiting
fails "owner/repo の形でないと書けない" "$SCRIPTS/progress.sh" repo 7 ci-waiting
fails "不明な旗は書けない" "$SCRIPTS/progress.sh" "$R" 7 ci-waiting --stage 'done'

# --- 2. 進み具合のコメントの中身と、1 件を書き換えること -------------------------------------

fresh p
"$SCRIPTS/progress.sh" "$R" 7 ci-waiting --included 11,12 --pending 14 --excluded '13=ドラフトのため' --excluded $'14="引用符"\nと改行' --ci-fix 2 >/dev/null
body="$(jq -r '.[0].body' "$FAKE_GH_DIR/comments.json")"
check "1 行目はマーカー" "$PROGRESS_MARKER" "$(head -n1 <<<"$body")"
json="$(ms_json_of_body <<<"$body")"
check "進み具合の JSON のキーは契約の順" \
    '["version","stage","current_pr","included","excluded","pending","ci_fix_count","updated_at"]' "$(jq -c 'keys_unsorted' <<<"$json")"
check "stage・current_pr・included・pending・ci_fix_count" 'ci-waiting null [11,12] [14] 2' \
    "$(jq -r '"\(.stage) \(.current_pr) \(.included | tojson) \(.pending | tojson) \(.ci_fix_count)"' <<<"$json")"
check "excluded の理由は、日本語・引用符を壊さず、改行は空白 1 つ" '[{"pr":13,"reason":"ドラフトのため"},{"pr":14,"reason":"\"引用符\" と改行"}]' "$(jq -c '.excluded' <<<"$json")"
if [[ "$(jq -r .updated_at <<<"$json")" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]; then ok "updated_at は UTC の ISO 8601（Z 付き）"; else ng "updated_at の形が違う"; fi
check "JSON の下に人向けの 1 行がある" '1' "$(awk '$0 == "```" { s = 1; next } s && NF { n++ } END { print n + 0 }' <<<"$body")"

id1="$("$SCRIPTS/progress.sh" "$R" 7 local-checks)"
check "2 回目は同じコメントを書き換える（件数 1・同じ id）" '1 1001' "$(comments_with "$PROGRESS_MARKER") ${id1}"
check "書き換えたあとの stage" 'local-checks' "$(jq -r '.[0].body' "$FAKE_GH_DIR/comments.json" | ms_json_of_body | jq -r .stage)"
check "コメントの id を控えていなくても、マーカーで見つけて書き換える（POST は 1 回だけ）" '1' "$(calls | grep -c 'issues/7/comments -F' || true)"

# 別の人のコメントがあっても、マーカーで始まるものだけを対象にする
fresh q
jq -n '[{id: 5, repo: "o/r", pr: 7, body: "ご確認ください\n<!-- nefos-base:merge-sweep:progress -->"}]' >"$FAKE_GH_DIR/comments.json"
id2="$("$SCRIPTS/progress.sh" "$R" 7 ci-waiting)"
check "マーカーで始まらないコメントは書き換えず、新しく作る" '1001 2' "${id2} $(jq 'length' "$FAKE_GH_DIR/comments.json")"

# 進み具合が（何かの事情で）2 件あっても、1 件目だけを書き換える
fresh r
jq -n '[{id: 8, repo: "o/r", pr: 7, body: "<!-- nefos-base:merge-sweep:progress -->\nold1"}, {id: 9, repo: "o/r", pr: 7, body: "<!-- nefos-base:merge-sweep:progress -->\nold2"}]' >"$FAKE_GH_DIR/comments.json"
check "マーカー付きが複数あれば、先頭の 1 件の id を返す" '8' "$("$SCRIPTS/progress.sh" "$R" 7 ci-waiting)"
check "2 件目は触らない" 'old2' "$(jq -r '.[1].body' "$FAKE_GH_DIR/comments.json" | tail -n1)"

# --- 3. open-pr.sh ------------------------------------------------------------------------

fresh o
echo "本文" >"$tmp/body.md"
out="$("$SCRIPTS/open-pr.sh" "$R" main merge-sweep/20261218-0100 'merge-sweep: #11' "$tmp/body.md" local-checks --included 11 2>&1)"
check "open-pr.sh は統合 PR の番号を返す" '7' "$out"
check "統合 PR はドラフトで作る" 'true' "$(cat "$FAKE_GH_DIR/draft-7")"
check "作った時点で進み具合のコメントが 1 件できている（PR が 1 本だけでも）" '1' "$(comments_with "$PROGRESS_MARKER")"
check "最初の stage は渡したもの" 'local-checks' "$(jq -r '.[0].body' "$FAKE_GH_DIR/comments.json" | ms_json_of_body | jq -r .stage)"
check "本文のファイルが --body-file で渡る" '本文' "$(cat "$FAKE_GH_DIR/created-body.md")"
check "gh pr create が先、コメントが後" 'pr api' "$(calls | awk '{print $1}' | grep -E '^(pr|api)$' | awk '!s[$0]++' | tr '\n' ' ' | sed 's/ $//')"
fresh o
fails "reviewing に --current が無いと、PR を作る前に失敗する" "$SCRIPTS/open-pr.sh" "$R" main b t "$tmp/body.md" reviewing --included 11
check "引数が足りないときは PR もコメントも作らない" '' "$(calls)"
fresh o
fails "stage が不正だと PR を作らない" "$SCRIPTS/open-pr.sh" "$R" main b t "$tmp/body.md" 'done'
check "不正な stage のとき gh を呼ばない" '' "$(calls)"
fails "本文のファイルが無いと PR を作らない" "$SCRIPTS/open-pr.sh" "$R" main b t "$tmp/none.md" local-checks

# --- 4. finish.sh -------------------------------------------------------------------------

# shellcheck disable=SC2120
finish_ready() {
    "$SCRIPTS/finish.sh" "$R" 7 ready --base main --branch merge-sweep/20261218-0100 --head-sha "$SHA" --ci success \
        --included 11,12 --excluded '13=ドラフトのため' --untested 'docker での動作' "$@"
}

fresh f
export FAKE_GH_HEAD="$SHA"
"$SCRIPTS/open-pr.sh" "$R" main merge-sweep/20261218-0100 t "$tmp/body.md" ci-waiting --included 11,12 >/dev/null
out="$(finish_ready 2>/dev/null)"
rc=$?
check "ready: 終了コード 0" '0' "$rc"
check "ready: 進み具合は 1 件で stage=ready（done ではない）" '1 ready' "$(comments_with "$PROGRESS_MARKER") $(jq -r --arg m "$PROGRESS_MARKER" '[.[] | select(.body | startswith($m))][0].body' "$FAKE_GH_DIR/comments.json" | ms_json_of_body | jq -r .stage)"
check "ready: 結果のコメントが 1 件ある（書かれないまま終わらない）" '1' "$(comments_with "$RESULT_MARKER")"
check "ready: ドラフトが外れる" 'false' "$(cat "$FAKE_GH_DIR/draft-7")"
res="$(jq -r --arg m "$RESULT_MARKER" '[.[] | select(.body | startswith($m))][0].body' "$FAKE_GH_DIR/comments.json")"
check "結果のコメントの 1 行目はマーカー・JSON は 1 つ" "$RESULT_MARKER 1" "$(head -n1 <<<"$res") $(grep -c '^```json$' <<<"$res")"
check "結果の JSON のキーは契約の順" \
    '["version","status","base","branch","integration_pr","head_sha","ci","included","excluded","close_candidates","untested","decision_needed"]' \
    "$(ms_json_of_body <<<"$res" | jq -c 'keys_unsorted')"
check "結果の中身（status・base・branch・integration_pr・head_sha・ci）" 'ready main merge-sweep/20261218-0100 7 '"$SHA"' success' \
    "$(ms_json_of_body <<<"$res" | jq -r '"\(.status) \(.base) \(.branch) \(.integration_pr) \(.head_sha) \(.ci)"')"
check "close_candidates は included と同じ（外した PR は入れない）・decision_needed は null" '[11,12] null' \
    "$(ms_json_of_body <<<"$res" | jq -r '"\(.close_candidates | tojson) \(.decision_needed)"')"
check "標準出力の最後の 1 行は結果の JSON（コメントと同じ内容）" "$(ms_json_of_body <<<"$res" | jq -cS .)" "$(tail -n1 <<<"$out" | jq -cS .)"
check "標準出力の最後は 1 行の JSON" '1' "$(tail -n1 <<<"$out" | wc -l | tr -d ' ')"
finish_ready >/dev/null 2>&1
check "実行し直しても、結果のコメントは増えない" '1' "$(comments_with "$RESULT_MARKER")"
check "実行し直しても、進み具合は 1 件のまま" '1' "$(comments_with "$PROGRESS_MARKER")"

# 進み具合のコメントが一度も作られていなくても（nefos-base #93 / #100）、止まるときに作る
fresh g
export FAKE_GH_HEAD="$SHA"
echo true >"$FAKE_GH_DIR/draft-7"
finish_ready >/dev/null 2>&1
check "進み具合が無いまま止まっても、止まるときに進み具合（ready）と結果が両方できる" '1 1' "$(comments_with "$PROGRESS_MARKER") $(comments_with "$RESULT_MARKER")"

# needs-decision / failed
fresh n
export FAKE_GH_HEAD="$SHA"
echo true >"$FAKE_GH_DIR/draft-7"
out="$("$SCRIPTS/finish.sh" "$R" 7 needs-decision --base main --branch b --head-sha "$SHA" --ci failure --included 11 \
    --excluded '12=コンフリクト' --ci-fix 3 --decision 'CI の直しの上限（3 回）を超えた: test' 2>/dev/null)"
check "needs-decision: 進み具合の stage・draft は外さない" 'needs-decision true' \
    "$(jq -r --arg m "$PROGRESS_MARKER" '[.[] | select(.body | startswith($m))][0].body' "$FAKE_GH_DIR/comments.json" | ms_json_of_body | jq -r .stage) $(cat "$FAKE_GH_DIR/draft-7")"
check "needs-decision: 結果に decision_needed・ci_fix_count が入る" 'CI の直しの上限（3 回）を超えた: test 3' \
    "$(jq -r '.decision_needed' <<<"$out") $(jq -r --arg m "$PROGRESS_MARKER" '[.[] | select(.body | startswith($m))][0].body' "$FAKE_GH_DIR/comments.json" | ms_json_of_body | jq -r .ci_fix_count)"
check "needs-decision: 結果のコメントが 1 件" '1' "$(comments_with "$RESULT_MARKER")"
fresh n
export FAKE_GH_HEAD="$SHA"
echo true >"$FAKE_GH_DIR/draft-7"
"$SCRIPTS/finish.sh" "$R" 7 failed --base main --branch b --head-sha "$SHA" --ci none --included 11 --decision 'gh が使えない' >/dev/null 2>&1
check "failed: 進み具合と結果が書かれる" '1 1' "$(comments_with "$PROGRESS_MARKER") $(comments_with "$RESULT_MARKER")"

# 入力の矛盾は、GitHub に何も書かずに失敗する
fresh x
export FAKE_GH_HEAD="$SHA"
fails "ready で ci が success でないと失敗する" "$SCRIPTS/finish.sh" "$R" 7 ready --base main --branch b --head-sha "$SHA" --ci failure
fails "needs-decision に --decision が無いと失敗する" "$SCRIPTS/finish.sh" "$R" 7 needs-decision --base main --branch b --head-sha "$SHA" --ci failure
fails "failed に --decision が無いと失敗する" "$SCRIPTS/finish.sh" "$R" 7 failed --base main --branch b --head-sha "$SHA" --ci none
fails "ready に --decision を付けると失敗する" "$SCRIPTS/finish.sh" "$R" 7 ready --base main --branch b --head-sha "$SHA" --ci success --decision x
fails "status が不正（done）だと失敗する" "$SCRIPTS/finish.sh" "$R" 7 'done' --base main --branch b --head-sha "$SHA" --ci success
fails "status が不正（完了）だと失敗する" "$SCRIPTS/finish.sh" "$R" 7 完了 --base main --branch b --head-sha "$SHA" --ci success
fails "ci が不正だと失敗する" "$SCRIPTS/finish.sh" "$R" 7 failed --base main --branch b --head-sha "$SHA" --ci ok --included 11 --decision x
fails "status に空白入りの 2 語は通らない" "$SCRIPTS/finish.sh" "$R" 7 'ready needs-decision' --base main --branch b --head-sha "$SHA" --ci success --included 11
fails "統合 PR があるのに --included が無いと失敗する" "$SCRIPTS/finish.sh" "$R" 7 ready --base main --branch b --head-sha "$SHA" --ci success
fails "no-pr に --included を付けると失敗する" "$SCRIPTS/finish.sh" - none no-pr --base main --ci none --included 11
fails "head-sha が 40 桁でないと失敗する" "$SCRIPTS/finish.sh" "$R" 7 ready --base main --branch b --head-sha abc123 --ci success
fails "統合 PR があるのに head-sha が無いと失敗する" "$SCRIPTS/finish.sh" "$R" 7 ready --base main --branch b --ci success
fails "no-pr に統合 PR の番号を付けると失敗する" "$SCRIPTS/finish.sh" "$R" 7 no-pr --base main --ci none
fails "統合 PR が無い ready は失敗する" "$SCRIPTS/finish.sh" - none ready --base main --ci success
fails "統合 PR が無いのに --ci が none でないと失敗する" "$SCRIPTS/finish.sh" - none failed --base main --ci failure --decision x
fails "no-pr にブランチを付けると失敗する" "$SCRIPTS/finish.sh" - none no-pr --base main --branch b --ci none
check "矛盾した入力では GitHub に何も書かない" '' "$(calls | grep -E 'api|pr ready' || true)"

fresh h
export FAKE_GH_HEAD=ffffffffffffffffffffffffffffffffffffffff
echo true >"$FAKE_GH_DIR/draft-7"
fails "head-sha が統合 PR の head と違うと失敗する" finish_ready
check "head が違うときは何も書かない（ドラフトも外さない）" '0 true' "$(comments_with "$RESULT_MARKER") $(cat "$FAKE_GH_DIR/draft-7")"

# 統合 PR が無いとき
fresh z
out="$("$SCRIPTS/finish.sh" - none no-pr --base main --ci none --excluded '11=ドラフトのため' 2>/dev/null)"
check "no-pr: GitHub を呼ばない" '' "$(calls)"
check "no-pr: 結果の JSON（branch・integration_pr・head_sha は null）" 'no-pr null null null none' \
    "$(jq -r '"\(.status) \(.branch) \(.integration_pr) \(.head_sha) \(.ci)"' <<<"$out")"
fresh z
out="$("$SCRIPTS/finish.sh" - none failed --base '' --ci none --decision '引数が不正: PR が 0 個' 2>/dev/null)"
check "統合 PR の前の failed: JSON だけ出す" 'failed null 引数が不正: PR が 0 個' "$(jq -r '"\(.status) \(.integration_pr) \(.decision_needed)"' <<<"$out")"

# 書き込みが残っていなければ、非 0 で終わる（結果のコメントが書かれないまま、完了にならない）
fresh v
export FAKE_GH_HEAD="$SHA" FAKE_GH_DROP_RESULT=1
echo true >"$FAKE_GH_DIR/draft-7"
fails "結果のコメントが読み直せないと非 0 で終わる（標準出力に JSON を出さない）" finish_ready
fresh v
export FAKE_GH_HEAD="$SHA" FAKE_GH_NO_READY=1
echo true >"$FAKE_GH_DIR/draft-7"
fails "ready でドラフトが外れていないと非 0 で終わる" finish_ready

# --- 5. 一時ファイル ---------------------------------------------------------------------------

fresh t
export FAKE_GH_HEAD="$SHA"
echo true >"$FAKE_GH_DIR/draft-7"
finish_ready >/dev/null 2>&1
check "一時ファイルを残さない" '' "$(ls "$TMPDIR")"

# 同時に走る 2 つの実行（別の PR・別の stage）が、互いの本文を上書きしない
fresh c1
export FAKE_GH_SLEEP=0.4
FAKE_GH_DIR="$tmp/state-ca" "$SCRIPTS/progress.sh" "$R" 7 local-checks --included 1 >/dev/null &
pa=$!
FAKE_GH_DIR="$tmp/state-cb" "$SCRIPTS/progress.sh" "$R" 7 ci-waiting --included 2 >/dev/null &
pb=$!
wait "$pa" "$pb"
check "同時に走っても、それぞれの本文が書かれる（A）" 'local-checks [1]' \
    "$(jq -r '.[0].body' "$tmp/state-ca/comments.json" | ms_json_of_body | jq -r '"\(.stage) \(.included | tojson)"')"
check "同時に走っても、それぞれの本文が書かれる（B）" 'ci-waiting [2]' \
    "$(jq -r '.[0].body' "$tmp/state-cb/comments.json" | ms_json_of_body | jq -r '"\(.stage) \(.included | tojson)"')"
unset FAKE_GH_SLEEP

# スクリプトと SKILL.md に、共有の固定名の一時ファイルが無い
# 禁止を説明する行（「共有の固定名にしない」）は除く
fixed_tmp="$(grep -rnE '/tmp/[A-Za-z_]+\.(md|json|txt)' "$SCRIPTS" "$SKILL" | grep -v '共有の固定名にしない' || true)"
if [[ -n "$fixed_tmp" ]]; then
    ng "共有の固定名の一時ファイル（/tmp/…）がある: $(head -3 <<<"$fixed_tmp" | tr '\n' ' ')"
else
    ok "共有の固定名の一時ファイル（/tmp/…）が無い"
fi
if grep -q 'mktemp' "$SKILL"; then ok "SKILL.md が PR 本文の一時ファイルを mktemp で作るよう書いている"; else ng "SKILL.md に mktemp の指示が無い"; fi

# --- 6. 3 版の同期 --------------------------------------------------------------------------

claude_dir="$DOTFILES_DIR/.claude/skills/merge-sweep"
for other in "$DOTFILES_DIR/omp/skills/merge-sweep" "$DOTFILES_DIR/.codex/skills/merge-sweep"; do
    label="${other#"$DOTFILES_DIR"/}"
    if diff -r -x SKILL.md "$claude_dir" "$other" >/dev/null; then ok "${label}: scripts が .claude と同じ"; else ng "${label}: scripts が .claude と違う"; fi
done
if diff -q "$claude_dir/SKILL.md" "$DOTFILES_DIR/omp/skills/merge-sweep/SKILL.md" >/dev/null; then ok "omp/skills: SKILL.md が .claude と同じ"; else ng "omp/skills: SKILL.md が .claude と違う"; fi
if [[ -z "$(diff "$claude_dir/SKILL.md" "$DOTFILES_DIR/.codex/skills/merge-sweep/SKILL.md" | grep -E '^[<>]' | grep -vE '^< (argument-hint|user-invocable): ')" ]]; then
    ok ".codex: SKILL.md は .claude と argument-hint・user-invocable の 2 行しか違わない"
else
    ng ".codex: SKILL.md が .claude と前書き以外も違う"
fi
for f in progress.sh open-pr.sh finish.sh; do
    [[ -x "$claude_dir/scripts/$f" ]] && ok "$f は実行できる" || ng "$f に実行権限が無い"
done

exit "$fail"
