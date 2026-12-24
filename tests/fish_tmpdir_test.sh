#!/usr/bin/env bash
# fish/conf.d/tmpdir.fish の回帰テスト。フレームワークは使わず bash だけで完結させる。
#
#   ./tests/fish_tmpdir_test.sh
#
# 一時 HOME の conf.d に secrets.fish と tmpdir.fish を置き、fish の本物の読み込み順で
# TMPDIR を子プロセス（sh）から観測する（export されていることの確認も兼ねる）。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONF_D="$DOTFILES_DIR/fish/conf.d"

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

check_eq() {
    local name="$1" want="$2" got="$3"
    if [[ "$want" == "$got" ]]; then ok "$name"; else ng "$name (期待 $want / 実際 $got)"; fi
}

if ! command -v fish >/dev/null 2>&1; then
    ng "fish が見つからない（このテストは fish が必要）"
    exit 1
fi

# macOS の mktemp は /var/folders/...（実体は /private/var/folders/...）を返す。実体パスにそろえておく。
tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT

# TMPDIR が子プロセスに見えなければ unset と出す
probe='sh -c '\''printf %s "${TMPDIR-unset}"'\'''

# new_home <name> → $home を作り、$target（置き換え後の /mnt/nvme/tmp）を設定する。ディレクトリは作らない。
new_home() {
    home="$tmp/$1/home"
    target="$tmp/$1/nvme-tmp"
    mkdir -p "$home/.config/fish/conf.d" "$home/.local/share"
    cp "$CONF_D/secrets.fish" "$home/.config/fish/conf.d/"
    sed "s|/mnt/nvme/tmp|$target|g" "$CONF_D/tmpdir.fish" >"$home/.config/fish/conf.d/tmpdir.fish"
}

# 実行中のユーザー設定が混ざらないよう HOME と XDG を一時ディレクトリに向ける。
# run_fish [env の追加指定...] -- <fish の引数...>
run_fish() {
    local vars=()
    while [[ "$1" != -- ]]; do
        vars+=("$1")
        shift
    done
    shift
    env -u TMPDIR HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" XDG_DATA_DIRS="$home/.local/share" \
        ${vars[@]+"${vars[@]}"} fish "$@"
}

new_home exists
mkdir -p "$target"
check_eq "ディレクトリあり・TMPDIR 未指定: そのパスを export する" "$target" "$(run_fish -- -c "$probe")"

new_home missing
out=$(run_fish -- -c "$probe" 2>"$tmp/missing.err")
check_eq "ディレクトリなし: 未設定のまま" unset "$out"
check_eq "ディレクトリなし: stderr は空" "" "$(<"$tmp/missing.err")"

new_home preset
mkdir -p "$target"
check_eq "環境で TMPDIR 指定済み: 維持する" /from/env "$(run_fish TMPDIR=/from/env -- -c "$probe")"

new_home dotenv
mkdir -p "$target"
echo "TMPDIR=/from/dotenv" >"$home/.env"
check_eq ".env の TMPDIR: 維持する" /from/dotenv "$(run_fish -- -c "$probe")"

# パスを置き換えていない本物のファイル。結果はホストに /mnt/nvme/tmp があるかで決まる。
new_home real
want="unset"
[[ -d /mnt/nvme/tmp ]] && want=/mnt/nvme/tmp
check_eq "本物の tmpdir.fish: ホストの /mnt/nvme/tmp に従う" "$want" \
    "$(run_fish -- --no-config -c "source \$argv[1]; $probe" "$CONF_D/tmpdir.fish")"

exit "$fail"
