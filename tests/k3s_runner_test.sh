#!/usr/bin/env bash
# k3s-runner/k3s-runner.sh（make k3s-*）の回帰テスト。フレームワークは使わず bash だけで完結させる。
#
#   ./tests/k3s_runner_test.sh
#
# k3s / kubectl / helm / sudo / docker / git / curl / systemctl などをすべてスタブに差し替える。実機には
# 何も入れず、network も使わない。スタブは呼ばれ方を記録し、クラスタの状態をファイルで持つだけで、
# 実際の k3s / ARC の挙動の代わりにはならない。
set -uo pipefail

# 利用者の環境にある設定を持ち込まない（ケースごとの指定だけにそろえる）。
unset PROFILE SCALE_SET_NAME RUNNER_GROUP RUNNER_MODE MAX_RUNNERS RUNNER_CPU RUNNER_MEMORY DIND_CPU DIND_MEMORY \
    GITHUB_ORG SCALE_SET_LABELS K3S_FLANNEL_IFACE K3S_NODE_IP K3S_SERVER_RESERVED K3S_AGENT_RESERVED K3S_ALLOW_USERNS K3S_URL \
    K3S_TOKEN_FILE ARC_HOME RUNNER_SOURCE_REPO RUNNER_SOURCE_REF RUNNER_SOURCE_DIR K3S_GITHUB_APP_ID \
    K3S_GITHUB_APP_INSTALLATION_ID K3S_GITHUB_APP_KEY_FILE K3S_ALLOW_DEFAULT_GROUP APP_NAME FORCE CONFIRM GH_TOKEN KUBECONFIG

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$DOTFILES_DIR/k3s-runner/k3s-runner.sh"

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

check_eq() {
    if [[ "$2" == "$3" ]]; then ok "$1"; else ng "$1 (期待 $2 / 実際 $3)"; fi
}
check_match() {
    if [[ "$3" == *"$2"* ]]; then ok "$1"; else ng "$1 ('$2' が無い: $3)"; fi
}
check_no_match() {
    if [[ "$3" != *"$2"* ]]; then ok "$1"; else ng "$1 ('$2' がある: $3)"; fi
}

tmp="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "$tmp"' EXIT

stubs="$tmp/bin"
fixture="$tmp/fixture"
sha=0123456789abcdef0123456789abcdef01234567
export FIXTURE="$fixture" STUB_SHA="$sha" STUBS="$stubs"

mkdir -p "$stubs" "$fixture/arc" "$tmp/templates"

stub() { # stub <path> : 標準入力の内容を実行可能ファイルとして書く
    cat >"$1"
    chmod +x "$1"
}

cat >"$fixture/arc/versions.env" <<'EOF'
K3S_VERSION=v1.0.0+k3s1
K3S_INSTALL_SHA256=aaaa
ARC_VERSION=0.15.1
HELM_VERSION=v4.0.0
HELM_SHA256=bbbb
RUNNER_IMAGE=gke-arc-runner:local
EOF
cat >"$fixture/arc/values.yaml" <<'EOF'
githubConfigUrl: https://github.com/example
template:
  spec:
    initContainers:
      - name: init-dirs
        volumeMounts:
          - { name: work, mountPath: /w }
      # コメントは数えない
      - name: init-dind-externals
      - name: dind
    containers:
      - name: runner
        env:
          - { name: A, value: b }
    volumes:
      - { name: work, emptyDir: {} }
EOF
: >"$fixture/Dockerfile"
: >"$fixture/Dockerfile.controller"

# --- スタブ -----------------------------------------------------------------------
# k3s: installer スタブが PATH へ置くまでは「未導入」。クラスタの状態は $STATE のファイル。
stub "$tmp/templates/k3s" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = --version ]; then
    echo "k3s version ${STUB_K3S_VERSION:-v1.0.0+k3s1} (x)"
    exit 0
fi
echo "k3s $*" >>"$LOG"
if [ "$1 $2" = "ctr images" ]; then
    case "$3" in
    import) cat >/dev/null ;;
    label) shift 3; ref="$1"; shift; (IFS=,; echo "$ref type sha256:x 1GiB linux/amd64 $*") >>"$STATE/images" ;;
    ls) ref="${4#name==}"; grep -F "$ref " "$STATE/images" 2>/dev/null | tail -n 1 ;;
    esac
    exit 0
