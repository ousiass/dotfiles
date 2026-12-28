#!/usr/bin/env bash
# pr-flow（PR 1 本のレビュー・直し・コメント・マージ）の補助スクリプトと SKILL.md の回帰テスト。
# フレームワークは使わず bash だけで完結させる。gh はスタブに差し替える（実在の PR には何もしない）。
#
#   ./tests/pr_flow_test.sh
#
# 守るもの:
#   1. parse-args.sh：呼び出し側（Nefos Base）の旗（--fix・--post-comments・--merge）を、選んだものだけ読む。
#      旗が無ければ全部 0（安全側）。--merge があるのに 40 桁の --head が無ければ MERGE_STOP=no-head。
#      未知の引数・読めない値・PR 番号の不正は、何も出さずに失敗する。旗のあとの条件の行は読まない。
#   2. merge-pr.sh：head が渡された SHA と違う・CI が失敗／未了・コンフリクト・ドラフト・OPEN でない、のどれでも
#      `gh pr merge` を呼ばない。条件を満たすときだけ `gh pr merge <PR> --merge --match-head-commit <SHA>` を
#      呼び、--squash・--rebase・--auto・--admin は付けない。--check はマージしない。
#   3. 再開（resume.sh と merge-pr.sh --ready）：push 成功後・ドラフト解除前に中断して呼び直すと、自分の push と
#      判定してドラフト解除まで進み、古い --head ではマージしない。他人の push・戻されたドラフトは差分や理由を
#      出して止まる。git は一時ディレクトリのリポジトリに対して実行する。
#   4. .claude・.codex・omp/skills の同期と、SKILL.md の安全側の文面。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PARSE="$DOTFILES_DIR/.claude/skills/pr-flow/scripts/parse-args.sh"
MERGE="$DOTFILES_DIR/.claude/skills/pr-flow/scripts/merge-pr.sh"
RESUME="$DOTFILES_DIR/.claude/skills/pr-flow/scripts/resume.sh"

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

# check <説明> <期待する値> <実際の値>
check() {
    if [[ "$2" == "$3" ]]; then ok "$1"; else ng "$1 (期待: $2 / 実際: $3)"; fi
}

