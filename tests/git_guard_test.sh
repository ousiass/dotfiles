#!/usr/bin/env bash
# .claude/hooks/guard-git.sh（git / gh の事前ガードと閉じキーワード検査）の回帰テスト。
# フレームワークは使わず bash だけで完結させる。
#
#   ./tests/git_guard_test.sh
#
# ガードは stdin の JSON `{"tool_input":{"command":"..."}}` を読み、禁止なら exit 2 と 1 行の理由を返す。
# ブロックすべきコマンドと、誤検知してはいけないコマンド（文字列中の語・ファイル名・ヒアドキュメントなど）の両方を見る。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GUARD="${GIT_GUARD:-$DOTFILES_DIR/.claude/hooks/guard-git.sh}"

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

command -v jq >/dev/null 2>&1 || {
    echo "jq が必要です" >&2
    exit 1
}

tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT

# run_guard <command>: ガードに渡して rc と stderr（err）を残す。
run_guard() {
    err="$(jq -n --arg c "$1" '{tool_input:{command:$c}}' | bash "$GUARD" 2>&1 >/dev/null)"
    rc=$?
}

# block <理由に含まれるはずの語> <command>
block() {
    local want="$1" cmd="$2"
    run_guard "$cmd"
    if [[ "$rc" -eq 2 && "$err" == git-guard:*"$want"* && "$err" != *$'\n'* ]]; then
        ok "block: $cmd"
    else
        ng "block できていない（rc=${rc} err=${err}）: $cmd"
    fi
}

allow() {
    local cmd="$1"
    run_guard "$cmd"
    if [[ "$rc" -eq 0 && -z "$err" ]]; then
        ok "allow: $cmd"
    else
        ng "誤ってブロックした（rc=${rc} err=${err}）: $cmd"
    fi
}

# --- git commit: -s ------------------------------------------------------------------------
block "-s/--signoff" 'git commit -m "feat: x"'
block "-s/--signoff" 'git commit -am "feat: x"'
block "-s/--signoff" 'git commit --allow-empty -m x'
block "-s/--signoff" 'git commit -s --no-signoff -m x'
allow 'git commit -s -m "feat: x"'
allow 'git commit -sm "feat: x"'
allow 'git commit -asm "feat: x"'
allow 'git commit --signoff -m "feat: x"'
allow 'git commit -m "feat: x" -s'
allow 'git -C /tmp/repo commit -s -m "feat: x"'
allow 'git commit -s -m "feat: x" -- a.txt'
allow 'git commit -s --no-signoff --signoff -m x'

# --- git commit: --amend / --no-verify ------------------------------------------------------
block "--amend" 'git commit -s --amend --no-edit'
block "--amend" 'git commit --amend -s -m x'
block "--no-verify" 'git commit -s --no-verify -m x'
block "--no-verify" 'git commit -sn -m x'
block "--no-verify" 'git push --no-verify'
block "--no-verify" 'git merge --signoff --no-verify main'
allow 'git commit -s -m "docs: --no-verify を使わない / git commit --amend も使わない"'
allow 'git commit -s -m "--no-verify"'
allow "git commit -s -m 'rebase and git push -f are banned'"
allow 'git push -n origin main'

# --- git merge -----------------------------------------------------------------------------
block "--signoff" 'git merge origin/main'
block "--signoff" 'git merge --no-ff -m "merge" origin/main'
block "--signoff" 'git merge -s ours origin/main'
block "--signoff" 'git merge --signoff --no-signoff origin/main'
allow 'git merge --signoff origin/main'
allow 'git merge --no-ff --signoff -m "merge main" origin/main'
allow 'git merge -s ours --signoff origin/main'
allow 'git merge --abort'
allow 'git merge --continue'
allow 'git merge --quit'

# --- git push ------------------------------------------------------------------------------
block "force" 'git push -f'
block "force" 'git push --force origin main'
block "force" 'git push -fu origin main'
block "force" 'git push --force-with-lease'
block "force" 'git push --force-with-lease=main origin main'
block "force" 'git push origin +main'
block "force" 'git -C /tmp/repo push origin main --force'
allow 'git push'
allow 'git push -u origin feat/x'
allow 'git push origin feat/force-fix'
allow 'git push origin HEAD:refs/heads/feat/x'
allow 'git push -o ci.skip origin feat/x'
allow 'git push --dry-run origin main'

