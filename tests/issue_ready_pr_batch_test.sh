#!/usr/bin/env bash
# issue-ready / pr-batch の補助スクリプト（結果 JSON・進み具合コメント）の回帰テスト。
# フレームワークは使わず bash だけで完結させる。
#
#   ./tests/issue_ready_pr_batch_test.sh
#
# 守るもの:
#   1. issue-ready の結果 JSON が Nefos Base との契約どおりであること
#      （最後の 1 行・キーの順・category（ready / not_ready / maybe_done / needs_verify）と ready の対応・
#      true / false の旧い呼び方・reasons の上限 200 字 / 10 件・ready と reasons の矛盾を出さない）。
#   2. pr-batch の進み具合のコメントが契約どおりの 1 行になり、不正な step / batch / attempt を出さないこと。
#   3. .claude と .codex の補助スクリプトと SKILL.md の本文（frontmatter を除く）が一致していること。
#   4. omp/skills の issue-ready・pr-batch が .claude 版と中身まで同じであること
#      （omp 19.5.1 は ~/.claude/skills を読まず、omp/skills だけがスキルとして見つかる）。
#   5. pr-batch の SKILL.md（.claude・.codex・omp）に、テストの skip・無効化・期待値を消さない旨があること。
#   6. pr-batch の SKILL.md（.claude・.codex・omp）に、マージできない PR が残ったら、どの PR もマージせず
#      `判断待ち` で止まり、PR ごとに「組から外してよいか」を聞くこと、答えが全部「外してよい」のときだけ
#      外した PR を除いた同じ引数で新しく 1 回走らせること、が同じ文面で書かれていること。
#   7. merge-sweep（.claude・.codex・omp）が 3 か所で同期し（3・4 と同じ検査）、元の PR に書かない・
#      統合 PR をマージしない・Fixes / Closes を書かない・テストを消さない、が同じ文面で書かれていること。
#   8. merge-sweep の SKILL.md にある、進み具合・最終報告のコメントの例が、説明どおり（マーカーが 1 行目・
#      JSON コードブロック 1 つ・キーの順・stage と status の固定の値・型・各項目の説明の表）であること。
#   9. merge-sweep が、PR の元のベース（baseRefName）が統合 PR のベース <base> と違うだけでは組から外さず、
#      PR 自身のベースとの差分でレビューすること（3 か所の文面）。あわせて、その手順（<base> から切ったまとめの
#      ブランチへ `git merge --signoff --no-ff` で取り込み、レビュー用の差分は origin/<baseRefName>...<head>）が
#      実際の git で成り立つこと（ベースが違う PR の変更だけが差分に出て、取り込みもできる）。
#  10. issue-ready の SKILL.md（.claude・.codex・omp）に、区分を先に確かめる段・needs_verify を優先すること・
#      具体的な証拠があるときだけ選ぶこと・category を省いてよいこと、が同じ文面で書かれていること。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
EMIT="$DOTFILES_DIR/.claude/skills/issue-ready/scripts/emit-result.sh"
PROGRESS="$DOTFILES_DIR/.claude/skills/pr-batch/scripts/progress-comment.sh"

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

# check <説明> <期待する値> <実際の値>
check() {
    if [[ "$2" == "$3" ]]; then ok "$1"; else ng "$1 (期待: $2 / 実際: $3)"; fi
}

# fails <説明> <コマンド...> : 終了コードが 0 以外で、標準出力に何も出さないこと
fails() {
    local desc="$1" out rc
    shift
    out="$("$@" 2>/dev/null)"
    rc=$?
    if [[ "$rc" -ne 0 && -z "$out" ]]; then ok "$desc"; else ng "$desc (rc=$rc out=$out)"; fi
}

# --- 1. issue-ready: emit-result.sh ---------------------------------------------------------