# fails <説明> <コマンド...> : 終了コードが 2 で、標準出力に何も出さないこと
fails() {
    local desc="$1" out rc
    shift
    out="$("$@" 2>/dev/null)"
    rc=$?
    if [[ "$rc" -eq 2 && -z "$out" ]]; then ok "$desc"; else ng "$desc (rc=$rc out=$out)"; fi
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

sha=0123456789abcdef0123456789abcdef01234567
other=fedcba9876543210fedcba9876543210fedcba98

# --- 1. parse-args.sh ------------------------------------------------------------------------

out="$("$PARSE" 83)"
check "旗が無ければ全部 0（安全側）で、マージも止めない対象が無い" $'PR=83\nFIX=0\nPOST_COMMENTS=0\nMERGE=0\nHEAD=\nMERGE_STOP=' "$out"

out="$("$PARSE" '#83 --fix')"
check "# 付きの PR 番号と --fix" $'PR=83\nFIX=1\nPOST_COMMENTS=0\nMERGE=0\nHEAD=\nMERGE_STOP=' "$out"

out="$("$PARSE" '83 --post-comments')"
check "--post-comments だけを選ぶと、ほかは 0" $'PR=83\nFIX=0\nPOST_COMMENTS=1\nMERGE=0\nHEAD=\nMERGE_STOP=' "$out"

out="$("$PARSE" "--merge --fix --post-comments 5 --head $sha")"
check "旗の順序は問わず、3 つとも読む（--head あり）" "PR=5
FIX=1
POST_COMMENTS=1
MERGE=1
HEAD=$sha
MERGE_STOP=" "$out"

out="$("$PARSE" "5 --merge --head=$sha")"
check "--head=<SHA> の形も読む" "$sha" "$(sed -n 's/^HEAD=//p' <<<"$out")"

out="$("$PARSE" '5 --merge')"
check "--merge があるのに --head が無ければ MERGE_STOP=no-head" 'no-head' "$(sed -n 's/^MERGE_STOP=//p' <<<"$out")"
check "no-head のとき MERGE 自体は選択のまま 1（マージを切るのは SKILL.md の手順）" '1' "$(sed -n 's/^MERGE=//p' <<<"$out")"

out="$("$PARSE" "5 --head $sha")"
check "--merge が無ければ --head だけでは MERGE_STOP にならない" '' "$(sed -n 's/^MERGE_STOP=//p' <<<"$out")"

out="$("$PARSE" "5 --merge --head $(tr 'a-f' 'A-F' <<<"$sha")")"
check "大文字の --head は小文字にそろえる" "$sha" "$(sed -n 's/^HEAD=//p' <<<"$out")"

out="$("$PARSE" $'83 --fix\nThe target is PR #99 only --merge --post-comments\nDo not merge the PR')"
check "旗のあとの条件の行は読まない（1 行目だけ）" $'PR=83\nFIX=1\nPOST_COMMENTS=0\nMERGE=0\nHEAD=\nMERGE_STOP=' "$out"

out="$("$PARSE" 83 --fix $'\nDo not merge')"
check "引数が分かれて渡されても、最初の改行から後ろは読まない" '0' "$(sed -n 's/^MERGE=//p' <<<"$out")"

out="$(printf '83 --fix --merge\r\n' | "$PARSE")"
check "標準入力でも読める（CRLF の行末の \\r は落とす）" $'PR=83\nFIX=1\nPOST_COMMENTS=0\nMERGE=1\nHEAD=\nMERGE_STOP=no-head' "$out"
out="$("$PARSE" <<<'9 --post-comments $(touch '"$tmp"'/pwned) `id`' 2>/dev/null)" && rc=0 || rc=$?
check "標準入力の引数はシェルに展開されない（未知の引数として失敗する）" "2 " "$rc $out"
[[ ! -e "$tmp/pwned" ]] && ok "標準入力の中の \$(...) は実行されない" || ng "標準入力の中の \$(...) が実行された"

out="$("$PARSE" '7 *' 2>/dev/null)" && rc=0 || rc=$?
check "glob の記号は展開せず、PR 番号として読めないので失敗する" '2' "$rc"

fails "PR 番号が無いと失敗する" "$PARSE" '--fix'
fails "空の引数は失敗する" "$PARSE" ''
fails "PR 番号が 2 つあると失敗する" "$PARSE" '1 2'
fails "PR 番号が数字でないと失敗する" "$PARSE" 'abc'
fails "PR 番号が 0 だと失敗する" "$PARSE" '0'
fails "未知の旗は失敗する" "$PARSE" '1 --squash'
fails "旗に値を付けると未知として失敗する" "$PARSE" '1 --fix=true'
fails "--head に値が無いと失敗する" "$PARSE" '1 --merge --head'
fails "--head が 40 桁でないと失敗する" "$PARSE" '1 --merge --head abc123'
fails "--head の値が旗だと失敗する" "$PARSE" '1 --head --merge'
fails "--head が 16 進でないと失敗する" "$PARSE" "1 --merge --head ${sha//0/z}"
fails "--head= の値が空だと失敗する" "$PARSE" '1 --merge --head='
fails "--head=<SHA> と --head <SHA> の混在で重複すると失敗する" "$PARSE" "1 --head=$sha --head $sha"
fails "--head が重複すると失敗する" "$PARSE" "1 --merge --head $sha --head $other"

# --- 2. merge-pr.sh（gh をスタブにする） -------------------------------------------------------

stubdir="$tmp/bin"
mkdir -p "$stubdir"
cat >"$stubdir/gh" <<'STUB'
#!/usr/bin/env bash
# テスト用の gh。呼び出しを $GH_LOG に追記し、フィクスチャ（$GH_VIEW）を返す。実在の PR には何もしない。
printf '%s\n' "$*" >>"$GH_LOG"
case "$1 $2" in
"pr view")
    if [[ -f "$GH_MERGED_MARK" ]]; then
        # マージ操作のあとの読み取りを、最初の $GH_AFTER_FAILS 回だけ失敗させる（読めない状況の再現）
        if [[ -n "${GH_AFTER_FAILS:-}" ]]; then
            n="$(cat "$GH_AFTER_COUNT" 2>/dev/null || echo 0)"
            if ((n < GH_AFTER_FAILS)); then
                echo $((n + 1)) >"$GH_AFTER_COUNT"
                echo "gh: network error" >&2
                exit 1
            fi
        fi
        cat "$GH_VIEW_AFTER"
    elif [[ -n "${GH_VIEW_FIRST:-}" && ! -f "$GH_FIRST_MARK" ]]; then
        : >"$GH_FIRST_MARK"
        cat "$GH_VIEW_FIRST"
    else
        cat "$GH_VIEW"
    fi
    ;;
"pr merge")
    # 失敗したマージは、既定ではサーバー側に反映されない。GH_MERGE_APPLIED=1 は「応答だけ失敗してマージは済んだ」
    if [[ "${GH_MERGE_RC:-0}" -eq 0 || -n "${GH_MERGE_APPLIED:-}" ]]; then
        : >"$GH_MERGED_MARK"
    fi
    exit "${GH_MERGE_RC:-0}"
    ;;
"api "*)
    echo "${GH_PARENTS:-}"
    ;;
"pr ready")
    [[ "${GH_READY_RC:-0}" -ne 0 ]] || : >"$GH_MERGED_MARK"
    exit "${GH_READY_RC:-0}"
    ;;
*)
    echo "unexpected gh call: $*" >&2
    exit 99
    ;;