# --- git rebase / reset --------------------------------------------------------------------
block "rebase" 'git rebase main'
block "rebase" 'git rebase -i HEAD~3'
block "rebase" 'git rebase --continue'
block "rebase" 'git -C /tmp/repo rebase origin/main'
block "reset --hard" 'git reset --hard'
block "reset --hard" 'git reset --hard origin/main'
block "reset --hard" 'git reset HEAD~1 --hard'
allow 'git reset --soft HEAD~1'
allow 'git reset HEAD file.txt'
allow 'git reset -- --hard'
allow 'git checkout -b feat/rebase-guard'
allow 'git add rebase.txt reset-tools.sh'
allow 'git log --grep rebase'
allow 'git diff main..feat/rebase'
allow 'git status'

# --- core.hooksPath ------------------------------------------------------------------------
block "core.hooksPath" 'git -c core.hooksPath=/dev/null commit -s -m x'
block "core.hooksPath" 'git -c core.hookspath=/x push'
block "core.hooksPath" 'git --config-env=core.hooksPath=HP status'
allow 'git -c user.name=x commit -s -m y'
allow 'git config --local user.name x'

# --- gh pr merge ---------------------------------------------------------------------------
block "--squash" 'gh pr merge 12 --squash'
block "gh pr merge -s" 'gh pr merge 12 -s'
block "--rebase" 'gh pr merge 12 --rebase'
block "gh pr merge -r" 'gh pr merge 12 -dr'
block "--squash=true" 'gh pr merge 12 --squash=true'
block "--admin=true" 'gh pr merge 12 --admin=true --merge'
block "--admin" 'gh pr merge 12 --merge --admin'
block "--auto" 'gh pr merge 12 --auto --merge'
block "--squash" 'gh pr merge --repo o/r --squash 12'
allow 'gh pr merge 12 --merge'
allow 'gh pr merge 12 --merge --match-head-commit abc123'
allow 'gh pr merge 12 -m -d'
allow 'gh pr merge 12 --merge --body "squash is banned"'
allow 'gh pr view 12 --json state'
allow 'gh pr create --title t --body "Refs #3"'

# --- 連結・入れ子 --------------------------------------------------------------------------
block "force" 'git fetch && git push -f origin main'
block "rebase" 'git add -A; git rebase main'
block "--squash" 'echo ok | gh pr merge 3 --squash'
block "rebase" 'false || git rebase main'
block "-s/--signoff" 'cd /tmp && git commit -m x'
block "rebase" $'git status\ngit rebase main'
block "force" 'git push origin a & git push -f origin b'
block "rebase" '(cd /tmp && git rebase main)'
block "rebase" '{ git rebase main; }'
block "force" 'bash -c "git push -f"'
block "force" "sh -lc 'git push --force origin main'"
block "rebase" 'eval "git rebase main"'
block "rebase" 'echo $(git rebase main)'
block "rebase" 'echo `git rebase main`'
block "rebase" 'FOO=1 git rebase main'
block "rebase" '/usr/bin/git rebase main'
block "rebase" 'sudo git rebase main'
block "rebase" 'time git rebase main'
block "rebase" 'git rebase main 2>&1 | tail'
block "-s/--signoff" 'git commit -m "$(cat <<'"'EOF'"$'\nfeat: x\nEOF\n)"'
allow 'git status && git diff | head'
allow 'git commit -s -m x && git push origin feat/x'
allow 'echo "git push -f"'
allow "echo 'git rebase main' > notes.txt"
allow 'printf "%s\n" "gh pr merge 1 --squash"'
allow 'grep -- --no-verify README.md'
allow 'grep -rn "git reset --hard" docs/'
allow 'cat rebase.md'
allow 'ls; pwd'
allow 'echo $((1 + 2)) && git status'
allow 'echo hi # git push -f'
allow $'cat <<\'EOF\'\ngit rebase main\ngit push -f\nEOF'
allow $'cat > note.md <<EOF\ngit commit --no-verify\nEOF\ngit status'
allow 'make test'
allow 'cd /tmp && ls'
allow ''
allow 'echo hello'

# --- 閉じキーワード ----------------------------------------------------------------------------
for kw in close closes closed fix fixes fixed resolve resolves resolved Close CLOSES Fixes Resolved; do
    block "閉じキーワード" "git commit -s -m \"$kw #12\""
