#!/usr/bin/env bash
# omp 自身にペインを終了させる指示（/exit など）がスキルに残らないことの回帰テスト。
#
#   ./tests/skill_no_self_exit_test.sh
#
# ペインの終了は swarm-console の pane_close（窓口役）がやる。merge-closeout が omp の
# ペインへ /exit → cd ~ → clear を送っていた不具合の再発を防ぐ。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

# 1. どのスキルにも /exit の指示が無い。
hits="$(grep -rnF '/exit' "$DOTFILES_DIR/omp/skills" "$DOTFILES_DIR/.claude/skills" 2>/dev/null || true)"
if [ -z "$hits" ]; then
    ok "スキルに /exit の指示が無い"
else
    ng "スキルに /exit の指示が残っている"
    printf '%s\n' "$hits"
fi

# 2. merge-closeout は tmux でペインへ何も送らず、終了処理の手順・出力行を持たない。
closeout="$DOTFILES_DIR/.claude/skills/merge-closeout/SKILL.md"
for pat in 'tmux' 'omp 終了' 'omp を終了'; do
    if grep -qF -- "$pat" "$closeout"; then
        ng "merge-closeout に '$pat' が残っている"
    else
        ok "merge-closeout に '$pat' が無い"
    fi
done

# 3. 終了処理は窓口役（pane_close）の仕事だと merge-closeout と CLAUDE.md に書いてある。
for f in "$closeout" "$DOTFILES_DIR/.claude/CLAUDE.md"; do
    if grep -qE 'ペインの終了.*窓口役' "$f"; then
        ok "窓口役が終了すると書いてある: ${f#"$DOTFILES_DIR"/}"
    else
        ng "窓口役が終了すると書いていない: ${f#"$DOTFILES_DIR"/}"
    fi
done

exit "$fail"