fi
shift # kubectl
[ "$1" != -n ] || shift 2
args="$*"
field() { cat "$STATE/ars.$name.$1" 2>/dev/null; }
case "$args" in
"wait "*) ;;
"get crd "*) [ ! -e "$STATE/crd" ] || echo customresourcedefinition/x ;;
"get nodes -o name") printf 'node/%s\n' server ${STUB_EXTRA_NODE:-} ;;
"get node/"*)
    node="${args#get node/}"
    [ "${node%% *}" = "${STUB_NODE_WITHOUT_IMAGE:-}" ] || echo "other docker.io/library/gke-arc-runner:local"
    ;;
"get autoscalingrunnerset"*)
    # ARC を入れる前は、実物の kubectl も「resource type が無い」で失敗する。
    [ -e "$STATE/crd" ] || exit 1
    name="$3"
    # stuck.<name>: release は消えたが finalizer で残った AutoscalingRunnerSet
    [ -e "$STATE/release.$name" ] || [ -e "$STATE/stuck.$name" ] || exit 0
    case "$args" in
    *githubConfigUrl*) field url ;;
    *deletionTimestamp*) field deleting ;;
    *runnerScaleSetLabels*) [ "$(field labels)" = "[]" ] || field labels ;;
    *maxRunners*) field max ;;
    *) echo "autoscalingrunnerset/$name" ;;
    esac
    ;;
"patch autoscalingrunnerset "*)
    max="${args##*\"maxRunners\":}"
    max="${max%%\}*}"
    echo "$max" >"$STATE/ars.$3.max"
    echo "patch max=$max started=$(cat "$STATE/started" 2>/dev/null)" >>"$LOG"
    ;;
"get ephemeralrunnerset "*) cat "$STATE/ers" 2>/dev/null ;;
"get ephemeralrunners "*)
    # ジョブ 2 件が割り当て済み。1 件は 3 回目の確認まで開始しない。閉じた後の確認を重ねると終わる。
    [ -e "$STATE/ers" ] || exit 0
    n=$(($(cat "$STATE/polls" 2>/dev/null || echo 0) + 1))
    echo "$n" >"$STATE/polls"
    name="$STUB_DRAIN_NAME"
    if [ "$(field max)" = 0 ] && [ "$n" -ge 6 ]; then
        echo 0 >"$STATE/started"
        echo 0 >"$STATE/ers"
    elif [ "$n" -ge 3 ]; then
        echo 2 >"$STATE/started"
        printf '%s|Running|j1\n%s|Running|j2\n' "$name-runner-a" "$name-runner-b"
    else
        echo 1 >"$STATE/started"
        printf '%s|Running|j1\n%s|Running|\n' "$name-runner-a" "$name-runner-b"
    fi
    ;;
"logs -l actions.github.com/scale-set-name="*)
    name="${args#logs -l actions.github.com/scale-set-name=}"
    name="${name%% *}"
    echo "time=t msg=\"Calculated target runner count\" max=$(field max) \"assigned job\"=$(cat "$STATE/ers" 2>/dev/null || echo 0)"
    ;;
"get pods -l actions.github.com/scale-set-name="*) echo Running ;;
"get deployment "*) [ ! -e "$STATE/deploy.$3" ] || echo "deployment.apps/$3" ;;
"delete deployment "*) rm -f "$STATE/deploy.$3" ;;
"create namespace "* | "create secret "*) echo "kind: x" ;;
"apply --server-side -f -") cat >/dev/null ;;
"apply -f -")
    manifest="$(cat)"
    if [[ "$manifest" == *"kind: Deployment"* ]]; then
        printf '%s\n' "$manifest" >"$STATE/manifest"
        : >"$STATE/deploy.$(sed -n 's/^    resourceNames: \["\(.*\)"\]$/\1/p' "$STATE/manifest" | head -n 1)-controller"
    fi
    ;;
"logs deployment/"*) echo '{"event":"decision"}' ;;
esac
exit 0
EOF

