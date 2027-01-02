# shellcheck shell=bash
# ノード側の処理（k3s の server / agent の導入、イメージのビルドと k3s への取り込み）。source して使う。

K3S_UNITS="${K3S_UNIT_DIR:-/etc/systemd/system}"

SYSCTL_FILE="${K3S_SYSCTL_DIR:-/etc/sysctl.d}/99-k3s-runner.conf"

is_server_node() { [ -e "${K3S_UNITS}/k3s.service" ]; }

agent_joined() { [ -e "${K3S_UNITS}/k3s-agent.service" ] && command -v k3s >/dev/null 2>&1; }

# Ubuntu 24.04 の AppArmor は非特権 userns を制限し、Chromium の sandbox が動かない。Pod の /proc/sys は
# 読み取り専用で、常駐 runner のようにジョブが sysctl で外せないので、ノードで外す。
allow_userns() {
    [ "$K3S_ALLOW_USERNS" = yes ] || return 0
    printf 'kernel.apparmor_restrict_unprivileged_userns = 0\n' | sudo tee "$SYSCTL_FILE" >/dev/null
    # -e: この key の無い kernel（AppArmor の制限が無い）では何もしない。
    sudo sysctl -q -e -p "$SYSCTL_FILE"
}

# preflight_k3s <server|agent>: 何かを入れる前に確かめる。
preflight_k3s() {
    local other=k3s-agent.service
    [ "$1" = server ] || other=k3s.service
    require_linux_amd64
    [ -d "${K3S_SYSTEMD_DIR:-/run/systemd/system}" ] || die "systemd が動いていません（WSL は /etc/wsl.conf の [boot] systemd=true）"
    [ "$(stat -fc %T /sys/fs/cgroup)" = cgroup2fs ] || die "cgroup v2 が必要です"
    [ ! -e "${K3S_UNITS}/${other}" ] || die "このマシンには ${other} があります。役割を変えるには先に make k3s-uninstall CONFIRM=yes"
}

require_docker() {
    command -v docker >/dev/null 2>&1 || die "docker（buildx 付き）が必要です"
}

# 固定版と違う k3s は変えない。
check_k3s_version() {
    local installed
    command -v k3s >/dev/null 2>&1 || return 0
    installed="$(k3s --version | awk 'NR == 1 { print $3 }')"
    [ "$installed" = "$K3S_VERSION" ] ||
        die "k3s ${installed} が入っています（固定版は ${K3S_VERSION}）。変更しません。k3s-uninstall.sh で消してからやり直してください"
}

# k3s_installed <unit>: 固定版の k3s がその役割で入っていれば、起動だけ確かめて 0。
# 起動引数がずれないよう、installer は再実行しない（引数を変えるには uninstall してから）。
k3s_installed() {
    [ -e "${K3S_UNITS}/${1}" ] && command -v k3s >/dev/null 2>&1 || return 1
    # 起動できないときに 1 を返すと未導入扱いになり、installer が unit の起動引数を書き換える。
    systemctl is-active --quiet "${1%.service}" || sudo systemctl start "${1%.service}" ||
        die "${1%.service} が起動しません: journalctl -u ${1%.service}（起動引数を変えるには make k3s-uninstall CONFIRM=yes）"
}

# node_args <reserved>: NODE_ARGS に --node-ip などを組み立てる。
node_args() {
    local ip="$K3S_NODE_IP" addrs
    if [ -z "$ip" ] && [ -n "$K3S_FLANNEL_IFACE" ]; then
        addrs="$(ip -4 -o addr show dev "$K3S_FLANNEL_IFACE")" || die "${K3S_FLANNEL_IFACE} がありません"
        ip="$(awk 'NR == 1 { sub(/\/.*/, "", $4); print $4 }' <<<"$addrs")"
        [ -n "$ip" ] || die "${K3S_FLANNEL_IFACE} に IPv4 アドレスがありません"
    fi
    NODE_ARGS="${ip:+ --node-ip=${ip}}${K3S_FLANNEL_IFACE:+ --flannel-iface=${K3S_FLANNEL_IFACE}}${1:+ --kubelet-arg=system-reserved=${1}}"
}

# run_k3s_installer <INSTALL_K3S_EXEC> [環境変数=値...]
run_k3s_installer() (
    exec_args="$1"
    shift
    tmp="$(mktemp)"
    trap 'rm -f "$tmp"' EXIT
    download "https://raw.githubusercontent.com/k3s-io/k3s/${K3S_VERSION/+/%2B}/install.sh" "$K3S_INSTALL_SHA256" "$tmp"
    # k3s 本体は installer がリリースの sha256 と照合する。
    sudo env "$@" INSTALL_K3S_VERSION="$K3S_VERSION" INSTALL_K3S_EXEC="$exec_args" sh "$tmp"
)

