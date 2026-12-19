#!/usr/bin/env bash
# 実装開始前のベース最新化（origin/<base> 起点の統一、#108）の回帰テスト。フレームワークは使わず bash だけで完結させる。
#
#   ./tests/base_refresh_skills_test.sh
#
# 守るもの（.claude・.codex・omp/skills と、あれば -en 版を、同じ基準で見る）:
#   1. issue-sweep: ラウンドごとの base 最新化を `|| true` で握りつぶさない・ローカルの base を `git pull --ff-only` で
#      進めない。失敗を BASE_REFRESH=failed として扱う。バッチの worktree はフェッチ直後の origin/<base_branch> から切る。
#   2. bug-fix-wt: `git branch --show-current` ではなく --base を受け取り、origin/<base> から worktree を切る。
#   3. impl-wt: `git worktree add` の起点を origin/<base> で明示する。
#   4. 残存 worktree／ブランチを再利用するときに origin/<base> との差分を確認する手順がある。
#   5. pr-flow: 最新のベースの取り込み（git merge --signoff --no-ff … origin/<baseRefName>）と、止める基準がある。
#
# -en 版の references/ は ~/.claude/skills への絶対パスの symlink で、CI には無いので見ない。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

# has <相対パス> <文面> : ファイルにその文面（固定文字列）がある
has() {
    if grep -qF -- "$2" "$DOTFILES_DIR/$1"; then ok "$1: ${2:0:48}"; else ng "$1 に文面が無い: $2"; fi
}
# lacks <相対パス> <文面> : ファイルにその文面（固定文字列）が無い
lacks() {
    if grep -qF -- "$2" "$DOTFILES_DIR/$1"; then ng "$1 に残っている: $2"; else ok "$1 に無い: ${2:0:48}"; fi
}

# --- 1. issue-sweep -----------------------------------------------------------------------------

for f in omp/skills/issue-sweep/SKILL.md .claude/skills/issue-sweep/SKILL.md .claude/skills/issue-sweep-en/SKILL.md .codex/skills/issue-sweep/SKILL.md; do
    lacks "$f" 'git fetch origin "$base_branch" 2>/dev/null || true'
    lacks "$f" 'git pull --ff-only origin "$base_branch"'
    has "$f" 'git fetch origin "+refs/heads/$base_branch:refs/remotes/origin/$base_branch"'
    has "$f" 'BASE_REFRESH=failed'
    has "$f" 'base-refresh-failures'
done
for f in omp/skills/issue-sweep/SKILL.md .claude/skills/issue-sweep/SKILL.md .claude/skills/issue-sweep-en/SKILL.md; do
    has "$f" 'origin/<base_branch>'
    lacks "$f" '-b sweep/issues-<a>[-<b>-<c>] <base_branch>'
    has "$f" 'git merge --signoff --no-ff origin/<base_branch>'
done
f=omp/skills/issue-sweep/SKILL.md
has "$f" 'git worktree add --no-track -b "$branch" "$wt_path" "origin/<base_branch>"'
lacks "$f" 'git worktree add "$wt_path" -b "$branch" <base_branch>'
has "$f" 'log "origin/${base_branch}..HEAD" --oneline'
has omp/skills/issue-sweep/references/abort-and-recovery.md 'git merge --signoff --no-ff origin/<base_branch>'
has .codex/skills/issue-sweep/SKILL.md '/bug-fix-wt #<n> --base <base_branch>'
has .codex/skills/issue-sweep/SKILL.md '/impl-wt #<n> --base <base_branch>'

# --- 2. bug-fix-wt ------------------------------------------------------------------------------