# helm: release と、後で kubectl が返す AutoscalingRunnerSet の値を覚える。
stub "$tmp/templates/helm" <<'EOF'
#!/usr/bin/env bash
echo "helm $*" >>"$LOG"
case "$1" in
list)
    filter="" out=""
    while [ $# -gt 0 ]; do
        case "$1" in
        --filter) filter="${2#^}"; filter="${filter%\$}"; shift ;;
        -q) out=q ;;
        -o) out=yaml; shift ;;
        esac
        shift
    done
    for f in "$STATE"/release.*; do
        [ -e "$f" ] || continue
        name="${f##*release.}"
        [ -z "$filter" ] || [ "$filter" = "$name" ] || continue
        [ "$out" = yaml ] && echo "- chart: gha-runner-scale-set-0.15.1" || echo "$name"
    done
    ;;
upgrade)
    name="$3"
    if [ "$name" = arc ]; then
        : >"$STATE/crd"
        exit 0
    fi
    printf '%s\n' "$@" >"$STATE/helm.$name.args"
    : >"$STATE/release.$name"
    for a in "$@"; do
        case "$a" in
        githubConfigUrl=*) echo "${a#*=}" >"$STATE/ars.$name.url" ;;
        scaleSetLabels=*) echo "${a#*=}" >"$STATE/ars.$name.labels" ;;
        maxRunners=*) echo "${a#*=}" >"$STATE/ars.$name.max" ;;
        esac
    done
    ;;
uninstall) rm -f "$STATE/release.$2" ;;
template) printf '%s\n' "$@" ;;
esac
exit 0
EOF

# sudo: 実物は呼ばない。installer・install・rm を記録して、必要な結果だけ作る。
stub "$stubs/sudo" <<'EOF'
#!/usr/bin/env bash
echo "sudo $*" >>"$LOG"
case "$1" in
env)
    role=""
    for a in "$@"; do
        case "$a" in
        INSTALL_K3S_EXEC=server*) role=k3s uninstall=k3s-uninstall.sh ;;
        INSTALL_K3S_EXEC=agent*) role=k3s-agent uninstall=k3s-agent-uninstall.sh ;;
        esac
    done
    : >"$K3S_UNIT_DIR/$role.service"
    : >"$K3S_BIN_DIR/$uninstall"
    cp "$STUBS/../templates/k3s" "$STUBS/k3s"
    ;;
