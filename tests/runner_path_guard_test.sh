#!/usr/bin/env bash
# runner-path-guard.sh の回帰テスト。フレームワークは使わず bash だけで完結させる。
#
#   ./tests/runner_path_guard_test.sh
#
# 背景: runner の runsvc.sh は .path があれば PATH を丸ごとそれで上書きする。
# fish ログイン中に config.sh / svc.sh install を実行すると fnm の一時パス
# （fnm_multishells）が .path に記録され、再起動で node が見えなくなった（#36 / #37）。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GUARD="$DOTFILES_DIR/runner-path-guard.sh"
# shellcheck source=../runner-path-guard.sh
. "$GUARD"

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

check_eq() {
    local name="$1" want="$2" got="$3"
    if [[ "$want" == "$got" ]]; then ok "$name"; else ng "$name (期待 $want / 実際 $got)"; fi
}

check_match() {
    local name="$1" pattern="$2" text="$3"
    if [[ "$text" == *"$pattern"* ]]; then ok "$name"; else ng "$name ('$pattern' が無い: $text)"; fi
}

check_no_match() {
    local name="$1" pattern="$2" text="$3"
    if [[ "$text" != *"$pattern"* ]]; then ok "$name"; else ng "$name ('$pattern' がある: $text)"; fi
}

# macOS の mktemp は /var/folders/...（実体は /private/var/folders/...）を返す。実体パスにそろえておく。
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT

# ホームごとに runner dir を作り、node / npx を置くかどうかを選ぶ。
# new_runner <name> <with_node: yes|no> → $home / $runner_dir を設定する
new_runner() {
    home="$tmp/$1/home"
    runner_dir="$tmp/$1/actions-runner"
    mkdir -p "$home/.local/share/fnm/aliases/default/bin" "$runner_dir"
    if [[ "$2" == yes ]]; then
        printf '#!/bin/sh\n' >"$home/.local/share/fnm/aliases/default/bin/node"
        cp "$home/.local/share/fnm/aliases/default/bin/node" "$home/.local/share/fnm/aliases/default/bin/npx"
        chmod +x "$home/.local/share/fnm/aliases/default/bin/node" "$home/.local/share/fnm/aliases/default/bin/npx"
    fi
}

# BSD の wc -l は数字を空白で右寄せして出す。算術展開で数値にそろえる。
count_backups() { echo $(( $(find "$runner_dir" -maxdepth 1 -name '.path.bak-*' | wc -l) )); }

# --- fnm_multishells を含む .path は安定 PATH へ直り、バックアップと log が残る ----
new_runner multishell yes
stale="/run/user/1000/fnm_multishells/1234_5678/bin:/usr/bin:/bin"
echo "$stale" >"$runner_dir/.path"
out=$("$GUARD" "$runner_dir" "$home" 2>&1); rc=$?
check_eq    "fnm_multishells: 起動は止めない (exit 0)"  0 "$rc"
check_eq    "fnm_multishells: 安定 PATH に書き直す"      "$(runner_stable_path "$home")" "$(<"$runner_dir/.path")"
check_eq    "fnm_multishells: バックアップが 1 つ残る"   1 "$(count_backups)"
check_eq    "fnm_multishells: バックアップは元の内容"    "$stale" "$(cat "$runner_dir"/.path.bak-*)"
check_match "fnm_multishells: 修復を出力する"            "path-guard: $runner_dir/.path を安定 PATH に修復する" "$out"

# --- aliases/default/bin を含まない .path は直る -----------------------------
new_runner no-alias yes
echo "/usr/local/bin:/usr/bin:/bin" >"$runner_dir/.path"
"$GUARD" "$runner_dir" "$home" >/dev/null 2>&1
check_eq "aliases/default/bin 無し: 安定 PATH に書き直す" "$(runner_stable_path "$home")" "$(<"$runner_dir/.path")"

# --- .path が無ければ作る（バックアップは不要） ------------------------------
new_runner no-file yes
"$GUARD" "$runner_dir" "$home" >/dev/null 2>&1
check_eq "ファイル無し: 安定 PATH で作る"         "$(runner_stable_path "$home")" "$(<"$runner_dir/.path")"
check_eq "ファイル無し: バックアップは作らない"   0 "$(count_backups)"

# --- 正常な .path は書き換えない（安定 PATH と同一でなくてもよい） ---------------
new_runner healthy yes
# macOS は brew の Ruby を含まない .path も修復するので、実機（macOS）でも正常になるよう Ruby の bin を含める
healthy="$home/.local/share/fnm/aliases/default/bin:$(runner_ruby_bin_dir):/usr/bin:/bin"
echo "$healthy" >"$runner_dir/.path"
touch -t 200001010000 "$runner_dir/.path"
cp -p "$runner_dir/.path" "$runner_dir/.path.ref"
out=$("$GUARD" "$runner_dir" "$home" 2>&1); rc=$?
check_eq "正常: exit 0"                         0 "$rc"
check_eq "正常: 内容を書き換えない"              "$healthy" "$(<"$runner_dir/.path")"
# 書き直されたら mtime が現在時刻になり、基準ファイルより新しくなる（stat の書式は GNU / BSD で違うので使わない）
if [[ "$runner_dir/.path" -nt "$runner_dir/.path.ref" ]]; then ng "正常: ファイルに触らない"; else ok "正常: ファイルに触らない"; fi
check_eq "正常: バックアップを作らない"          0 "$(count_backups)"
check_eq "正常: 何も出力しない"                  "" "$out"