for v in omp/skills .claude/skills .codex/skills; do
    f="$v/bug-fix-wt/SKILL.md"
    has "$f" '`--base <branch>`'
    lacks "$f" '`git branch --show-current` を実行'
    has "$f" '`git worktree add --no-track -b <作業ブランチ> /mnt/nvme/<org>/.wt/<名前> origin/<ベース>`'
    has "$f" '前回の残存 worktree／ブランチを再利用するとき'
    r="$v/bug-fix-wt/references/worktree-setup.md"
    has "$r" 'git worktree add --no-track -b <branch-name> /mnt/nvme/<org>/.wt/<名前> origin/<base>'
    lacks "$r" 'git worktree add <worktree-path> -b <branch-name>'
    has "$r" '前回の残存 worktree／ブランチを再利用するとき'
    has "$r" 'git merge --signoff --no-ff origin/<base>'
done
f=.claude/skills/bug-fix-wt-en/SKILL.md
has "$f" '`--base <branch>`'
lacks "$f" 'Run `git branch --show-current` and display'
has "$f" 'origin/<base>'
has "$f" 'git merge --signoff --no-ff origin/<base>'

# --- 3. impl-wt ---------------------------------------------------------------------------------

for v in omp/skills .claude/skills .codex/skills; do
    f="$v/impl-wt/SKILL.md"
    has "$f" '`--base <branch>`'
    has "$f" '`git worktree add --no-track -b <作業ブランチ> <パス> origin/<ベース>`'
    has "$f" '前回の残存 worktree／ブランチを再利用するとき'
    r="$v/impl-wt/references/worktree-setup.md"
    has "$r" 'git worktree add --no-track -b <branch-name> <worktree-path> origin/<base>'
    lacks "$r" 'git worktree add <worktree-path> -b <branch-name>'
    has "$r" '前回の残存 worktree／ブランチを再利用するとき'
    has "$r" 'git merge --signoff --no-ff origin/<base>'
    b="$v/impl-wt/references/branch-naming.md"
    has "$b" 'git worktree add --no-track -b <ブランチ名> <パス> origin/<base>'
    lacks "$b" 'git worktree add -b <ブランチ名> <パス>`'
done
f=.claude/skills/impl-wt-en/SKILL.md
has "$f" '`--base <branch>`'
has "$f" 'git worktree add --no-track -b <working-branch> <path> origin/<base>'

# --- 4. ja の references が 3 か所で同じ ---------------------------------------------------------

for name in bug-fix-wt/references/worktree-setup.md impl-wt/references/worktree-setup.md impl-wt/references/branch-naming.md; do
    for v in .claude/skills .codex/skills; do
        if [[ "$name" == bug-fix-wt/* ]]; then
            # claude は AskUserQuestion、codex は「ユーザーに確認」と、質問の手段だけが違う
            if diff <(sed -E 's/ ?`(AskUserQuestion|ask)` で聞く/ASK/; s/ユーザーに確認する/ASK/' "$DOTFILES_DIR/omp/skills/$name") \
                <(sed -E 's/ ?`(AskUserQuestion|ask)` で聞く/ASK/; s/ユーザーに確認する/ASK/' "$DOTFILES_DIR/$v/$name") >/dev/null; then
                ok "omp と一致（質問の手段を除く）: $v/$name"
            else
                ng "omp と不一致: $v/$name"
            fi
        elif cmp -s "$DOTFILES_DIR/omp/skills/$name" "$DOTFILES_DIR/$v/$name"; then
            ok "omp と一致: $v/$name"
        else
            ng "omp と不一致: $v/$name"
        fi
    done
done

# --- 5. pr-flow ---------------------------------------------------------------------------------

for v in omp/skills .claude/skills .codex/skills; do
    f="$v/pr-flow/SKILL.md"
    has "$f" 'git merge --signoff --no-ff -m "update: origin/<baseRefName> を取り込む" origin/<baseRefName>'
    has "$f" '#### B. 最新のベースを取り込む'
    has "$f" '| 機械的に解ける |'
    has "$f" '| 止まる（仕様判断・設計判断が要る） |'
    has "$f" 'push していれば、head が `--head` と変わるのでマージしない'
done

exit "$fail"
