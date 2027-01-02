#!/usr/bin/env bash
# k3s + ARC の GitHub Actions runner を入れる・止める・外す（make k3s-* から呼ぶ。docs/k3s-runner.md）。
#   k3s-runner.sh up|server|agent|token|image|app|render|status|stop|remove|uninstall
# 変数は環境変数で渡す。PROFILE=<名前> は profiles/<名前>.env を読む。
set -euo pipefail

K3S_RUNNER_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source-path=SCRIPTDIR source=lib.sh
. "${K3S_RUNNER_DIR}/lib.sh"
# shellcheck source-path=SCRIPTDIR source=node.sh
. "${K3S_RUNNER_DIR}/node.sh"
# shellcheck source-path=SCRIPTDIR source=scaleset.sh
. "${K3S_RUNNER_DIR}/scaleset.sh"
# shellcheck source-path=SCRIPTDIR source=drain.sh
. "${K3S_RUNNER_DIR}/drain.sh"

# Default group は、対象を限らなければ org の全リポジトリ（public は許可の設定しだい）のジョブを受ける。
# ジョブは privileged の Pod で動くので、明示しない限り使わせない。
check_runner_group() {
    [ "$(printf '%s' "$RUNNER_GROUP" | tr '[:upper:]' '[:lower:]')" = default ] || return 0
    [ "$K3S_ALLOW_DEFAULT_GROUP" = yes ] ||
        die "RUNNER_GROUP が ${RUNNER_GROUP} です。対象のリポジトリを限った runner group を作って RUNNER_GROUP=<名前> を渡してください（docs/k3s-runner.md）。承知のうえで使うなら K3S_ALLOW_DEFAULT_GROUP=yes"
    printf 'WARNING: %s group に入れます（K3S_ALLOW_DEFAULT_GROUP=yes）。group の対象の全リポジトリのジョブがノードの root を使えます\n' "$RUNNER_GROUP" >&2
}

cmd_up() {
    check_runner_group
    preflight_k3s server
    require_docker
    load_credentials
    ensure_source
    check_values_structure
    install_server
    check_installed_scale_set
    build_runner_image
    [ "$RUNNER_MODE" != overflow ] || build_controller_image
    check_node_images
    install_scale_set
}

cmd_server() {
    preflight_k3s server
    ensure_source
    install_server
}

cmd_agent() {
    # 参加済みの再実行は接続先も token も使わない（参加後に token の複製を消すため）。
    if ! agent_joined; then
        [[ "$K3S_URL" =~ ^https://[^[:space:]]+$ ]] || die "K3S_URL=https://<server>:6443 が必要です"
        [ -n "$K3S_TOKEN_FILE" ] && [ -r "$K3S_TOKEN_FILE" ] || die "K3S_TOKEN_FILE（server の make k3s-token の複製）が必要です"
    fi
    preflight_k3s agent
    require_docker
    ensure_source
    install_agent
    build_runner_image
}

cmd_token() {
    is_server_node || die "k3s の server ではありません"
    make_arc_home
    sudo install -m 0600 -o "$(id -u)" -g "$(id -g)" /var/lib/rancher/k3s/server/node-token "${ARC_HOME}/node-token"
    cat <<EOF
token を ${ARC_HOME}/node-token に置きました（内容は表示しません）。
1. このファイルを agent のマシンへ scp する（mode 0600 のまま）
2. agent で: make k3s-agent K3S_URL=https://<server の IP>:6443 K3S_TOKEN_FILE=<置いた場所>（PROFILE は server と同じ）
3. 参加できたら、両方のマシンの token の複製を消す
EOF
}

cmd_image() {
    local deployment
    require_linux_amd64
    require_docker
    command -v k3s >/dev/null 2>&1 || die "k3s が入っていません"
    ensure_source
    build_runner_image force
    if is_server_node && [ "$RUNNER_MODE" = overflow ]; then
        build_controller_image force
        require_kubeconfig
        deployment="$(kube -n arc-runners get deployment "$CONTROLLER" --ignore-not-found -o name)"
        [ -z "$deployment" ] || kube -n arc-runners rollout restart "deployment/${CONTROLLER}"
    fi
}

cmd_app() {
    local name=()
    ensure_source
    [ -z "$APP_NAME" ] || name=(--name "$APP_NAME")
    python3 "${SRC}/arc/github_app.py" --org "$GITHUB_ORG" --out "$ARC_HOME" ${name[@]+"${name[@]}"}
}

cmd_render() {
    ensure_source
    check_values_structure
    render
}

cmd_stop() {
    require_kubeconfig
    drain
}

cmd_uninstall() {
    local bin="${K3S_BIN_DIR:-/usr/local/bin}" script helm releases
    [ "$CONFIRM" = yes ] || die "k3s を消すには CONFIRM=yes を付けてください（make k3s-uninstall CONFIRM=yes）"
    script="${bin}/k3s-uninstall.sh"
    [ -e "$script" ] || script="${bin}/k3s-agent-uninstall.sh"
    if [ ! -e "$script" ]; then
        echo "k3s は入っていません"
        return 0
    fi
    # 残った scale set は GitHub に登録されたままになる。
    if [ "$FORCE" != yes ] && [ -r "$KUBECONFIG_FILE" ]; then
        for helm in "${ARC_HOME}"/bin/helm-*; do
            [ -x "$helm" ] || continue
            releases="$(KUBECONFIG="$KUBECONFIG_FILE" "$helm" list --namespace arc-runners -q)" ||
                die "scale set の有無を確認できません（k3s が壊れていて、GitHub に登録が残ってよければ FORCE=yes）"
            [ -z "$releases" ] ||
                die "scale set が残っています: ${releases//$'\n'/ }。先に make k3s-runner-remove（GitHub に登録が残ってよければ FORCE=yes）"
            break
        done
    fi
    sudo "$script"
    sudo rm -rf /var/lib/arc-cache
    sudo rm -f "$SYSCTL_FILE"
}

main() {
    local cmd="${1:-}"
    case "$cmd" in
    up | server | agent | token | image | app | render | status | stop | remove | uninstall) ;;
    *) die "使い方: k3s-runner.sh up|server|agent|token|image|app|render|status|stop|remove|uninstall" ;;
    esac
    load_config
    validate_config
    require_not_root
    case "$cmd" in
    status) status ;;
    remove) remove ;;
    *) "cmd_${cmd}" ;;
    esac
}

main "$@"
