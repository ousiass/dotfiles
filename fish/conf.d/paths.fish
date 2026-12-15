# 各種開発ツールの PATH を fish 起動時に必ず追加する。
#
# universal variable (fish_user_paths) は ~/.config/fish/fish_variables に保存され
# .gitignore 対象なので、別マシンで clone しても再現されない。conf.d で毎回追加
# することで、clone 直後から同じ PATH 構成になる。bash 側は shell/paths.sh が
# 同じ集合を扱う。両者を同期して更新すること。
#
# システムパスは先頭に列挙する。ループは各要素を prepend するので、後ろの要素
# ほど PATH の先頭に来る → 結果として「ユーザーパス → システムパス → /bin等」
# の優先順になる。bash は /etc/profile が同等の処理をするのでこちらは fish 用。

for _p in \
    /sbin \
    /usr/sbin \
    /usr/local/bin \
    /usr/local/sbin \
    $HOME/.local/bin \
    $HOME/.bun/bin \
    $HOME/.cargo/bin \
    $HOME/.local/share/fnm \
    $HOME/.local/share/pnpm \
    $HOME/.opencode/bin \
    $HOME/go/bin \
    $HOME/bin/swarm-console \
    /usr/local/go/bin \
    /opt/nvim/bin \
    /opt/homebrew/bin \
    /opt/homebrew/sbin
    if test -d $_p; and not contains -- $_p $PATH
        set -gx PATH $_p $PATH
    end
end
set -e _p

# fnm の既定の Node を PATH の末尾に足す。fnm env は対話シェルでしか走らないので、
# git フックや Claude Code の Bash ツールのような非対話シェルでも node が見つかるようにする。
# 末尾に足すので、対話シェルでは fnm --use-on-cd が選んだ版が優先される。
set -l _fnm_default $HOME/.local/share/fnm/aliases/default/bin
if test -d $_fnm_default; and not contains -- $_fnm_default $PATH
    set -gx PATH $PATH $_fnm_default
end