esac
STUB
chmod +x "$stubdir/gh"

# 条件を満たす PR のスタブ（ok）。一部だけ jq で書き換えて、満たさない PR を作る。
cat >"$tmp/ok.json" <<EOF
{"state":"OPEN","isDraft":false,"mergeable":"MERGEABLE","mergeStateStatus":"CLEAN","headRefOid":"$sha",
 "statusCheckRollup":[
  {"__typename":"CheckRun","name":"lint","status":"COMPLETED","conclusion":"SUCCESS"},
  {"__typename":"CheckRun","name":"test","status":"COMPLETED","conclusion":"SKIPPED"},
  {"__typename":"StatusContext","context":"ext","state":"SUCCESS"}]}
EOF
merge_commit=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
cat >"$tmp/after.json" <<EOF
{"state":"MERGED","mergeCommit":{"oid":"$merge_commit"}}
EOF

# run_merge <fixture> <引数...> : gh をスタブにして merge-pr.sh を実行する。標準出力を $out、終了コードを $rc、gh の呼び出しを $log に入れる。
run_merge() {
    local fixture="$1"
    shift
    : >"$tmp/gh.log"
    rm -f "$tmp/merged.mark" "$tmp/first.mark" "$tmp/after.count"
    out="$(PATH="$stubdir:$PATH" GH_LOG="$tmp/gh.log" GH_AFTER_COUNT="$tmp/after.count" GH_VIEW="$fixture" GH_VIEW_AFTER="${GH_VIEW_AFTER_OVERRIDE:-$tmp/after.json}" GH_MERGED_MARK="$tmp/merged.mark" \
        GH_VIEW_FIRST="${GH_VIEW_FIRST_OVERRIDE:-}" GH_FIRST_MARK="$tmp/first.mark" PR_FLOW_RETRY_SLEEP=0 \
        GH_PARENTS="p1,p2" "$MERGE" "$@" 2>/dev/null)" && rc=0 || rc=$?
    log="$(cat "$tmp/gh.log")"
}

# refuses <説明> <フィクスチャ> <理由に含まれる語> : マージせず exit 10（gh pr merge を呼ばない）
refuses() {
    local desc="$1" fixture="$2" word="$3"
    run_merge "$fixture" 12 "$sha"
    if [[ "$rc" -eq 10 && "$out" == "STOP: "*"$word"* && "$log" != *"pr merge"* ]]; then
        ok "$desc"
    else
        ng "$desc (rc=$rc out=$out log=$log)"
    fi
}

run_merge "$tmp/ok.json" 12 "$sha"
check "条件を満たせばマージして、マージコミットと親を出す" "MERGED: PR #12 merge=$merge_commit parents=p1,p2" "$out"
check "終了コードは 0" '0' "$rc"
check "マージは --merge と --match-head-commit <渡された SHA> だけ" "pr merge 12 --merge --match-head-commit $sha" "$(grep '^pr merge' <<<"$log")"
if grep -qE -- '--(squash|rebase|auto|admin|delete-branch)' <<<"$log"; then ng "gh pr merge に禁止の旗が付いた: $log"; else ok "squash・rebase・auto・admin・delete-branch を付けない"; fi
check "gh pr merge は 1 回だけ" '1' "$(grep -c '^pr merge' <<<"$log")"

run_merge "$tmp/ok.json" --check 12 "$sha"
check "--check は条件を確かめるだけ" "OK: PR #12 head=$sha" "$out"
if [[ "$log" == *"pr merge"* ]]; then ng "--check で gh pr merge を呼んだ: $log"; else ok "--check は gh pr merge を呼ばない"; fi

# 再現確認: push で head が変わった PR（レビュー・直しのあと）は、渡された SHA と違うのでマージしない
jq --arg o "$other" '.headRefOid = $o' "$tmp/ok.json" >"$tmp/moved.json"
refuses "head が渡された SHA と違えばマージしない（push で head が変わったとき）" "$tmp/moved.json" "head が渡された SHA と違う"
run_merge "$tmp/moved.json" 12 "$sha"
if [[ "$out" == *"$other"* && "$out" == *"$sha"* ]]; then ok "head の不一致は両方の SHA を理由に出す"; else ng "不一致の理由に SHA が無い: $out"; fi

