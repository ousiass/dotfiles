#!/usr/bin/env bash
# spinoff（スコープ外の発見）が起票されずに残らないこと（#114）の回帰テスト。
#
#   ./tests/spinoff_issue_test.sh
#
# 守るもの（.claude の日英・.codex・omp）:
#   1. 起票の件数に上限が無く、通算カウンタ（spinoff-count）を使わない。
#   2. ラベルが無いことを理由に起票を中止しない。
#   3. draft は読む前に退避する（並列の agent の二重起票と、処理中の追記の消失を防ぐ）。
#   4. issue-sweep は、前回の draft を退避し、検出の前と terminal の前に draft の残りを確かめる。
set -uo pipefail

# SKILLS_ROOT は、修正前のツリーで落ちることを確かめるときに差し替える。
ROOT="${SKILLS_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }
has() { if grep -qF -- "$2" "$ROOT/$1"; then ok "$1: $2"; else ng "$1 に文面が無い: $2"; fi; }
lacks() { if grep -qF -- "$2" "$ROOT/$1"; then ng "$1 に残っている: $2"; else ok "$1 に無い: $2"; fi; }
line_of() { grep -nF -- "$2" "$ROOT/$1" | head -n1 | cut -d: -f1; }

# --- 1. 上限が無い ---
if hits="$(grep -rn 'spinoff-count' "$ROOT/.claude/skills" "$ROOT/.codex/skills" "$ROOT/omp/skills")"; then
    ng "spinoff-count が残っている"
    printf '%s\n' "$hits"
else
    ok "spinoff-count を使っていない"
fi
for f in .claude/skills/spinoff-issue/SKILL.md omp/skills/spinoff-issue/SKILL.md .codex/skills/spinoff-issue/SKILL.md; do
    lacks "$f" '件数ガード'
    has "$f" '件数の上限は無い'
    # --- 2. ラベル ---
    lacks "$f" 'それ以外の不足ラベルは作成中止'
    has "$f" '無いラベルは起票を止める理由にしない'
done
f=.claude/skills/spinoff-issue-en/SKILL.md
lacks "$f" 'Volume guard'
has "$f" 'There is no cap on the number of issues'
lacks "$f" 'Any other missing label aborts creation'
has "$f" 'A missing label is never a reason to stop filing'

# --- 3. draft の退避（SKILL.md のコマンドを取り出して実行する） ---
for f in .claude/skills/spinoff-issue/SKILL.md .claude/skills/spinoff-issue-en/SKILL.md omp/skills/spinoff-issue/SKILL.md; do
    d="$TMP/$(printf '%s' "$f" | tr '/.' '__')"
    mkdir -p "$d"
    draft="$d/spinoff-draft.jsonl"
    printf '{"title":"a"}\n{"title":"b"}\n' >"$draft"
    grep -E '^(src=|work=|mv "\$src"|drafts=)' "$ROOT/$f" | sed "s|<batch path>|$draft|" >"$d/take.sh"
    printf 'printf "%%s" "$drafts" | jq length\n' >>"$d/take.sh"
    n="$(bash "$d/take.sh" 2>/dev/null)"
    if [ "$n" = 2 ] && [ ! -e "$draft" ]; then ok "$f: 退避してから全件を読む"; else ng "$f: draft を退避していない（読めた件数: ${n:-なし}）"; fi
done
for f in .claude/skills/impl/SKILL.md .claude/skills/impl-wt/SKILL.md omp/skills/impl/SKILL.md omp/skills/impl-wt/SKILL.md; do
    lacks "$f" '完了後に draft を削除する'
done
for f in .claude/skills/impl-en/SKILL.md .claude/skills/impl-wt-en/SKILL.md; do
    lacks "$f" 'then delete the draft.'
done

# --- 4. issue-sweep ---
for f in .claude/skills/issue-sweep/SKILL.md .claude/skills/issue-sweep-en/SKILL.md omp/skills/issue-sweep/SKILL.md; do
    # 前回の draft の退避を取り出して実行する
    d="$TMP/$(printf '%s' "$f" | tr '/.' '__')"
    mkdir -p "$d"
    echo '{"title":"old"}' >"$d/spinoff-draft.jsonl"
    echo '{"title":"crashed"}' >"$d/spinoff-draft.filing-x.jsonl"
    awk '/^ *for f in "\$SWEEP_DIR"\/spinoff-draft/{p=1} p{print} p&&/^ *done/{exit}' "$ROOT/$f" >"$d/stale.sh"
    SWEEP_DIR="$d" bash "$d/stale.sh"
    if [ "$(cat "$d"/spinoff-stale-*.jsonl 2>/dev/null | wc -l | tr -d ' ')" = 2 ] && [ ! -e "$d/spinoff-draft.jsonl" ]; then
        ok "$f: 前回の draft を消さずに退避する"
    else
        ng "$f: 前回の draft を退避していない"
    fi

    # draft の確認が、検出（since=）の前と terminal 化の前の 2 回ある
    checks="$(grep -nF 'echo SPINOFF_DRAFT=remaining' "$ROOT/$f" | cut -d: -f1)"
    first="$(printf '%s\n' "$checks" | sed -n 1p)"
    second="$(printf '%s\n' "$checks" | sed -n 2p)"
    detect="$(line_of "$f" "since=\$(jq -r '.round_started_at'")"
    terminal="$(line_of "$f" '4b. **')"
    if [ -n "$first" ] && [ -n "$second" ] && [ "$first" -lt "$detect" ] && [ "$second" -gt "$detect" ] && [ "$second" -lt "$terminal" ]; then
        ok "$f: 検出の前と terminal の前に draft を確かめる"
    else
        ng "$f: draft の確認の位置が違う（${first:-なし} / 検出 ${detect} / ${second:-なし} / terminal ${terminal}）"
    fi
done

exit "$fail"