out="$("$EMIT" 139 true)"
check "レディ: reasons は空の配列" '[]' "$(jq -c '.issue_ready.reasons' <<<"$out")"
check "レディ: ready=true・number=139" 'true 139' "$(jq -r '.issue_ready | "\(.ready) \(.number)"' <<<"$out")"
check "レディ: true は category=ready（旧い呼び方）" 'ready' "$(jq -r '.issue_ready.category' <<<"$out")"
check "出力は 1 行" '1' "$(printf '%s\n' "$out" | wc -l | tr -d ' ')"
check "トップのキーは issue_ready だけ" '["issue_ready"]' "$(jq -c 'keys' <<<"$out")"
check "issue_ready のキーは number → ready → category → reasons → checked_at の順" '["number","ready","category","reasons","checked_at"]' "$(jq -c '.issue_ready | keys_unsorted' <<<"$out")"
if [[ "$(jq -r '.issue_ready.checked_at' <<<"$out")" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]; then
    ok "checked_at は UTC の ISO 8601（Z 付き）"
else
    ng "checked_at の形が違う: $(jq -r '.issue_ready.checked_at' <<<"$out")"
fi

reason='再現手順に、ログインの方法（OAuth かパスワードか）が書かれていない'
out="$("$EMIT" 139 false "$reason")"
check "レディでない: reasons に理由がそのまま入る（日本語を \\u にしない）" "$reason" "$(jq -r '.issue_ready.reasons[0]' <<<"$out")"
check "レディでない: ready=false" 'false' "$(jq -r '.issue_ready.ready' <<<"$out")"
check "レディでない: false は category=not_ready（旧い呼び方）" 'not_ready' "$(jq -r '.issue_ready.category' <<<"$out")"
if [[ "$out" == *"$reason"* ]]; then ok "日本語は生のまま出力される"; else ng "日本語が escape されている: $out"; fi

# 区分（category）。ready は ready のときだけ true。maybe_done・needs_verify は false で、理由（根拠）が要る
out="$("$EMIT" 139 ready)"
check "category=ready: ready=true・理由は空" 'true ready []' "$(jq -r '.issue_ready | "\(.ready) \(.category) \(.reasons | tojson)"' <<<"$out")"
out="$("$EMIT" 139 not_ready "$reason")"
check "category=not_ready: ready=false" 'false not_ready' "$(jq -r '.issue_ready | "\(.ready) \(.category)"' <<<"$out")"
for cat in maybe_done needs_verify; do
    out="$("$EMIT" 140 "$cat" "PR #142（マージ済み）が受け入れ条件を実装している")"
    check "category=$cat: ready=false・category・根拠が入る" "false $cat PR #142（マージ済み）が受け入れ条件を実装している" \
        "$(jq -r '.issue_ready | "\(.ready) \(.category) \(.reasons[0])"' <<<"$out")"
    check "category=$cat: キーは number → ready → category → reasons → checked_at の順" '["number","ready","category","reasons","checked_at"]' \
        "$(jq -c '.issue_ready | keys_unsorted' <<<"$out")"
    check "category=$cat: 出力は 1 行" '1' "$(printf '%s\n' "$out" | wc -l | tr -d ' ')"
    fails "category=$cat に理由が無いと失敗する（矛盾）" "$EMIT" 140 "$cat"
done
fails "category=ready に理由を付けると失敗する（矛盾）" "$EMIT" 1 ready "理由"
fails "category=not_ready に理由が無いと失敗する（矛盾）" "$EMIT" 1 not_ready
fails "未知の category は失敗する" "$EMIT" 1 unknown "理由"

long="$(printf 'あ%.0s' $(seq 1 250))"
out="$("$EMIT" 1 false "$long")"
check "1 件 200 字を超える理由は 200 字で切る" '200' "$(jq -r '.issue_ready.reasons[0] | length' <<<"$out")"

many=()
for i in $(seq 1 12); do many+=("理由$i"); done
out="$("$EMIT" 1 false "${many[@]}")"
check "理由は 10 件まで" '10' "$(jq -r '.issue_ready.reasons | length' <<<"$out")"
check "11 件目以降を切り捨てる（先頭 10 件が残る）" '理由1 理由10' "$(jq -r '.issue_ready.reasons | "\(.[0]) \(.[9])"' <<<"$out")"

out="$("$EMIT" 1 false $'改行を含む\n理由')"
check "理由の改行は空白 1 つにして 1 行に収める" '1' "$(printf '%s\n' "$out" | wc -l | tr -d ' ')"

out="$("$EMIT" 1 false "  前後に空白  ")"
check "理由の前後の空白は落とす" '前後に空白' "$(jq -r '.issue_ready.reasons[0]' <<<"$out")"
out="$("$EMIT" 1 false "$(printf 'あ%.0s' $(seq 1 199)) 末尾")"
check "200 字で切って末尾に空白が残らない" '199' "$(jq -r '.issue_ready.reasons[0] | length' <<<"$out")"

fails "ready=true に理由を付けると失敗する（矛盾）" "$EMIT" 1 true "理由"
fails "ready=false に理由が無いと失敗する（矛盾）" "$EMIT" 1 false
fails "第 2 引数が true / false / 区分以外だと失敗する" "$EMIT" 1 yes
fails "number が数字でないと失敗する" "$EMIT" abc true
fails "number が 0 だと失敗する" "$EMIT" 0 true
fails "空の理由は失敗する" "$EMIT" 1 false "  "
fails "引数が足りないと失敗する" "$EMIT" 1

# --- 2. pr-batch: progress-comment.sh -------------------------------------------------------

batch='pr-batch/20261210-1002'
check "進み具合のコメントは契約の 1 行どおり" \
    '<!-- nefos-base:pr-batch {"batch": "pr-batch/20261210-1002", "step": "ci", "attempt": 1} -->' \
    "$("$PROGRESS" "$batch" ci 1)"

for step in ai_review fix conflict gather ci ci_fix merge 'done' stopped; do
    line="$("$PROGRESS" "$batch" "$step" 0 2>/dev/null)"
    check "step=$step のコメントは JSON として読め、step が一致する" "$step" "$(sed -e 's/^<!-- nefos-base:pr-batch //' -e 's/ -->$//' <<<"$line" | jq -r '.step')"
done

check "秒まで付いた batch も受け付ける" 'pr-batch/20261210-100230' \
    "$("$PROGRESS" pr-batch/20261210-100230 gather 2 | sed -e 's/^<!-- nefos-base:pr-batch //' -e 's/ -->$//' | jq -r '.batch')"
check "attempt は数値で出る（文字列にしない）" 'number' \
    "$("$PROGRESS" "$batch" stopped 3 | sed -e 's/^<!-- nefos-base:pr-batch //' -e 's/ -->$//' | jq -r '.attempt | type')"

fails "未知の step は失敗する" "$PROGRESS" "$batch" review 1
fails "batch が pr-batch/<日時> の形でないと失敗する" "$PROGRESS" 'main' ci 1
fails "batch に JSON を壊す文字があると失敗する" "$PROGRESS" 'pr-batch/20261210-1002", "x": "' ci 1
fails "batch の時刻が 5 桁だと失敗する" "$PROGRESS" pr-batch/20261210-10023 ci 1
fails "attempt が整数でないと失敗する" "$PROGRESS" "$batch" ci one
fails "attempt が負だと失敗する" "$PROGRESS" "$batch" ci -1
fails "引数が足りないと失敗する" "$PROGRESS" "$batch" ci

# --- 3. .claude と .codex の同期 ------------------------------------------------------------

# frontmatter（先頭の --- から次の --- まで）を除いた本文
body() { awk 'NR == 1 && $0 == "---" { fm = 1; next } fm && $0 == "---" { fm = 0; next } !fm' "$1"; }

for skill in issue-ready pr-batch merge-sweep; do
    for f in "$DOTFILES_DIR/.claude/skills/$skill/scripts/"*.sh; do
        if [[ ! -e "$f" ]]; then
            ng "scripts/*.sh が見つからない: $skill"
            continue
        fi
        name="$(basename "$f")"
        if cmp -s "$f" "$DOTFILES_DIR/.codex/skills/$skill/scripts/$name"; then
            ok "claude/codex 一致: $skill/scripts/$name"
        else
            ng "claude/codex が不一致: $skill/scripts/$name"
        fi
        if [[ -x "$DOTFILES_DIR/.codex/skills/$skill/scripts/$name" ]]; then
            ok "codex 側も実行できる: $skill/scripts/$name"
        else
            ng "codex 側に実行権限が無い: $skill/scripts/$name"
        fi
    done
    for key in name description; do
        if [[ "$(grep -m1 "^$key:" "$DOTFILES_DIR/.claude/skills/$skill/SKILL.md")" == "$(grep -m1 "^$key:" "$DOTFILES_DIR/.codex/skills/$skill/SKILL.md")" ]]; then
            ok "claude/codex の frontmatter の $key が一致: $skill"
        else
            ng "claude/codex の frontmatter の $key が不一致: $skill"
        fi
    done
    if [[ "$(body "$DOTFILES_DIR/.claude/skills/$skill/SKILL.md")" == "$(body "$DOTFILES_DIR/.codex/skills/$skill/SKILL.md")" ]]; then
        ok "claude/codex の SKILL.md の本文が一致: $skill"
    else
        ng "claude/codex の SKILL.md の本文が不一致: $skill"
    fi
done

# --- 4. .claude と omp/skills の同期 --------------------------------------------------------

for skill in issue-ready pr-batch merge-sweep; do
    if diff -r "$DOTFILES_DIR/.claude/skills/$skill" "$DOTFILES_DIR/omp/skills/$skill" >/dev/null; then
        ok "claude/omp 一致: $skill"
    else
        ng "claude/omp が不一致: $skill"
    fi
    for f in "$DOTFILES_DIR/omp/skills/$skill/scripts/"*.sh; do
        if [[ ! -e "$f" ]]; then
            ng "scripts/*.sh が見つからない: $skill"
            continue
        fi
        if [[ -x "$f" ]]; then
            ok "omp 側も実行できる: $skill/scripts/$(basename "$f")"
        else
            ng "omp 側に実行権限が無い: $skill/scripts/$(basename "$f")"
        fi
    done
done

# --- 5. pr-batch のテスト保護の文 -----------------------------------------------------------

for v in .claude/skills .codex/skills omp/skills; do
    if grep -qF 'テストの skip・無効化・期待値を消すこともしない' "$DOTFILES_DIR/$v/pr-batch/SKILL.md"; then
        ok "pr-batch にテスト保護の文がある: $v"
    else
        ng "pr-batch にテスト保護の文が無い: $v"
    fi
done

# --- 6. pr-batch: マージできない PR が残ったら、どの PR もマージせず止めて「外してよいか」を聞く ----

for v in .claude/skills .codex/skills omp/skills; do
    f="$DOTFILES_DIR/$v/pr-batch/SKILL.md"
    for phrase in \
        'マージできない PR が 1 つでもあれば、**どの PR もマージせず、ほかを進めずに止める**' \
        '「#<pr> を組から外してよいか」' \
        'マージできない PR の**全部**に答えが出てから、1 回だけ決める' \
        '外した PR を除いた**同じ引数**' \
        '外した PR は開いたままにし、何もしない' \
        '「外さない」が 1 つでもあれば、出し直さず、止まったままにする' \
        '直しきれずに、指摘やコンフリクトが残ってマージできない理由が残った PR' \
        'この PR の内容はすでにベースへ入っているので、外した PR を除いた同じ引数で新しく走らせても外せない'; do
        if grep -qF -- "$phrase" "$f"; then
            ok "pr-batch に「${phrase}」がある: $v"
        else
            ng "pr-batch に「${phrase}」が無い: $v"
        fi
    done
done

# --- 7. merge-sweep: 元の PR に書かず、統合 PR をマージせず、テストを消さない ------------------------

for v in .claude/skills .codex/skills omp/skills; do
    f="$DOTFILES_DIR/$v/merge-sweep/SKILL.md"
    for phrase in \
        'git merge --signoff --no-ff' \
        'git push origin HEAD:refs/heads/<branch>' \
        '**元の PR のブランチには push しない・書き換えない。**' \
        '元の PR へのコメント・レビューへの返信・スレッドの resolve・close もしない' \
        '**統合 PR をマージしない。**' \
        '**`Fixes` / `Closes` / `Resolves` は書かない**' \
        '**全部の PR が外れたら、worktree もブランチも PR も作らず、状態 `判断待ち` で止める**' \
        'テストの skip・無効化・期待値を消すこともしない' \
        'CI・ジョブの再実行をしない' \
        '統合 PR のマージ後に、呼び出し元（Base）が元の PR を閉じる。このスキルは close しない' \
        '<!-- nefos-base:merge-sweep:progress -->' \
        '<!-- nefos-base:merge-sweep:result -->' \
        '1 件だけ。段階が変わるたびに**同じコメントを書き換える**' \
        '<scripts>/progress.sh' \
        '<scripts>/open-pr.sh' \
        '<scripts>/finish.sh' \
        'どの終わり方でも（成功・失敗・判断待ち・全部外れた）、最終報告の前に必ず `<scripts>/finish.sh` を実行する'; do
        if grep -qF -- "$phrase" "$f"; then
            ok "merge-sweep に「${phrase}」がある: $v"
        else
            ng "merge-sweep に「${phrase}」が無い: $v"
        fi
    done
    # 統合 PR をドラフトで作る・進み具合を書き換える・ドラフトを外す処理は、補助スクリプトが持つ（動きは merge_sweep_scripts_test.sh で確かめる）
    for pair in 'gh api -X PATCH:progress.sh' 'gh pr create -R "$repo" --draft:open-pr.sh' 'gh pr ready:finish.sh'; do
        phrase="${pair%%:*}"
        script="${pair##*:}"
        if grep -qF -- "$phrase" "$DOTFILES_DIR/$v/merge-sweep/scripts/$script"; then
            ok "merge-sweep/scripts/${script} に「${phrase}」がある: $v"
        else
            ng "merge-sweep/scripts/${script} に「${phrase}」が無い: $v"
        fi
    done
done

# --- 9. merge-sweep: ベースが違う PR を、ベースの違いだけで外さない --------------------------------

for v in .claude/skills .codex/skills omp/skills; do
    f="$DOTFILES_DIR/$v/merge-sweep/SKILL.md"
    # 外す条件の一覧（手順 0）に、ベース不一致が残っていないこと
    if grep -qF -- '- PR のベース（`baseRefName`）が `<base>` と一致しない' "$f"; then
        ng "merge-sweep が、ベースが違う PR を組から外す条件を持っている: $v"
    else
        ok "merge-sweep は、ベースの違いだけでは組から外さない（外す条件に無い）: $v"
    fi
    for phrase in \
        '`baseRefName`）が `<base>` と違っていても、それだけでは組から外さない' \
        'git diff origin/<baseRefName>...<head>' \
        'git diff origin/<base>...<head>' \
        'git log --oneline origin/<base>..<head>' \
        '`mergeable` は PR 自身のベースに対する値'; do
        if grep -qF -- "$phrase" "$f"; then
            ok "merge-sweep に「${phrase}」がある: $v"
        else
            ng "merge-sweep に「${phrase}」が無い: $v"
        fi
    done
    # ほかの外す条件は変えない
    for phrase in \
        '- `state` が `OPEN` でない、ドラフト' \
        '- 手順 1 のレビューで、入れると危ないと判断した' \
        '- 手順 1 で、両方の意図を残せないコンフリクトに当たった'; do
        if grep -qF -- "$phrase" "$f"; then
            ok "merge-sweep の外す条件「${phrase}」が残っている: $v"
        else
            ng "merge-sweep の外す条件「${phrase}」が無い: $v"
        fi
    done
done

# 実際の git で、手順（まとめのブランチへ --signoff --no-ff で取り込む・レビュー用の差分は PR 自身のベースから）が成り立つ
tmp="$(mktemp -d)"
gitcfg="$tmp/gitconfig"
printf '[user]\n\tname = test\n\temail = test@example.com\n' > "$gitcfg"
g() { GIT_CONFIG_GLOBAL="$gitcfg" GIT_CONFIG_SYSTEM=/dev/null git -C "$tmp/repo" "$@"; }
mkdir "$tmp/repo"
g init -q -b main
echo base > "$tmp/repo/a.txt"
g add a.txt; g commit -q -m "feat: base"
g checkout -q -b feature-a                       # PR A のブランチ（ベースは main）
echo a > "$tmp/repo/a-only.txt"
g add a-only.txt; g commit -q -m "feat: a"
g checkout -q -b feature-b                       # PR B のブランチ（ベースは feature-a。<base> の main と違う）
echo b > "$tmp/repo/b-only.txt"
g add b-only.txt; g commit -q -m "feat: b"
head_b="$(g rev-parse HEAD)"
g checkout -q main
g checkout -q -b merge-sweep/test                # まとめのブランチ（<base> = main から切る）

check "ベースが違う PR のレビュー用の差分は、その PR の変更だけ（origin/<baseRefName>...<head>）" \
    'b-only.txt' "$(g diff --name-only "feature-a...$head_b" | tr '\n' ' ' | sed 's/ $//')"
check "まとめのブランチへ入る実際の差分（origin/<base>...<head>）には、ベース側の別の変更も入る" \
    'a-only.txt b-only.txt' "$(g diff --name-only "main...$head_b" | tr '\n' ' ' | sed 's/ $//')"
check "<base> からの log で、一緒に入る別の変更が分かる" \
    'feat: b feat: a' "$(g log --format=%s "main..$head_b" | tr '\n' ' ' | sed 's/ $//')"
if g merge --signoff --no-ff -q -m "Merge #2: b" "$head_b" >/dev/null 2>&1; then
    ok "ベースが違う PR を、<base> から切ったまとめのブランチへ --signoff --no-ff で取り込める"
else
    ng "ベースが違う PR を取り込めない"
fi
check "取り込みはマージコミット（親が 2 つ）で、Signed-off-by が付く" \
    '2 1' "$(g rev-list --parents -n 1 HEAD | awk '{print NF-1}') $(g log -1 --format=%B | grep -c '^Signed-off-by: ')"
rm -rf "$tmp"

# pr-batch の中身は変えない（merge-sweep は別のスキル）。merge-sweep が pr-batch の「ベースへ直接マージ」を持ち込まない。
for v in .claude/skills .codex/skills omp/skills; do
    if grep -qF 'git push origin HEAD:refs/heads/<base>' "$DOTFILES_DIR/$v/merge-sweep/SKILL.md"; then
        ng "merge-sweep がベースへ直接 push している: $v"
    else
        ok "merge-sweep はベースへ直接 push しない: $v"
    fi
done

# --- 8. merge-sweep: 進み具合・最終報告のコメントの例が説明どおり ---------------------------------

MS="$DOTFILES_DIR/.claude/skills/merge-sweep/SKILL.md"
PROGRESS_MARKER='<!-- nefos-base:merge-sweep:progress -->'
RESULT_MARKER='<!-- nefos-base:merge-sweep:result -->'

# example_json <マーカー> : 4 つのバッククォートの例の、1 行目がマーカーのものから JSON コードブロックの中身を出す
example_json() {
    awk -v m="$1" '
        $0 == "````markdown" { inb = 1; first = 1; ok = 0; next }
        inb && $0 == "````" { inb = 0; next }
        inb && first { ok = ($0 == m); first = 0; if (ok) { want = 1 } next }
        inb && ok && want && $0 == "```json" { j = 1; want = 0; next }
        inb && ok && j && $0 == "```" { j = 0; done = 1; next }
        inb && ok && j { print }
    ' "$MS"
}

# example_after_json <マーカー> : JSON コードブロックの下の行（進み具合の人向けの 1 行）
example_after_json() {
    awk -v m="$1" '
        $0 == "````markdown" { inb = 1; first = 1; ok = 0; seen = 0; next }
        inb && $0 == "````" { inb = 0; next }
        inb && first { ok = ($0 == m); first = 0; next }
        inb && ok && $0 == "```json" { j = 1; next }
        inb && ok && j && $0 == "```" { j = 0; seen = 1; next }
        inb && ok && seen { print }
    ' "$MS"
}

# 説明の表（| `key` | …）に、キーが 1 行ずつある
table_has_key() { grep -qF -- "| \`$1\` |" "$MS"; }

progress="$(example_json "$PROGRESS_MARKER")"
result="$(example_json "$RESULT_MARKER")"

if jq -e . >/dev/null 2>&1 <<<"$progress"; then ok "進み具合の例は JSON として読める"; else ng "進み具合の例が JSON として読めない"; fi
if jq -e . >/dev/null 2>&1 <<<"$result"; then ok "最終報告の例は JSON として読める"; else ng "最終報告の例が JSON として読めない"; fi

check "進み具合の例のキーは version → stage → current_pr → included → excluded → pending → ci_fix_count → updated_at の順" \
    '["version","stage","current_pr","included","excluded","pending","ci_fix_count","updated_at"]' \
    "$(jq -c 'keys_unsorted' <<<"$progress" 2>/dev/null)"
check "最終報告の例のキーは version → status → base → branch → integration_pr → head_sha → ci → included → excluded → close_candidates → untested → decision_needed の順" \
    '["version","status","base","branch","integration_pr","head_sha","ci","included","excluded","close_candidates","untested","decision_needed"]' \
    "$(jq -c 'keys_unsorted' <<<"$result" 2>/dev/null)"

# 説明の表に、例の全部のキーがある
for key in $(jq -r 'keys_unsorted[]' <<<"$progress" 2>/dev/null) $(jq -r 'keys_unsorted[]' <<<"$result" 2>/dev/null); do
    if table_has_key "$key"; then ok "説明の表にキー「${key}」がある"; else ng "説明の表にキー「${key}」が無い"; fi
done

# stage の表は、決められた 10 個だけで、例の stage はその 1 つ
expected_stages='reviewing merging resolving-conflict fixing local-checks ci-waiting ci-fixing ready needs-decision failed'
actual_stages="$(awk '$0 == "| stage | 段階 |" { t = 1; getline; next } t && !/^\|/ { t = 0 } t { s = $0; sub(/^\| `/, "", s); sub(/` \|.*$/, "", s); printf "%s ", s }' "$MS" | sed 's/ $//')"
check "stage の表は固定の 10 個（順も同じ）" "$expected_stages" "$actual_stages"
if [[ " $expected_stages " == *" $(jq -r '.stage' <<<"$progress" 2>/dev/null) "* ]]; then ok "進み具合の例の stage は固定の値"; else ng "進み具合の例の stage が固定の値でない"; fi

check "進み具合の例: version は数の 1" 'number 1' "$(jq -r '"\(.version | type) \(.version)"' <<<"$progress" 2>/dev/null)"
check "進み具合の例: current_pr は数か null" 'true' "$(jq -r '.current_pr | (type == "number" or . == null)' <<<"$progress" 2>/dev/null)"
check "進み具合の例: included・pending は数の配列" 'true' \
    "$(jq -r '[.included, .pending] | all(type == "array" and all(type == "number"))' <<<"$progress" 2>/dev/null)"
check "進み具合の例: excluded は {pr, reason} の配列" 'true' \
    "$(jq -r '.excluded | type == "array" and all(keys_unsorted == ["pr","reason"] and (.pr | type == "number") and (.reason | type == "string"))' <<<"$progress" 2>/dev/null)"
check "進み具合の例: ci_fix_count は 0 以上の整数" 'true' "$(jq -r '.ci_fix_count | type == "number" and . >= 0 and . == floor' <<<"$progress" 2>/dev/null)"
if [[ "$(jq -r '.updated_at' <<<"$progress" 2>/dev/null)" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]; then
    ok "進み具合の例: updated_at は UTC の ISO 8601（Z 付き）"
else
    ng "進み具合の例: updated_at の形が違う"
fi
if [[ -n "$(example_after_json "$PROGRESS_MARKER")" ]]; then ok "進み具合の例は、JSON の下に人向けの 1 行がある"; else ng "進み具合の例に、JSON の下の人向けの 1 行が無い"; fi
check "最終報告の例には、JSON の下に何も付かない" '' "$(example_after_json "$RESULT_MARKER")"

check "最終報告の例: version は数の 1" 'number 1' "$(jq -r '"\(.version | type) \(.version)"' <<<"$result" 2>/dev/null)"
check "最終報告の例: status は ready・needs-decision・failed・no-pr のどれか" 'true' \
    "$(jq -r '.status | IN("ready","needs-decision","failed","no-pr")' <<<"$result" 2>/dev/null)"
check "最終報告の例: ci は success・failure・pending・none のどれか" 'true' \
    "$(jq -r '.ci | IN("success","failure","pending","none")' <<<"$result" 2>/dev/null)"
check "最終報告の例: head_sha はフル SHA（40 桁）か null" 'true' \
    "$(jq -r '.head_sha | (. == null or test("^[0-9a-f]{40}$"))' <<<"$result" 2>/dev/null)"
check "最終報告の例: integration_pr は数か null" 'true' "$(jq -r '.integration_pr | (type == "number" or . == null)' <<<"$result" 2>/dev/null)"
check "最終報告の例: close_candidates は included と同じ" 'true' "$(jq -r '.close_candidates == .included' <<<"$result" 2>/dev/null)"
check "最終報告の例: untested は文字列の配列" 'true' "$(jq -r '.untested | type == "array" and all(type == "string")' <<<"$result" 2>/dev/null)"
check "最終報告の例: decision_needed は文字列か null" 'true' "$(jq -r '.decision_needed | (type == "string" or . == null)' <<<"$result" 2>/dev/null)"
check "最終報告の例: excluded は {pr, reason} の配列" 'true' \
    "$(jq -r '.excluded | type == "array" and all(keys_unsorted == ["pr","reason"] and (.pr | type == "number") and (.reason | type == "string"))' <<<"$result" 2>/dev/null)"

# 説明の表に、status の 4 つの値と stage の説明がある
for v in ready needs-decision failed no-pr; do
    if grep -qF -- "| \`$v\` | \`" "$MS"; then ok "status の表に「${v}」がある"; else ng "status の表に「${v}」が無い"; fi
done

# --- 10. issue-ready: 区分（maybe_done / needs_verify）を先に確かめる手順 ---------------------------

for v in .claude/skills .codex/skills omp/skills; do
    f="$DOTFILES_DIR/$v/issue-ready/SKILL.md"
    for phrase in \
        '3. **区分を先に確かめる**' \
        '両方に当たるときは `needs_verify` を優先する' \
        '**証拠が具体的なときだけ**選ぶ' \
        '`maybe_done`・`needs_verify` は、レディかどうかの対象外で「レディではない」' \
        '省いてもよい（Nefos Base は、省かれたら `ready` の値から決める。旧い形との互換）' \
        'scripts/emit-result.sh <番号> maybe_done' \
        'scripts/emit-result.sh <番号> needs_verify'; do
        if grep -qF -- "$phrase" "$f"; then
            ok "issue-ready に「${phrase}」がある: $v"
        else
            ng "issue-ready に「${phrase}」が無い: $v"
        fi
    done
done

exit "$fail"