jq '.statusCheckRollup[0].conclusion = "FAILURE"' "$tmp/ok.json" >"$tmp/ci-fail.json"
refuses "CI が失敗していればマージしない" "$tmp/ci-fail.json" "失敗"
jq '.statusCheckRollup[1] = {"__typename":"CheckRun","name":"slow","status":"IN_PROGRESS","conclusion":null}' "$tmp/ok.json" >"$tmp/ci-pending.json"
refuses "CI が終わっていなければマージしない" "$tmp/ci-pending.json" "終わっていない"
jq '.statusCheckRollup[2].state = "PENDING"' "$tmp/ok.json" >"$tmp/status-pending.json"
refuses "外部のステータスが未了ならマージしない" "$tmp/status-pending.json" "終わっていない"
jq '.statusCheckRollup[2].state = "FAILURE"' "$tmp/ok.json" >"$tmp/status-fail.json"
refuses "外部のステータスが失敗ならマージしない" "$tmp/status-fail.json" "失敗"
jq '.mergeable = "CONFLICTING" | .mergeStateStatus = "DIRTY"' "$tmp/ok.json" >"$tmp/conflict.json"
refuses "コンフリクトがあればマージしない" "$tmp/conflict.json" "コンフリクト"
jq '.mergeable = "UNKNOWN"' "$tmp/ok.json" >"$tmp/unknown.json"
refuses "マージできるか分からなければマージしない" "$tmp/unknown.json" "分からない"
jq '.mergeStateStatus = "BLOCKED"' "$tmp/ok.json" >"$tmp/blocked.json"
refuses "マージできる状態（CLEAN）でなければマージしない" "$tmp/blocked.json" "BLOCKED"
jq '.isDraft = true' "$tmp/ok.json" >"$tmp/draft.json"
refuses "ドラフトならマージしない" "$tmp/draft.json" "ドラフト"
jq '.state = "CLOSED"' "$tmp/ok.json" >"$tmp/closed.json"
refuses "OPEN でなければマージしない" "$tmp/closed.json" "OPEN でない"

for st in BEHIND UNSTABLE HAS_HOOKS DRAFT UNKNOWN; do
    jq --arg s "$st" '.mergeStateStatus = $s' "$tmp/ok.json" >"$tmp/state-$st.json"
    refuses "mergeStateStatus が $st ならマージしない" "$tmp/state-$st.json" "$st"
done
for c in CANCELLED TIMED_OUT ACTION_REQUIRED STALE STARTUP_FAILURE; do
    jq --arg c "$c" '.statusCheckRollup[0].conclusion = $c' "$tmp/ok.json" >"$tmp/concl-$c.json"
    refuses "チェックの結論が $c ならマージしない" "$tmp/concl-$c.json" "失敗"
done
for st in ERROR EXPECTED; do
    jq --arg s "$st" '.statusCheckRollup[2].state = $s' "$tmp/ok.json" >"$tmp/ctx-$st.json"
    refuses "外部のステータスが $st ならマージしない" "$tmp/ctx-$st.json" "チェックが"
done
jq '.statusCheckRollup = []' "$tmp/ok.json" >"$tmp/no-ci.json"
run_merge "$tmp/no-ci.json" --check 12 "$sha"
check "CI のチェックが 0 件ならそのまま通す（CI の無いリポジトリ）" "OK: PR #12 head=$sha" "$out"

jq '.statusCheckRollup = null' "$tmp/ok.json" >"$tmp/null-ci.json"
run_merge "$tmp/null-ci.json" --check 12 "$sha"
check "statusCheckRollup が null でも落ちない（チェック 0 件と同じ）" "OK: PR #12 head=$sha" "$out"

# mergeable は GitHub が遅れて計算する（UNKNOWN）。読み直して、決まったらそれに従う
jq '.mergeable = "UNKNOWN"' "$tmp/ok.json" >"$tmp/first-unknown.json"
GH_VIEW_FIRST_OVERRIDE="$tmp/first-unknown.json" run_merge "$tmp/ok.json" 12 "$sha"
check "mergeable が一時的に UNKNOWN でも、読み直してマージできる" "MERGED: PR #12 merge=$merge_commit parents=p1,p2" "$out"
GH_VIEW_FIRST_OVERRIDE="$tmp/first-unknown.json" run_merge "$tmp/conflict.json" 12 "$sha"
check "UNKNOWN のあとでコンフリクトと分かればマージしない" "10" "$rc"

# マージ直後に mergeCommit が遅れる／無いときも、マージしたことを隠さない
echo '{"state":"MERGED","mergeCommit":null}' >"$tmp/after-nosha.json"
GH_VIEW_AFTER_OVERRIDE="$tmp/after-nosha.json" run_merge "$tmp/ok.json" 12 "$sha"
check "マージ済みで SHA だけ読めないときは STOP にせず exit 0" "0 MERGED: PR #12 merge=unknown parents=unknown" "$rc $out"
echo '{"state":"OPEN","mergeCommit":null}' >"$tmp/after-open.json"
GH_VIEW_AFTER_OVERRIDE="$tmp/after-open.json" run_merge "$tmp/ok.json" 12 "$sha"
check "gh pr merge のあとも OPEN なら exit 11 で STOP" "11 STOP: マージ後の state が MERGED でない（OPEN）" "$rc $out"