done
block "閉じキーワード" 'git commit -s -m "fix: #19"'
block "閉じキーワード" 'git commit -s -m "Closes #3"'
block "閉じキーワード" 'git commit -s -m "fix:#19"'
block "閉じキーワード" 'git commit -s -m "fixes#4"'
block "閉じキーワード" 'git commit -s -m "feat: x" -m "Resolves #7"'
block "閉じキーワード" 'git commit -s -m "feat: x" -m "closes owner/repo#7"'
block "閉じキーワード" 'git commit -s -m "fixes ousiass/dotfiles#9"'
block "閉じキーワード" 'git commit -s -m "closes https://github.com/o/r/issues/9"'
block "閉じキーワード" 'git commit -s --message="Fixes #1"'
block "閉じキーワード" 'git commit -s --message "Fixes #1"'
block "閉じキーワード" 'git commit -s -m"Fixes #1"'
block "閉じキーワード" 'git commit -sm "Fixes #1"'
block "閉じキーワード" 'git commit -am "Fixes #1" -s'
block "閉じキーワード" $'git commit -s -m "feat: x\n\nCloses #3"'
block "閉じキーワード" 'git commit -s -m "$(cat <<'"'EOF'"$'\nfeat: x\n\nCloses #3\nEOF\n)"'
block "閉じキーワード" 'git commit -s -F - <<'"'EOF'"$'\nfeat: x\n\nFixes #3\nEOF'
block "閉じキーワード" 'git commit -s -F - <<< "fixes #3"'
block "閉じキーワード" 'git merge --signoff -m "Merge: closes #5" origin/main'
printf 'feat: x\n\nResolves #8\n' >"$tmp/msg.txt"
block "閉じキーワード" "git commit -s -F $tmp/msg.txt"
block "閉じキーワード" "git commit -s --file=$tmp/msg.txt"
allow 'git commit -s -m "Refs #3"'
allow 'git commit -s -m "feat: x" -m "Refs #3"'
allow 'git commit -s -m "fix: ログイン時のエラーを修正"'
allow 'git commit -s -m "fix: handle 19 items"'
allow 'git commit -s -m "prefix #3"'
allow 'git commit -s -m "unfixed #3 and disclose #4"'
allow 'git commit -s -m "feat: Fixes を使わない運用 (Refs #3)"'
allow 'git commit -s -m "closes the loop" -m "issue #3"'
allow 'git commit -s -m "$(cat <<'"'EOF'"$'\nfeat: x\n\nRefs #3\nEOF\n)"'
printf 'feat: x\n\nRefs #8\n' >"$tmp/ok.txt"
allow "git commit -s -F $tmp/ok.txt"
allow 'git commit -s -F - <<'"'EOF'"$'\nfeat: x\n\nRefs #3\nEOF'
allow 'gh issue close 3 --comment "fixed in #4"'
allow 'echo "Closes #3"'
allow 'git log --grep "fixes #3"'

# --- ヒアドキュメントの後ろに区切りが続く / パイプで渡す -F / ラッパー / 深いネスト ----------------------
block "閉じキーワード" $'git commit -s -F - <<\'EOF\' && git push\nFixes #3\nEOF'
block "閉じキーワード" $'git commit -s -F - <<\'EOF\'; git status\nFixes #3\nEOF'
allow $'git commit -s -F - <<\'EOF\' && git push\nRefs #3\nEOF'
allow $'git commit -s -F - <<\'EOF\' && git push\nRefs #3\nEOF\ngit status'
block "force" $'git commit -s -F - <<\'EOF\' && git push -f\nRefs #3\nEOF'
block "-F - はヒアドキュメント" 'echo "Fixes #3" | git commit -s -F -'
block "出所を検査できない" 'git commit -s -F <(echo "Fixes #3")'
block "rebase" 'sudo -u root git rebase main'
block "rebase" 'env -u FOO git rebase main'
block "rebase" 'env -C /tmp git rebase main'
block "rebase" 'nice -n 10 git rebase main'
block "force" 'timeout 10 git push -f'
block "rebase" 'bash -o pipefail -c "git rebase main"'
block "rebase" 'xargs git rebase'
block "rebase" 'find . -exec git rebase {} \;'
block "rebase" 'function f { git rebase main; }'
block "rebase" 'g"it" rebase main'
block "ネストが深すぎ" "$(c='git rebase main'; for _ in 1 2 3 4 5 6 7 8 9 10; do c="eval '$c'"; done; printf '%s' "$c")"
block "閉じキーワード" 'git commit -s -m "Closes GH-3"'
allow 'git commit -s -m "closes #3abc"'
allow 'git commit -s -m "fix: Refs #3"'
allow 'timeout 10 make test'
allow 'find . -name "*.sh"'
allow 'xargs echo hi'