install)
    dest="${!#}"
    case "$dest" in "$ARC_HOME"/*) : >"$dest" ;; esac
    ;;
k3s) exec "$STUBS/k3s" "${@:2}" ;;
tee) cat >/dev/null ;;
systemctl) [ -z "${STUB_K3S_BROKEN:-}" ] ;;
rm | sysctl | "$K3S_BIN_DIR"/*) ;;
*)
    echo "LEAK: 想定外の sudo: $*" >>"$LOG"
    exit 99
    ;;
esac
EOF
stub "$stubs/docker" <<'EOF'
#!/usr/bin/env bash
echo "docker $*" >>"$LOG"
EOF
stub "$stubs/curl" <<'EOF'
#!/usr/bin/env bash
echo "curl $*" >>"$LOG"
while [ $# -gt 0 ]; do
    [ "$1" != -o ] || echo dummy >"$2"
    shift
done
EOF
stub "$stubs/sha256sum" <<'EOF'
#!/usr/bin/env bash
cat >/dev/null
EOF
stub "$stubs/git" <<'EOF'
#!/usr/bin/env bash
echo "git $*" >>"$LOG"
dir="$2"
shift 2
while [ "$1" = -c ]; do shift 2; done
case "$1" in
init) mkdir -p "$dir/.git" ;;
rev-parse) [ "$dir" = "$FIXTURE" ] && echo "$STUB_SHA" || cat "$dir/.git/HEAD" 2>/dev/null ;;
fetch) echo "${!#}" >"$dir/.git/FETCH_HEAD" ;;
checkout)
    cp "$dir/.git/FETCH_HEAD" "$dir/.git/HEAD"
    cp -R "$FIXTURE"/. "$dir/"
    ;;
esac
EOF
stub "$stubs/systemctl" <<'EOF'
#!/usr/bin/env bash
[ -z "${STUB_K3S_BROKEN:-}" ] && echo active
EOF
stub "$stubs/ip" <<'EOF'
#!/usr/bin/env bash
echo "3: tailscale0    inet 100.64.0.2/32 scope global tailscale0"
EOF
stub "$stubs/stat" <<'EOF'
#!/usr/bin/env bash
echo cgroup2fs
EOF
stub "$stubs/uname" <<'EOF'
#!/usr/bin/env bash
case "$1" in
-m) echo x86_64 ;;
*) echo Linux ;;
esac
EOF
stub "$stubs/id" <<'EOF'
#!/usr/bin/env bash
echo "${STUB_UID:-1000}"
EOF

# --- ケースの道具 -------------------------------------------------------------------
# new_machine <名前>: 何も入っていないマシン（App の鍵だけある）。
new_machine() {
    local root="$tmp/$1"
    export HOME="$root/home" ARC_HOME="$root/arc" K3S_UNIT_DIR="$root/units" K3S_BIN_DIR="$root/usrbin" \
        K3S_SYSTEMD_DIR="$root/systemd" K3S_SYSCTL_DIR="$root/sysctl.d" STATE="$root/state" LOG="$root/calls.log" \
        RUNNER_SOURCE_DIR="$fixture" K3S_POLL_SECONDS=0
    mkdir -p "$HOME" "$ARC_HOME/bin" "$K3S_UNIT_DIR" "$K3S_BIN_DIR" "$K3S_SYSTEMD_DIR" "$STATE"
    : >"$LOG"
    rm -f "$stubs/k3s"
    cp "$tmp/templates/helm" "$ARC_HOME/bin/helm-v4.0.0"
    printf 'GITHUB_APP_ID=11\nGITHUB_APP_INSTALLATION_ID=22\n' >"$ARC_HOME/app.env"
    echo KEY >"$ARC_HOME/private-key.pem"
}

# run <command> [VAR=value...]: 出力は $out、終了コードは $rc。
run() {
    local cmd="$1"
    shift
    out="$(env PATH="$stubs:/usr/bin:/bin" ${@+"$@"} bash "$SCRIPT" "$cmd" 2>&1)"
    rc=$?
}

calls() { cat "$LOG"; }
count() { grep -c -- "$1" "$LOG" || true; }
helm_args() { cat "$STATE/helm.$1.args" 2>/dev/null; }

# --- 既定値（gtune の構成） ---------------------------------------------------------
new_machine default
run up
check_eq "up: 成功する" 0 "$rc"
[[ "$rc" == 0 ]] || echo "$out"
check_match "up: server の起動引数は元の手順と同じ" \
    "INSTALL_K3S_EXEC=server --disable=traefik --disable=servicelb sh " "$(calls)"
args="$(helm_args k3s-overflow)"
for want in "githubConfigUrl=https://github.com/ousiassllc" "githubConfigSecret=k3s-overflow-github-app" \
    "runnerScaleSetName=k3s-overflow" "runnerGroup=k3s-overflow" \
    'scaleSetLabels=["self-hosted","Linux","X64"]' "maxRunners=0" \
    'template.spec.containers[0].resources={"requests":{"cpu":"1","memory":"2Gi"}}' \
    'template.spec.initContainers[2].resources={"requests":{"cpu":"500m","memory":"1Gi"}}'; do
    check_match "up: helm の値 ${want}" "$want" "$args"
done
manifest="$(cat "$STATE/manifest")"
check_match "up: controller の対象と上限" '{ name: MAX_RUNNERS, value: "6" }' "$manifest"
check_match "up: controller の名前は gtune の既存と同じ" "name: k3s-overflow-controller" "$manifest"
check_match "up: controller は自分の runner を数えない" '"k3s-,k3s-overflow-"' "$manifest"
check_match "up: controller は元の commit の tag" "image: k3s-overflow-controller:${sha:0:12}" "$manifest"
check_no_match "up: 置換漏れが無い" "__" "$manifest"
image_ref="dotfiles.build-ref=${sha}-$(cksum <"$DOTFILES_DIR/k3s-runner/Dockerfile" | cut -d' ' -f1)"
check_match "up: runner イメージに commit と dotfiles 側の Dockerfile の印" \
    "label docker.io/library/gke-arc-runner:local io.cri-containerd.pinned=pinned ${image_ref}" "$(calls)"
check_match "up: 手順の元は base として作る" "--target arc -t gke-arc-runner:local-base $fixture" "$(calls)"
check_match "up: base に dotfiles 側のツールを足して runner イメージにする" \
    "docker build --build-arg BASE=gke-arc-runner:local-base -t gke-arc-runner:local -f $DOTFILES_DIR/k3s-runner/Dockerfile" "$(calls)"

echo 4 >"$STATE/ars.k3s-overflow.max" # controller が開けている状態
: >"$LOG"
run up
check_eq "up 2 回目: 成功する" 0 "$rc"
check_eq "up 2 回目: installer を再実行しない" 0 "$(count INSTALL_K3S_EXEC)"
check_eq "up 2 回目: ビルドしない" 0 "$(count '^docker build')"
check_match "up 2 回目: controller が書いた容量を保つ" "maxRunners=4" "$(helm_args k3s-overflow)"

# dotfiles 側の Dockerfile が違う版で作ったイメージは作り直す
echo "docker.io/library/gke-arc-runner:local type sha256:x 1GiB linux/amd64 dotfiles.build-ref=${sha}-0" >"$STATE/images"
: >"$LOG"
run up
check_eq "dotfiles 側の Dockerfile が変われば作り直す" 1 "$(count '^docker build --build-arg BASE=')"

: >"$LOG"
run up SCALE_SET_LABELS=a
check_eq "ラベル違いは拒否" 1 "$rc"
check_eq "ラベル違いでは helm を変えない" 0 "$(count '^helm upgrade')"
run up GITHUB_ORG=other
check_eq "org 違いは拒否" 1 "$rc"
check_eq "org 違いでは helm を変えない" 0 "$(count '^helm upgrade')"

# 2 つ目の scale set（ラベル無し）
: >"$LOG"
run up SCALE_SET_NAME=k3s-canary SCALE_SET_LABELS= RUNNER_MODE=always MAX_RUNNERS=1
check_eq "2 つ目の scale set: 成功する" 0 "$rc"
check_match "明示した空のラベルは []" "scaleSetLabels=[]" "$(helm_args k3s-canary)"
check_match "2 つ目は別の Secret" "githubConfigSecret=k3s-canary-github-app" "$(helm_args k3s-canary)"
check_match "2 つ目は always の上限" "maxRunners=1" "$(helm_args k3s-canary)"
check_no_match "2 つ目は 1 つ目の controller を消さない" "delete deployment k3s-overflow-controller" "$(calls)"

: >"$LOG"
run uninstall CONFIRM=yes
check_eq "uninstall: scale set が残れば拒否" 1 "$rc"
check_eq "uninstall: 拒否したら何も消さない" 0 "$(count '^sudo')"
: >"$LOG"
run uninstall
check_eq "uninstall: CONFIRM なしは拒否" 1 "$rc"
check_eq "uninstall: CONFIRM なしは何もしない" "" "$(calls)"

# overflow → always
: >"$LOG"
run up RUNNER_MODE=always
check_eq "overflow → always: 成功する" 0 "$rc"
check_match "overflow → always: 上限を書く" "maxRunners=6" "$(helm_args k3s-overflow)"
order="$(grep -n -e 'delete deployment k3s-overflow-controller' -e '^helm upgrade --install k3s-overflow ' "$LOG" | cut -d: -f2- | cut -c1-4 | tr '\n' ' ')"
check_eq "overflow → always: controller を消してから容量を書く" "k3s  helm " "$order"

# stop: 割り当て済みで未開始のジョブがある
: >"$LOG"
: >"$STATE/deploy.k3s-overflow-controller"
echo 2 >"$STATE/ers"
run stop STUB_DRAIN_NAME=k3s-overflow
check_eq "stop: 成功する" 0 "$rc"
[[ "$rc" == 0 ]] || echo "$out"
check_match "stop: controller を 0 にする" "scale deployment k3s-overflow-controller --replicas=0" "$(calls)"
check_eq "stop: 容量は割り当て数に下げ、全部始まってから 0" "patch max=2 started=1|patch max=0 started=2|" \
    "$(grep '^patch' "$LOG" | tr '\n' '|')"

rm -f "$STATE/ers"
: >"$LOG"
run remove FORCE=yes
check_eq "remove: 成功する" 0 "$rc"
check_match "remove: release を消す" "helm uninstall k3s-overflow --namespace arc-runners --wait" "$(calls)"
check_match "remove: Secret を消す" "delete secret k3s-overflow-github-app" "$(calls)"
check_no_match "remove: 他の scale set と ARC は残す" "helm uninstall k3s-canary" "$(calls)"
: >"$LOG"
run remove
check_eq "remove: 入っていなければ成功" 0 "$rc"
check_match "remove: 入っていないと知らせる" "入っていません" "$out"

# 全部外した後の uninstall
run remove SCALE_SET_NAME=k3s-canary FORCE=yes
: >"$LOG"
run uninstall CONFIRM=yes
check_eq "uninstall: 成功する" 0 "$rc"
check_match "uninstall: k3s の uninstall script" "sudo ${K3S_BIN_DIR}/k3s-uninstall.sh" "$(calls)"
check_match "uninstall: キャッシュも消す" "sudo rm -rf /var/lib/arc-cache" "$(calls)"

# --- PROFILE=ol ---------------------------------------------------------------------
new_machine ol
run up PROFILE=ol
check_eq "ol: 成功する" 0 "$rc"
[[ "$rc" == 0 ]] || echo "$out"
check_match "ol: server の起動引数" \
    "INSTALL_K3S_EXEC=server --disable=traefik --disable=servicelb --node-ip=100.64.0.2 --flannel-iface=tailscale0 --kubelet-arg=system-reserved=cpu=1,memory=1536Mi sh " "$(calls)"
args="$(helm_args k3s-ol)"
for want in "runnerGroup=k3s-ol" "maxRunners=5" \
    'template.spec.containers[0].resources={"requests":{"cpu":"3","memory":"3Gi"}}' \
    'template.spec.initContainers[2].resources={"requests":{"cpu":"1","memory":"1Gi"}}'; do
    check_match "ol: helm の値 ${want}" "$want" "$args"
done
check_eq "ol: controller を入れない" 0 "$(count 'Dockerfile.controller')"
check_match "ol: userns の制限をノードで外す" "sudo sysctl -q -e -p ${K3S_SYSCTL_DIR}/99-k3s-runner.conf" "$(calls)"
run render PROFILE=ol MAX_RUNNERS=2
check_match "コマンドラインは PROFILE より優先" "maxRunners=2" "$out"
: >"$LOG"
run up PROFILE=ol STUB_EXTRA_NODE=agent1 STUB_NODE_WITHOUT_IMAGE=agent1
check_eq "イメージの無いノードがあれば拒否" 1 "$rc"
check_match "無いノード名を出す" "agent1" "$out"
check_eq "イメージの無いノードがあれば helm を変えない" 0 "$(count '^helm upgrade')"

# Default group は明示しない限り立てない（取り外しは止めない）
new_machine default_group
for group in Default default; do
    run up PROFILE=ol "RUNNER_GROUP=${group}"
    check_eq "${group} group は拒否" 1 "$rc"
done
check_match "拒否したら外し方を出す" "K3S_ALLOW_DEFAULT_GROUP=yes" "$out"
check_eq "Default group の拒否は何も入れない" "" "$(calls)"
run up PROFILE=ol RUNNER_GROUP=Default K3S_ALLOW_DEFAULT_GROUP=yes
check_eq "明示すれば Default group で立てる" 0 "$rc"
check_match "明示しても警告する" "WARNING: Default group" "$out"
check_match "明示した Default group を渡す" "runnerGroup=Default" "$(helm_args k3s-ol)"
run remove PROFILE=ol RUNNER_GROUP=Default FORCE=yes
check_eq "Default group でも取り外せる" 0 "$rc"

# render は controller も出し、クラスタには触れない
new_machine render
run render
check_eq "render: 成功する" 0 "$rc"
check_match "render: controller の manifest" "kind: Deployment" "$out"
check_eq "render: kubectl を呼ばない" 0 "$(count '^k3s')"
new_machine default_node
run up
check_eq "既定ではノードの sysctl を変えない" 0 "$(count 'sysctl')"

# 固定 commit の取得
new_machine source
run render RUNNER_SOURCE_DIR=
check_eq "source: 成功する" 0 "$rc"
check_match "source: 固定 commit を取得" \
    "fetch -q --depth 1 https://github.com/ousiassllc/gke-selfhosted-runners.git 65f77f0a287deae0defc823da820a25e79e4b276" "$(calls)"
: >"$LOG"
run render RUNNER_SOURCE_DIR=
check_eq "source: 2 回目は取得しない" 0 "$(count ' fetch ')"

# --- agent --------------------------------------------------------------------------
new_machine agent
secret=K10-SECRET-TOKEN-VALUE
echo "$secret" >"$tmp/agent/token"
run agent PROFILE=ol K3S_URL=https://100.64.0.1:6443 K3S_TOKEN_FILE="$tmp/agent/token"
check_eq "agent: 成功する" 0 "$rc"
[[ "$rc" == 0 ]] || echo "$out"
check_match "agent: 起動引数" \
    "INSTALL_K3S_EXEC=agent --node-ip=100.64.0.2 --flannel-iface=tailscale0 --kubelet-arg=system-reserved=cpu=500m,memory=768Mi sh " "$(calls)"
check_match "agent: token はパスで渡す" "K3S_TOKEN_FILE=/etc/rancher/k3s/agent-token" "$(calls)"
check_match "agent: runner イメージをビルド" \
    "docker build --build-arg BASE=gke-arc-runner:local-base -t gke-arc-runner:local " "$(calls)"
check_no_match "agent: token の中身はどこにも出ない" "$secret" "$(calls)$out"
# 参加後は token の複製を消すので、再実行は K3S_URL / token 無しで通る
rm "$tmp/agent/token"
: >"$LOG"
run agent PROFILE=ol
check_eq "agent: 参加済みなら token 無しで再実行できる" 0 "$rc"
check_eq "agent: 再実行で installer を呼ばない" 0 "$(count 'INSTALL_K3S_EXEC')"
: >"$LOG"
run agent PROFILE=ol STUB_K3S_BROKEN=1
check_eq "起動できない k3s は失敗にする" 1 "$rc"
check_eq "起動できない k3s の起動引数を installer で書き換えない" 0 "$(count 'INSTALL_K3S_EXEC')"

# --- ARC を入れる前（k3s だけ）の remove / status -------------------------------------
new_machine server_only
run server
run remove
check_eq "remove: ARC が無ければ成功する" 0 "$rc"
check_match "remove: ARC が無ければ未導入と表示" "入っていません" "$out"
run status
check_eq "status: ARC が無くても成功する" 0 "$rc"

# --- uninstall が途中で失敗した後の remove --------------------------------------------
new_machine stuck
run up
rm "$STATE/release.k3s-overflow"
: >"$STATE/stuck.k3s-overflow"
: >"$LOG"
run remove FORCE=yes
check_eq "remove: 後始末が未完了なら失敗する" 1 "$rc"
check_eq "remove: 後始末が未完了なら Secret を消さない" 0 "$(count 'delete secret')"

# release は残っているが削除中: drain せず、Secret も残す
new_machine deleting
run up
echo 2027-01-01T00:00:00Z >"$STATE/ars.k3s-overflow.deleting"
echo 4 >"$STATE/ars.k3s-overflow.max" # 容量が開いていれば、drain すると patch が記録される
: >"$LOG"
run remove
check_eq "remove: 削除中の scale set があれば失敗する" 1 "$rc"
check_eq "remove: 削除中の scale set は drain しない" 0 "$(count '^patch')"
check_eq "remove: 削除中の scale set の Secret を消さない" 0 "$(count 'delete secret')"

# --- 拒否は副作用の前 ---------------------------------------------------------------
new_machine invalid
for bad in SCALE_SET_NAME=Bad_Name MAX_RUNNERS=0 MAX_RUNNERS=100 RUNNER_MODE=x RUNNER_CPU=1x RUNNER_MEMORY=2G \
    'SCALE_SET_LABELS=a,,b' GITHUB_ORG=a/b 'RUNNER_GROUP=a,b' 'RUNNER_GROUP=Default ' RUNNER_GROUP=null \
    K3S_ALLOW_DEFAULT_GROUP=1 PROFILE=none STUB_UID=0; do
    run up "$bad"
    check_eq "不正な値を拒否: ${bad}" 1 "$rc"
done
check_eq "不正な値では何も呼ばない" "" "$(calls)"

rm "$ARC_HOME/private-key.pem"
run up
check_eq "App の鍵が無ければ拒否" 1 "$rc"
check_eq "App の鍵が無ければ何も入れない" "" "$(calls)"

new_machine structure
cp -R "$fixture" "$tmp/structure/src"
sed 's/- name: dind$/- name: extra/' "$fixture/arc/values.yaml" >"$tmp/structure/src/arc/values.yaml"
run up RUNNER_SOURCE_DIR="$tmp/structure/src"
check_eq "values の並びが違えば拒否" 1 "$rc"
check_eq "values の並びが違えば何も入れない" 0 "$(count '^sudo')"

leaks="$(cat "$tmp"/*/calls.log | grep LEAK || true)"
check_eq "想定外の sudo が無い" "" "$leaks"

exit "$fail"