# マージ操作のあとの読み取りに失敗しても、「マージしていない」と誤って報告しない（マージは済んでいるかもしれない）
GH_AFTER_FAILS=1 run_merge "$tmp/ok.json" 12 "$sha"
check "マージ後の最初の読み取りが 1 回失敗しても、読み直してマージ SHA と親を出す" "0 MERGED: PR #12 merge=$merge_commit parents=p1,p2" "$rc $out"
GH_AFTER_FAILS=99 run_merge "$tmp/ok.json" 12 "$sha"
check "マージ後の読み取りが読み直しても失敗するなら exit 12（マージされたか確認できない）" "12" "$rc"
if [[ "$out" == "STOP: マージされたか確認できない"* && "$out" != *"マージしていない"* ]]; then ok "exit 12 は「マージされたか確認できない」と書き、「マージしていない」とは書かない"; else ng "exit 12 の文面: $out"; fi
check "マージ後の読み取りを 3 回まで読み直す" '3' "$(grep -c '^pr view' <<<"$log" | awk '{print $1 - 1}')"
check "exit 12 でも gh pr merge は 1 回だけ（再マージしない）" '1' "$(grep -c '^pr merge' <<<"$log")"
echo 'not json{' >"$tmp/after-garbage.json"
GH_VIEW_AFTER_OVERRIDE="$tmp/after-garbage.json" run_merge "$tmp/ok.json" 12 "$sha"
check "マージ後の出力が JSON として読めなくても exit 12" "12" "$rc"
GH_MERGE_RC=1 GH_MERGE_APPLIED=1 GH_AFTER_FAILS=99 run_merge "$tmp/ok.json" 12 "$sha"
check "gh pr merge も失敗し、読み直しも失敗したら exit 12（マージしていないとは言えない）" "12" "$rc"
GH_MERGE_RC=1 GH_MERGE_APPLIED=1 run_merge "$tmp/ok.json" 12 "$sha"
check "gh pr merge は失敗でも、読み直して MERGED ならマージしたと報告する" "0 MERGED: PR #12 merge=$merge_commit parents=p1,p2" "$rc $out"
GH_MERGE_RC=1 run_merge "$tmp/ok.json" 12 "$sha"
check "gh pr merge が失敗し、読み直して OPEN なら exit 11（マージしていないと確かめた）" "11 STOP: gh pr merge が失敗した" "$rc $out"

# マージを試みて失敗したときは exit 11（成功と見せない）
: >"$tmp/gh.log"
rm -f "$tmp/merged.mark"
out="$(PATH="$stubdir:$PATH" GH_LOG="$tmp/gh.log" GH_VIEW="$tmp/ok.json" GH_VIEW_AFTER="$tmp/after.json" GH_MERGED_MARK="$tmp/merged.mark" GH_MERGE_RC=1 "$MERGE" 12 "$sha" 2>/dev/null)" && rc=0 || rc=$?
check "gh pr merge が失敗したら exit 11 で STOP" "11 STOP: gh pr merge が失敗した" "$rc $out"

# 引数の不正は exit 2 で、gh を呼ばない
for args in "" "12" "x $sha" "12 ${sha:0:39}" "12 $(tr 'a-f' 'A-F' <<<"$sha")" "--check"; do
    # shellcheck disable=SC2086 # 空の引数・足りない引数を再現するために分けて渡す
    run_merge "$tmp/ok.json" $args
    if [[ "$rc" -eq 2 && -z "$log" ]]; then ok "merge-pr.sh の引数が不正なら gh を呼ばず exit 2: '$args'"; else ng "不正な引数: '$args' (rc=$rc log=$log)"; fi
done

# --- 3. 再開（push 成功後・ドラフト解除前の中断など） -----------------------------------------

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 \
    GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
origin="$tmp/origin.git"
work="$tmp/work"
git init -q --bare "$origin"
git init -q "$work"
git -C "$work" remote add origin "$origin"

# commit <リポジトリ> <ファイル名> : コミットを 1 つ足して SHA を出す
commit() {
    echo "$2" >"$1/$2"
    git -C "$1" add "$2"
    git -C "$1" commit -qm "$2 を足す"
    git -C "$1" rev-parse HEAD
}
remote_head() { git -C "$origin" rev-parse "refs/heads/$1"; }

# run_resume <引数...> : 作業リポジトリで resume.sh を実行する（gh はスタブで、$view を返す）
run_resume() {
    out="$(cd "$work" && PATH="$stubdir:$PATH" GH_LOG="$tmp/gh.log" GH_MERGED_MARK="$tmp/no.mark" GH_VIEW="$view" \
        "$RESUME" "$@" 2>/dev/null)" && rc=0 || rc=$?
}
# ready <フィクスチャ> <PR> <SHA> : 作業リポジトリで merge-pr.sh --ready を実行する
ready() {
    pushd "$work" >/dev/null || exit 1
    GH_VIEW_AFTER_OVERRIDE="$tmp/undrafted.json" run_merge "$1" --ready "$2" "$3"
    popd >/dev/null || exit 1
}
# pr_json <ファイル> <head> <isDraft> : PR のフィクスチャを作る
pr_json() {
    jq --arg h "$2" --argjson d "$3" '.headRefOid = $h | .isDraft = $d | .mergeStateStatus = (if $d then "DRAFT" else "CLEAN" end)' \
        "$tmp/ok.json" >"$1"
}
echo '{"isDraft":false}' >"$tmp/undrafted.json"