install_server() {
    local attempt
    check_k3s_version
    allow_userns
    if ! k3s_installed k3s.service; then
        node_args "$K3S_SERVER_RESERVED"
        run_k3s_installer "server --disable=traefik --disable=servicelb${NODE_ARGS}"
    fi
    make_arc_home
    sudo install -m 0600 -o "$(id -u)" -g "$(id -g)" /etc/rancher/k3s/k3s.yaml "$KUBECONFIG_FILE"
    # installer の直後は node がまだ無いことがあり、kubectl wait は失敗する。
    for attempt in $(seq 1 60); do
        if kube wait --for=condition=Ready node -l node-role.kubernetes.io/control-plane=true --timeout=5s >/dev/null 2>&1; then
            kube get nodes
            return 0
        fi
        sleep "${K3S_POLL_SECONDS:-2}"
    done
    die "node が Ready になりません（${attempt} 回確認）: journalctl -u k3s"
}

# token は引数にも出力にも出さない（ファイルのまま root の場所へ置き、k3s にはパスを渡す）。
install_agent() {
    check_k3s_version
    allow_userns
    k3s_installed k3s-agent.service && return 0
    node_args "$K3S_AGENT_RESERVED"
    sudo install -D -m 0600 "$K3S_TOKEN_FILE" /etc/rancher/k3s/agent-token
    run_k3s_installer "agent${NODE_ARGS}" "K3S_URL=${K3S_URL}" K3S_TOKEN_FILE=/etc/rancher/k3s/agent-token
}

# image_in_k3s <ref> [label]
image_in_k3s() {
    local list
    # 変数に取ってから調べる（pipefail で grep の早い終了が失敗に見えないように）。
    list="$(sudo k3s ctr images ls "name==${1}")"
    if [ -n "${2:-}" ]; then
        grep -qE "${2}(,|[[:space:]]|$)" <<<"$list"
    else
        grep -qF "$1" <<<"$list"
    fi
}

# import_image <image> [追加の label...]
import_image() {
    local image="$1"
    shift
    docker save "$image" | sudo k3s ctr images import -
    # minRunners 0 ではジョブの合間に使われず、pull し直せないので kubelet の GC から外す。
    sudo k3s ctr images label "docker.io/library/${image}" io.cri-containerd.pinned=pinned "$@" >/dev/null
}

# build_runner_image [force]: 手順の元の arc stage に、k3s-runner/Dockerfile のツールを足す。
build_runner_image() {
    local sha tools ref secret base="${RUNNER_IMAGE}-base"
    sha="$(source_sha)"
    # 手順の元の commit か k3s-runner/Dockerfile が変わったら作り直す。
    tools="$(cksum <"${K3S_RUNNER_DIR}/Dockerfile")"
    ref="dotfiles.build-ref=${sha}-${tools%% *}"
    if [ -z "${1:-}" ] && image_in_k3s "docker.io/library/${RUNNER_IMAGE}" "$ref"; then
        log "${RUNNER_IMAGE} は最新です"
        return 0
    fi
    secret=()
    [ -z "${GH_TOKEN:-}" ] || secret=(--secret "id=gh_token,env=GH_TOKEN")
    # --no-cache-filter: arc stage の apt の cache が残ると、mirror から消えたパッケージ一覧を使い続ける。
    docker build --pull --no-cache-filter arc ${secret[@]+"${secret[@]}"} --target arc -t "$base" "$SRC"
    # --pull は付けない（base はこのマシンにだけある）。
    docker build ${secret[@]+"${secret[@]}"} --build-arg "BASE=${base}" -t "$RUNNER_IMAGE" \
        -f "${K3S_RUNNER_DIR}/Dockerfile" "$K3S_RUNNER_DIR"
    import_image "$RUNNER_IMAGE" "$ref"
}

# build_controller_image [force]: CONTROLLER_IMAGE を設定する。tag は元の commit ごと（変わったときだけ入れ替わる）。
build_controller_image() {
    local sha
    sha="$(source_sha)"
    CONTROLLER_IMAGE="k3s-overflow-controller:${sha:0:12}"
    if [ -z "${1:-}" ] && image_in_k3s "docker.io/library/${CONTROLLER_IMAGE}"; then
        return 0
    fi
    # ビルド中の network は要らない（標準ライブラリだけ）。
    docker build --network=none --build-arg CMD=k3s-controller -t "$CONTROLLER_IMAGE" \
        -f "${SRC}/Dockerfile.controller" "$SRC"
    import_image "$CONTROLLER_IMAGE" "dotfiles.source-ref=${sha}"
}