# --- 入力の扱い -----------------------------------------------------------------------------
if printf 'not json' | bash "$GUARD" >/dev/null 2>&1; then
    ok "JSON でない入力は止めない"
else
    ng "JSON でない入力で失敗した"
fi
if printf '{"tool_input":{}}' | bash "$GUARD" >/dev/null 2>&1; then
    ok "command が無い入力は止めない"
else
    ng "command が無い入力で失敗した"
fi

# --- omp 拡張が止められない状況では警告する（黙って素通しにしない）-------------------------------------
if command -v bun >/dev/null 2>&1; then
    mkdir -p "$tmp/empty-home"
    cat >"$tmp/ext_warn_test.ts" <<EOF
import gitGuard from "$DOTFILES_DIR/omp/extensions/git-guard.ts";
let handler: ((e: unknown, c: unknown) => unknown) | undefined;
gitGuard({ on: (event: string, fn: (e: unknown, c: unknown) => unknown) => { if (event === "tool_call") handler = fn; } });
const notes: string[] = [];
const result = handler!({ toolName: "bash", input: { command: "git push -f" } }, { ui: { notify: (m: string) => notes.push(m) } });
process.exit(result === undefined && notes.length === 1 && notes[0].startsWith("git-guard:") ? 0 : 1);
EOF
    if HOME="$tmp/empty-home" bun run "$tmp/ext_warn_test.ts" >/dev/null 2>&1; then
        ok "omp 拡張: スクリプトが無いときは素通しにして警告を出す"
    else
        ng "omp 拡張: スクリプトが無いときの警告が出ない"
    fi
fi

# --- 登録 -----------------------------------------------------------------------------------
settings="$DOTFILES_DIR/.claude/settings.json"
if jq -e '.hooks.PreToolUse[] | select(.matcher == "Bash") | .hooks[] | select(.type == "command" and .command == "$HOME/.claude/hooks/guard-git.sh")' "$settings" >/dev/null; then
    ok "settings.json の PreToolUse（Bash）に guard-git.sh が登録されている"
else
    ng "settings.json の PreToolUse（Bash）に guard-git.sh が登録されていない"
fi
if [[ -x "$DOTFILES_DIR/.claude/hooks/guard-git.sh" ]]; then
    ok "guard-git.sh に実行権限がある"
else
    ng "guard-git.sh に実行権限が無い"
fi

# --- omp 拡張（bun がある環境だけ）-------------------------------------------------------------
# omp/extensions/git-guard.ts は $HOME/.claude/hooks/guard-git.sh を呼ぶだけの薄い橋渡し。
# HOME を差し替えて、ブロックの返し方（block + reason）と素通しを見る。
if command -v bun >/dev/null 2>&1; then
    mkdir -p "$tmp/home/.claude/hooks"
    cp "$DOTFILES_DIR/.claude/hooks/guard-git.sh" "$tmp/home/.claude/hooks/guard-git.sh"
    cat >"$tmp/ext_test.ts" <<EOF
import gitGuard from "$DOTFILES_DIR/omp/extensions/git-guard.ts";
let handler: ((e: unknown) => unknown) | undefined;
gitGuard({ on: (event: string, fn: (e: unknown) => unknown) => { if (event === "tool_call") handler = fn; } });
const call = (toolName: string, command: unknown) => handler!({ toolName, input: { command } });
const blocked = call("bash", "git push -f") as { block?: boolean; reason?: string } | undefined;
const checks = [
  blocked?.block === true && String(blocked.reason).startsWith("git-guard:"),
  call("bash", "git push origin feat/x") === undefined,
  call("read", "git push -f") === undefined,
  call("bash", undefined) === undefined,
];
console.log(checks.join(","));
process.exit(checks.every(Boolean) ? 0 : 1);
EOF
    if out="$(HOME="$tmp/home" bun run "$tmp/ext_test.ts" 2>&1)"; then
        ok "omp 拡張: block と素通しの返し方が正しい"
    else
        ng "omp 拡張: 返し方が違う（${out}）"
    fi
else
    echo "SKIP omp 拡張のテスト（bun が無い）"
fi

exit "$fail"