a="$(commit "$work" a)"
git -C "$work" push -q origin "HEAD:refs/heads/feat"

# 再現（#120）: push が届いた直後に resume.sh ごと落ちる（PUSHED も出ず、ドラフトも解除されない）
killdir="$tmp/killbin"
mkdir -p "$killdir"
real_git="$(command -v git)"
cat >"$killdir/git" <<EOF
#!/usr/bin/env bash
if [[ "\$1" == "push" ]]; then
    "$real_git" "\$@"
    kill -9 "\$PPID"
    exit 0
fi
exec "$real_git" "\$@"
EOF
chmod +x "$killdir/git"
b="$(commit "$work" b)"
# $() の中で SIGKILL を受けるので、bash の「Killed」の通知も捨てる
{ out="$(cd "$work" && PATH="$killdir:$PATH" "$RESUME" push 12 feat "$a")" && rc=0 || rc=$?; } 2>/dev/null
check "中断の再現: push の直後に強制終了され、何も出力しない" "137 " "$rc $out"
check "中断の再現: push はリモートに届いている" "$b" "$(remote_head feat)"
git -C "$origin" update-ref refs/pull/12/head "$b"

# 呼び直し（同じ --head <push 前の head>）
pr_json "$tmp/draft-b.json" "$b" true
view="$tmp/draft-b.json"
run_resume check 12 "$a"
check "push 後・解除前に中断して呼び直すと、自分の push と判定する" $'0 RESUME=own-push\nHEAD='"$b"$'\nDRAFT=true' "$rc $out"

ready "$tmp/draft-b.json" 12 "$b"
check "続きのドラフト解除を行う" "0 READY: PR #12 head=$b" "$rc $out"
check "gh pr ready を 1 回だけ呼ぶ" "1 0" "$(grep -c '^pr ready 12$' <<<"$log") $(grep -c '^pr merge' <<<"$log")"

pr_json "$tmp/ready-b.json" "$b" false
run_merge "$tmp/ready-b.json" 12 "$a"
if [[ "$rc" -eq 10 && "$log" != *"pr merge"* ]]; then ok "自分の push のあとでも、古い --head ではマージしない"; else ng "古い --head でマージに進んだ (rc=$rc log=$log)"; fi

view="$tmp/ready-b.json"
run_resume check 12 "$a"
check "解除のあとに中断して呼び直しても、続きと判定する" $'0 RESUME=own-push\nHEAD='"$b"$'\nDRAFT=false' "$rc $out"
ready "$tmp/ready-b.json" 12 "$b"
check "解除済みなら gh pr ready を呼ばない" "0 READY: PR #12 head=$b already 0" "$rc $out $(grep -c '^pr ready' <<<"$log")"
run_resume check 12 "$b"
check "push 後の head を --head に渡した新しい依頼は approved" $'0 RESUME=approved\nHEAD='"$b"$'\nDRAFT=false' "$rc $out"
run_resume check 12
check "--head なしでも、自分の push の head は own-push" "RESUME=own-push" "${out%%$'\n'*}"

# 解除したドラフトを誰かが戻したら、解除し直さない
view="$tmp/draft-b.json"
run_resume check 12 "$a"
check "解除したドラフトが戻されていたら止まる" "10 STOP: pr-flow がドラフトを解除したあと、ドラフトに戻されている（head: ${b}）" "$rc $out"
run_resume check 12 "$b"
check "--head がいまの head でも、戻されたドラフトでは止まる" "10" "$rc"

# 想定外の更新: 別の clone から他人が push する
git clone -q -b feat "$origin" "$tmp/other" 2>/dev/null
c="$(commit "$tmp/other" other-change)"
git -C "$tmp/other" push -q origin "HEAD:refs/heads/feat"
git -C "$origin" update-ref refs/pull/12/head "$c"
pr_json "$tmp/draft-c.json" "$c" true
view="$tmp/draft-c.json"
run_resume check 12 "$a"
check "他人の push があれば止まる（exit 10）" "10" "$rc"
check "理由は、把握している head といまの head を出す" "STOP: pr-flow 以外の更新がある（把握している head: $b / いまの PR: ${c}）" "${out%%$'\n'*}"
if [[ "$out" == *"other-change を足す"* && "$out" == *"1 file changed"* && "$out" != *"b を足す"* ]]; then
    ok "差分は他人の更新分だけ（コミットと変更ファイル）"
