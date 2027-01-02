#!/usr/bin/env bash
# issue-sweep の git フック失敗時の修正ルールの回帰テスト。フレームワークは使わず bash だけで完結させる。
#
#   ./tests/issue_sweep_hook_repair_test.sh
#
# 守るもの（.claude・.codex・omp/skills と、あれば -en 版を、同じ基準で見る）:
#   1. フックが落ちたら迂回せず原因を直す（pr-flow / pr-batch / merge-sweep と同じ文面）。
#   2. --no-verify を付けない。core.hooksPath を上書きしない。テストを消したり飛ばしたりして通さない。
#   3. 新しい worktree の準備不足（依存パッケージ未インストール、指定ツール版の未使用）なら、
#      確認を取らずに準備して同じ commit / push を再実行する。
#   4. 修正の試行は最大 3 回。止めるのは上限超過か、秘密情報・権限・課金など利用者の対応が要るときだけ。
#   5. サブエージェントへの指示文にも同じルールがある。
#   6. 「フックが落ちたら止めて報告する」「stop and report if hooks fail」と同趣旨の打ち切り指示が無い。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

has() {
    if grep -qF -- "$2" "$DOTFILES_DIR/$1"; then ok "$1: ${2:0:48}"; else ng "$1 に文面が無い: $2"; fi
}
lacks() {
    if grep -qF -- "$2" "$DOTFILES_DIR/$1"; then ng "$1 に残っている: $2"; else ok "$1 に無い: ${2:0:48}"; fi
}

ja_files=(
    omp/skills/issue-sweep/SKILL.md
    .claude/skills/issue-sweep/SKILL.md
    .codex/skills/issue-sweep/SKILL.md
)
en_file=.claude/skills/issue-sweep-en/SKILL.md

for f in "${ja_files[@]}"; do
    has "$f" 'フックが落ちたら迂回せず、原因を直す（直せなければ止める）'
    has "$f" '`--no-verify` を付けない'
    has "$f" '`core.hooksPath` を上書きしない'
    has "$f" 'テストを消したり飛ばしたりして通さない'
    has "$f" 'pre-commit / pre-push'
    has "$f" 'GOTOOLCHAIN=go1.26.12'
    has "$f" '確認を取らずに準備して同じ commit / push を再実行する'
    has "$f" '修正の試行は最大 3 回'
    has "$f" '秘密情報・権限・課金'
    lacks "$f" 'フックが落ちたら止めて報告する'
    lacks "$f" 'フックが落ちたら飛ばさず止めて報告する'
    lacks "$f" 'stop and report if hooks fail'
done

has "$en_file" 'If a hook fails, do not bypass it; fix the cause (stop only if it cannot be fixed)'
has "$en_file" 'Do not pass `--no-verify`'
has "$en_file" 'Do not override `core.hooksPath`'
has "$en_file" 'Do not delete or skip tests to make them pass'
has "$en_file" 'pre-commit / pre-push'
has "$en_file" 'GOTOOLCHAIN=go1.26.12'
has "$en_file" 'prepare without asking and re-run the same commit / push'
has "$en_file" 'Hook-failure repair attempts are at most 3'
has "$en_file" 'secrets, permissions, billing'
lacks "$en_file" 'stop and report if hooks fail'
lacks "$en_file" 'フックが落ちたら止めて報告する'

# サブエージェント指示文（実装プロンプトと CI fix プロンプト）にも同じルールを載せる。
# ファイル全体に 1 回あるだけでは足りない。実装と CI fix の両方に、迂回禁止・準備不足の再実行・上限 3 回があること。
count_at_least() {
    local n
    n="$(grep -cF -- "$2" "$DOTFILES_DIR/$1" || true)"
    if [[ "$n" -ge "$3" ]]; then ok "$1: ${2:0:40} x${n}"; else ng "$1 の出現が ${n} 回（${3} 回以上必要）: $2"; fi
}
for f in "${ja_files[@]}"; do
    count_at_least "$f" 'フック失敗時は「守ること」に従う' 2
    count_at_least "$f" '`--no-verify` や `core.hooksPath` の上書きで迂回せず' 2
    count_at_least "$f" '確認を取らずに準備して同じ commit / push を再実行する' 3
    count_at_least "$f" '修正の試行は最大 3 回' 3
    count_at_least "$f" 'テストを削除・skip・緩和してフックを通さない' 2
done
count_at_least "$en_file" 'On hook failure, follow "Rules to follow"' 2
count_at_least "$en_file" 'do not bypass it with `--no-verify` or by overriding `core.hooksPath`' 2
count_at_least "$en_file" 'prepare without asking and re-run the same commit / push' 3
count_at_least "$en_file" 'Hook-failure repair attempts are at most 3' 3
count_at_least "$en_file" 'Do not delete, skip, or relax tests to make a hook pass' 2

exit "$fail"