# --- node が無いとき: 直した上でエラーを出すが、起動は止めない -------------------
# 安定 PATH は /usr/bin や /opt/homebrew/bin などシステムの場所も含む。GitHub のランナー
# （ubuntu-latest / macos-latest）はそこに node を持っているので、実ホストの node を探す
# runner_path_has_node のままでは「node 無し」を作れない。このケースだけ、渡された PATH から $home 配下
# だけを残して本物の runner_path_has_node へ渡す版に差し替え、ガードの入口（runner_path_guard_main）を呼ぶ。
# 本物の判定（env -i で node / npx を引く）は差し替えず、そのまま通る。
eval "real_$(declare -f runner_path_has_node)"
guard_without_host_node() {
    (
        runner_path_has_node() {
            local home=$1 path=$2 dir kept=""
            local IFS=:
            for dir in $path; do
                [[ "$dir" == "$home"/* ]] && kept="$kept:$dir"
            done
            real_runner_path_has_node "$home" "${kept#:}"
        }
        runner_path_guard_main "$@"
    )
}
new_runner nonode no
echo "$stale" >"$runner_dir/.path"
out=$(guard_without_host_node "$runner_dir" "$home" 2>&1); rc=$?
check_eq    "node 無し: exit 0（起動を止めない）" 0 "$rc"
check_eq    "node 無し: 安定 PATH に書き直す"      "$(runner_stable_path "$home")" "$(<"$runner_dir/.path")"
check_match "node 無し: NG を出す"                 "NG: 安定 PATH でも node / npx が見えません" "$out"

# --- 既に安定 PATH で node が無いとき: 書き直さず（バックアップも増やさず）NG だけ出す ----
out=$(guard_without_host_node "$runner_dir" "$home" 2>&1); rc=$?
check_eq    "安定 PATH + node 無し: exit 0"         0 "$rc"
check_eq    "安定 PATH + node 無し: バックアップ増えない" 1 "$(count_backups)"
check_match "安定 PATH + node 無し: NG を出す"      "NG: 安定 PATH でも node / npx が見えません" "$out"

# --- 引数不足でも exit 0（ExecStartPre が runner の起動を止めない） ---------------
"$GUARD" >/dev/null 2>&1
check_eq "引数不足: exit 0" 0 "$?"

# --- 安定 PATH は OS（uname -s）で分かれる -----------------------------------------
# uname を関数で差し替えて、macOS と Linux の定義を同じホストで確かめる。
linux_path=$(uname() { echo Linux; }; runner_stable_path /h)
mac_path=$(uname() { echo Darwin; }; runner_stable_path /h)
check_match    "macOS の安定 PATH: Application Support の fnm の aliases/default/bin が先頭" ":${mac_path%%:*}:" ":/h/Library/Application Support/fnm/aliases/default/bin:"
check_match    "macOS の安定 PATH: ~/.local/share/fnm の aliases/default/bin も含む" ":/h/.local/share/fnm/aliases/default/bin:" ":$mac_path:"
check_match    "macOS の安定 PATH: Homebrew (Apple Silicon) を含む"   ":/opt/homebrew/bin:" ":$mac_path:"
check_match    "macOS の安定 PATH: /opt/homebrew/sbin を含む"         ":/opt/homebrew/sbin:" ":$mac_path:"
check_match    "macOS の安定 PATH: brew の Ruby（ruby@3.4）を含む"     ":$(runner_ruby_bin_dir):" ":$mac_path:"
check_match    "macOS の安定 PATH: brew の Ruby は Homebrew の bin より前" "$(runner_ruby_bin_dir):/opt/homebrew/bin:" "$mac_path"
# case の `)` は bash 3.2（macOS 標準）が $(...) の中で読み違えるので、外で判定する
ruby_before_usr_bin=0
case "$mac_path" in *"$(runner_ruby_bin_dir)"*":/usr/bin:"*) ruby_before_usr_bin=1 ;; esac
check_eq       "macOS の安定 PATH: brew の Ruby はシステムの /usr/bin より前" 1 "$ruby_before_usr_bin"
check_match    "macOS の安定 PATH: 標準の /usr/bin /bin を含む"       ":/usr/bin:/bin:" ":$mac_path:"
for linux_only in /snap/bin /opt/nvim/bin /usr/games /usr/local/games /usr/local/sbin; do
    check_no_match "macOS の安定 PATH: Linux 専用の $linux_only を含まない" ":$linux_only:" ":$mac_path:"
done
check_match    "Linux の安定 PATH: /snap/bin を含む（従来どおり）"    ":/snap/bin:" ":$linux_path:"
check_no_match "Linux の安定 PATH: /opt/homebrew を含まない"          "/opt/homebrew" "$linux_path"
check_no_match "Linux の安定 PATH: brew の Ruby を含まない"           "ruby" "$linux_path"

# macOS でも fnm_multishells を含む .path は macOS の安定 PATH へ直る
new_runner mac-multishell yes
echo "$stale" >"$runner_dir/.path"
( uname() { echo Darwin; }; runner_repair_path_file "$runner_dir/.path" "$home" >/dev/null 2>&1 )
check_eq "macOS: 安定 PATH に書き直す" "$(uname() { echo Darwin; }; runner_stable_path "$home")" "$(<"$runner_dir/.path")"

# macOS の fnm は公式インストーラの既定で ~/Library/Application Support/fnm に入る。
# aliases/default/bin がそちらにあるだけの .path も正常とみなし、どちらにも無ければ直す。
new_runner mac-appsupport no
app_bin="$home/Library/Application Support/fnm/aliases/default/bin"
mkdir -p "$app_bin"
printf '#!/bin/sh\n' >"$app_bin/node"
cp "$app_bin/node" "$app_bin/npx"
chmod +x "$app_bin/node" "$app_bin/npx"
app_healthy="$app_bin:$(runner_ruby_bin_dir):/usr/bin:/bin"
echo "$app_healthy" >"$runner_dir/.path"
out=$(uname() { echo Darwin; }; runner_path_guard_main "$runner_dir" "$home" 2>&1)
check_eq "macOS: Application Support の fnm を指す .path は正常（書き換えない）" "$app_healthy" "$(<"$runner_dir/.path")"
check_eq "macOS: Application Support の fnm: 何も出力しない" "" "$out"
echo "/usr/bin:/bin" >"$runner_dir/.path"
( uname() { echo Darwin; }; runner_path_guard_main "$runner_dir" "$home" >/dev/null 2>&1 )
check_eq "macOS: どちらの fnm も無い .path は安定 PATH へ直る" "$(uname() { echo Darwin; }; runner_stable_path "$home")" "$(<"$runner_dir/.path")"
check_match "macOS: 安定 PATH は Application Support の fnm を含む" ":$app_bin:" ":$(<"$runner_dir/.path"):"
# Ruby 対応より前に書かれた .path（fnm は正常だが brew の Ruby を持たない）は、システムの Ruby 2.6 を見るので直す（#60）
echo "$app_bin:/usr/bin:/bin" >"$runner_dir/.path"
out=$(uname() { echo Darwin; }; runner_path_file_problem "$runner_dir/.path" "$home")
check_match "macOS: brew の Ruby を含まない .path は修復対象" "brew の Ruby" "$out"
( uname() { echo Darwin; }; runner_path_guard_main "$runner_dir" "$home" >/dev/null 2>&1 )
check_match "macOS: 修復後の .path に brew の Ruby を含む" ":$(runner_ruby_bin_dir):" ":$(<"$runner_dir/.path"):"
check_eq    "macOS: 修復後の .path は macOS の安定 PATH" "$(uname() { echo Darwin; }; runner_stable_path "$home")" "$(<"$runner_dir/.path")"
# Linux では brew の Ruby を要求しない（.path に ruby が無くても理由に挙がらない）
check_no_match "Linux: brew の Ruby を .path に要求しない" "brew の Ruby" "$(uname() { echo Linux; }; runner_path_file_problem "$runner_dir/.path" "$home")"
# Linux では Application Support を見ない（従来どおり ~/.local/share/fnm のみ）
new_runner linux-appsupport no
mkdir -p "$home/Library/Application Support/fnm/aliases/default/bin"
cp "$app_bin/node" "$home/Library/Application Support/fnm/aliases/default/bin/node" 2>/dev/null || true
echo "$home/Library/Application Support/fnm/aliases/default/bin:/usr/bin:/bin" >"$runner_dir/.path"
out=$(uname() { echo Linux; }; runner_path_file_problem "$runner_dir/.path" "$home")
check_match "Linux: Application Support の fnm は認めない" "$home/.local/share/fnm/aliases/default/bin を含まない" "$out"

# Linux の安定 PATH は変更前の文字列と完全一致（origin/main の runner_stable_path から転記）
check_eq "Linux の安定 PATH: 従来と完全一致" "/h/.local/share/fnm/aliases/default/bin:/opt/nvim/bin:/usr/local/go/bin:/h/go/bin:/h/.cargo/bin:/h/.bun/bin:/h/.local/bin:/h/.local/share/fnm:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/games:/usr/local/games:/snap/bin" "$linux_path"

exit "$fail"