else
    ng "差分の出力: $out"
fi

# ブランチが動いていたら push せず、記録も増やさない
git -C "$work" commit -q --allow-empty -m d
records="$(cat "$work/.git/pr-flow/12.log")"
run_resume push 12 feat "$b"
check "PR のブランチが動いていたら push しない" "10 $c" "$rc $(remote_head feat)"
check "push しなかったときは記録しない" "$records" "$(cat "$work/.git/pr-flow/12.log")"

# 2 回 push したあと（CI の直しなど）と、届かなかった push
git -C "$work" checkout -q -B chain "$a"
git -C "$work" push -q origin "HEAD:refs/heads/chain"
e="$(commit "$work" e)"
run_resume push 13 chain "$a"
check "push したら head を出す" "0 PUSHED: head=$e" "$rc $out"
f="$(commit "$work" f)"
run_resume push 13 chain "$e"
pr_json "$tmp/draft-f.json" "$f" true
view="$tmp/draft-f.json"
run_resume check 13 "$a"
check "2 回 push したあとも、最初の --head から自分の push をたどれる" "RESUME=own-push" "${out%%$'\n'*}"
printf '#!/bin/sh\nexit 1\n' >"$origin/hooks/pre-receive"
chmod +x "$origin/hooks/pre-receive"
commit "$work" g >/dev/null
run_resume push 13 chain "$f"
check "push が拒否されたら exit 11 で STOP" "11 STOP: push が拒否された（force しない） $f" "$rc $out $(remote_head chain)"
rm "$origin/hooks/pre-receive"
run_resume check 13 "$a"
check "届かなかった push の記録があっても、届いた head は自分の push" "RESUME=own-push" "${out%%$'\n'*}"

run_resume check 14 "$a"
check "記録が無い PR で --head と違う head は想定外" "10" "$rc"
run_resume check 14
check "--head も記録も無ければ none" "RESUME=none" "${out%%$'\n'*}"
run_resume check 14 abc
check "resume.sh の SHA が不正なら exit 2" "2" "$rc"

# --ready も条件を満たさなければ解除しない
jq '.statusCheckRollup[0].conclusion = "FAILURE"' "$tmp/draft-b.json" >"$tmp/draft-fail.json"
jq '.mergeable = "CONFLICTING"' "$tmp/draft-b.json" >"$tmp/draft-conflict.json"
for case in "draft-fail:$b" "draft-conflict:$b" "draft-b:$a"; do
    ready "$tmp/${case%:*}.json" 15 "${case#*:}"
    if [[ "$rc" -eq 10 && "$log" != *"pr ready"* ]]; then ok "条件を満たさなければ解除しない: ${case%:*}"; else ng "解除に進んだ: $case (rc=$rc log=$log)"; fi
done
GH_READY_RC=1 GH_VIEW_AFTER_OVERRIDE="$tmp/draft-b.json" ready "$tmp/draft-b.json" 15 "$b"
check "gh pr ready が失敗したら exit 11" "11" "$rc"
if [[ ! -e "$work/.git/pr-flow/15.log" ]]; then ok "解除できなかったときは記録しない"; else ng "解除の失敗を記録した"; fi

# --- 4. 3 か所の同期と SKILL.md の安全側の文面 -----------------------------------------------

# frontmatter（先頭の --- から次の --- まで）を除いた本文
body() { awk 'NR == 1 && $0 == "---" { fm = 1; next } fm && $0 == "---" { fm = 0; next } !fm' "$1"; }

claude="$DOTFILES_DIR/.claude/skills/pr-flow"
for v in .codex/skills omp/skills; do
    dir="$DOTFILES_DIR/$v/pr-flow"
    for name in parse-args.sh merge-pr.sh resume.sh; do
        if cmp -s "$claude/scripts/$name" "$dir/scripts/$name"; then ok "claude と一致: $v/pr-flow/scripts/$name"; else ng "claude と不一致: $v/pr-flow/scripts/$name"; fi
        if [[ -x "$dir/scripts/$name" ]]; then ok "実行できる: $v/pr-flow/scripts/$name"; else ng "実行権限が無い: $v/pr-flow/scripts/$name"; fi
    done
    for key in name description; do
        check "frontmatter の $key が一致: $v" "$(grep -m1 "^$key:" "$claude/SKILL.md")" "$(grep -m1 "^$key:" "$dir/SKILL.md")"
    done
    if [[ "$(body "$claude/SKILL.md")" == "$(body "$dir/SKILL.md")" ]]; then ok "SKILL.md の本文が一致: $v"; else ng "SKILL.md の本文が不一致: $v"; fi
done
for name in parse-args.sh merge-pr.sh resume.sh; do
    if [[ -x "$claude/scripts/$name" ]]; then ok "実行できる: .claude/skills/pr-flow/scripts/$name"; else ng "実行権限が無い: .claude/skills/pr-flow/scripts/$name"; fi
done
if diff -r "$claude" "$DOTFILES_DIR/omp/skills/pr-flow" >/dev/null; then ok "claude と omp が丸ごと一致"; else ng "claude と omp が不一致"; fi

for v in .claude/skills .codex/skills omp/skills; do
    f="$DOTFILES_DIR/$v/pr-flow/SKILL.md"
    for phrase in \
        '**`--merge` があっても、40 桁の `--head` が無ければマージしない。**' \
        'マージの手前で止め、理由（head SHA が渡されていない）を最終報告に書く' \
        '判定は push 後の head ではなく、渡された SHA との一致' \
        '`gh pr merge <PR> --merge --match-head-commit <SHA>`' \
        '`--squash`・`--rebase`・`--auto`・`--admin` は使わない' \
        '**テストを消したり飛ばしたりして通さない。** テストの skip・無効化・期待値を消すこともしない' \
        '引数が読めない' \
        '**何もせず**、理由を添えて状態 `失敗` で返す' \
        '旗が無ければ、コードを直さない・GitHub へ何も書かない・マージしない' \
        '条件の行が、旗より**多くを許す**' \
        'GitHub に何も書かない。`gh pr comment`・`gh pr review`・スレッドへの返信・resolve・書き込みの `gh api`' \
        'scripts/parse-args.sh <<'"'"'ARGS'"'"'' \
        'scripts/resume.sh check <PR> <--head の SHA>' \
        'scripts/resume.sh push <PR> <headRefName> <push 前の PR の head>' \
        'scripts/merge-pr.sh --ready <PR> <解除する head>' \
        '`gh pr view` で読み直した `headRefOid` は渡さない' \
        '**レビュー・直し・push・コメント・ドラフト解除・マージのどれもしない**' \
        '**前回の結果や、会話に残っている値は使わない**' \
        'gh pr checks <PR> --required' \
        'マージで GitHub に自動で閉じられる Issue が無い' \
        'PR にコメントを **1 件だけ**投稿する' \
        'git push origin HEAD:refs/heads/<headRefName>' \
        '- 状態: 完了 | 判断待ち | 失敗' \
        '`closingIssuesReferences` には状態が無いので、紐付いた Issue を **1 件ずつ** `gh issue view <number> --json state --jq .state` で確かめる' \
        '状態が読めない Issue があるときも、マージしない' \
        '「マージしていない」と決めつけない' \
        '`gh pr view <PR> --json state,mergeCommit` で `state` と `mergeCommit` を読み直す' \
        '「マージされたか確認できない」と報告する（`マージしていない` とは書かない）' \
        '#### CI の完了を待つ' \
        '**最大 30 分**待つ' \
        'CI が 30 分待っても終わらない' \
        '**待つ前と同じ条件を全部確かめ直す**' \
        '待ってもマージ条件はゆるめない' \
        '入るかどうかは、`merge-pr.sh` を呼ぶ**前**に、手順 1 の `gh pr view`（`statusCheckRollup`）で決める' \
        '`merge-pr.sh` の `STOP` の文面では決めない' \
        '| 12 | `STOP: マージされたか確認できない（…）` | **不明** | 下の読み直しをする。`MERGED` ならマージした（`完了`）' \
        '| 12 | `STOP: マージされたか確認できない（…）` |' \
        '| 1 | （標準エラーのみ） | していない（マージの前に `gh pr view` が読めなかった） |' \
        '| 2 | （標準エラーのみ） | していない（引数が不正' \
        '**40 桁の head SHA が無いと使えない**' \
        '"+refs/heads/<baseRefName>:refs/remotes/origin/<baseRefName>"' \
        '"+refs/pull/<PR>/head:refs/remotes/origin/pull/<PR>/head"' \
        '"+refs/heads/<headRefName>:refs/remotes/origin/<headRefName>"'; do
        if grep -qF -- "$phrase" "$f"; then ok "SKILL.md に文面がある: $v: ${phrase:0:36}…"; else ng "SKILL.md に文面が無い: $v: $phrase"; fi
    done
    # fetch は既定の refspec に頼らず、明示する（`git fetch origin "<base>"` の形を残さない）
    if grep -nE 'git fetch origin "[^+"]' "$f" >/dev/null; then ng "fetch の refspec が明示されていない: $v"; else ok "git fetch は明示した refspec だけ: $v"; fi
    # 禁止の操作を「する」と読める形で書いていない（--squash などは「使わない」文脈でだけ出る）
    if grep -nE 'gh pr merge[^`]*--(squash|rebase|auto|admin)|git (rebase|reset --hard)|push (-f|--force)' "$f" >/dev/null; then
        ng "禁止の操作を実行する形で書いている: $v"
    else
        ok "禁止の操作を実行する形で書いていない: $v"
    fi
done

exit "$fail"
