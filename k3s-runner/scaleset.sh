# shellcheck shell=bash
# scale set 側の処理（ARC controller・Secret・scale set・overflow controller）。source して使う。

CHARTS=oci://ghcr.io/actions/actions-runner-controller-charts

# load_credentials: APP_ID / APP_INSTALLATION_ID を設定する。k3s を入れる前に呼ぶ。
load_credentials() {
    local env_file="${ARC_HOME}/app.env"
    APP_ID="$K3S_GITHUB_APP_ID"
    APP_INSTALLATION_ID="$K3S_GITHUB_APP_INSTALLATION_ID"
    if [ -r "$env_file" ]; then
        [ -n "$APP_ID" ] || APP_ID="$(sed -n 's/^GITHUB_APP_ID=//p' "$env_file" | tail -n 1)"
        [ -n "$APP_INSTALLATION_ID" ] ||
            APP_INSTALLATION_ID="$(sed -n 's/^GITHUB_APP_INSTALLATION_ID=//p' "$env_file" | tail -n 1)"
    fi
    [[ "$APP_ID" =~ ^[0-9]+$ ]] || die "GitHub App の ID がありません（make k3s-runner-app か K3S_GITHUB_APP_ID）"
    [[ "$APP_INSTALLATION_ID" =~ ^[0-9]+$ ]] ||
        die "GitHub App の installation ID がありません（App を org に install するか K3S_GITHUB_APP_INSTALLATION_ID）"
    [ -r "$K3S_GITHUB_APP_KEY_FILE" ] || die "GitHub App の秘密鍵がありません: ${K3S_GITHUB_APP_KEY_FILE}"
}

# helm は CRD を更新しないので、ARC_VERSION はその場で変えない。check_chart_versions <namespace/release>...
check_chart_versions() {
    local release chart
    for release in "$@"; do
        chart="$(helm_run list --namespace "${release%/*}" --filter "^${release#*/}\$" -o yaml | sed -n 's/^[- ]*chart: //p')"
        [ -z "$chart" ] || [[ "$chart" == *"-${ARC_VERSION}" ]] ||
            die "${release#*/} は ${chart} で入っています（固定版は ${ARC_VERSION}）。先に取り外してください（docs/k3s-runner.md）"
    done
}

# labels は scale set の作成時にしか GitHub へ送られないので、違っていれば変えずに止める。
check_installed_scale_set() {
    local url labels
    arc_crd_exists || return 0
    url="$(ars_field '{.spec.githubConfigUrl}')"
    [ -n "$url" ] || return 0
    labels="$(ars_field '{.spec.runnerScaleSetLabels}')"
    [ "$url" = "https://github.com/${GITHUB_ORG}" ] && [ "${labels:-[]}" = "$LABELS_JSON" ] ||
        die "${SCALE_SET_NAME} は別の設定で入っています（${url} ${labels:-[]}）。先に make k3s-runner-remove を実行してください"
}

# kubelet が持つイメージ一覧に runner のイメージがあることを、全ノードで確かめる。
check_node_images() {
    local attempt node names missing nodes
    for attempt in $(seq 1 30); do
        missing=""
        nodes="$(kube get nodes -o name)"
        for node in $nodes; do
            names="$(kube get "$node" -o 'jsonpath={.status.images[*].names[*]}')"
            [[ " ${names} " == *" docker.io/library/${RUNNER_IMAGE} "* ]] || missing="${missing} ${node#node/}"
        done
        [ -n "$missing" ] || return 0
        sleep "${K3S_POLL_SECONDS:-3}"
    done
    die "${RUNNER_IMAGE} が無いノードがあります（${attempt} 回確認）:${missing}。そのノードで make k3s-image を実行してください"
}

# scale_set_values <maxRunners>: install と render で同じ引数を VALUES に組み立てる。
scale_set_values() {
    VALUES=(
        -f "${SRC}/arc/values.yaml"
        --set-string "githubConfigUrl=https://github.com/${GITHUB_ORG}"
        --set-string "githubConfigSecret=${SECRET}"
        --set-string "runnerScaleSetName=${SCALE_SET_NAME}"
        --set-string "runnerGroup=${RUNNER_GROUP}"
        --set-json "scaleSetLabels=${LABELS_JSON}"
        --set-json "minRunners=0"
        --set-json "maxRunners=${1}"
        --set-json "template.spec.containers[0].resources={\"requests\":{\"cpu\":\"${RUNNER_CPU}\",\"memory\":\"${RUNNER_MEMORY}\"}}"
        --set-json "template.spec.initContainers[2].resources={\"requests\":{\"cpu\":\"${DIND_CPU}\",\"memory\":\"${DIND_MEMORY}\"}}"
    )
}

# render_controller <image>
render_controller() {
    sed -e "s|__NAME__|${SCALE_SET_NAME}|g" -e "s|__ORG__|${GITHUB_ORG}|g" \
        -e "s|__MAX_RUNNERS__|${MAX_RUNNERS}|g" -e "s|__IMAGE__|${1}|g" \
        "${K3S_RUNNER_DIR}/overflow-controller.yaml"
}

# Pod が消える前に容量を書くと、controller が終了処理で上書きするので、消えるまで待つ。
delete_controller() {
    kube -n arc-runners delete deployment "$CONTROLLER" --ignore-not-found --cascade=foreground
    wait_controller_gone
    kube -n arc-runners delete rolebinding,role,serviceaccount "$CONTROLLER" --ignore-not-found
}

# 起動した listener は、App の認証・runner group・ラベルが受け付けられた印。
wait_listener() {
    local attempt phases
    for attempt in $(seq 1 60); do
        phases="$(kube -n arc-systems get pods -l "actions.github.com/scale-set-name=${SCALE_SET_NAME}" \
            -o 'jsonpath={.items[*].status.phase}' 2>/dev/null || true)"
        if grep -qw Running <<<"$phases"; then
            kube -n arc-systems get pods
            return 0
        fi
        sleep "${K3S_POLL_SECONDS:-3}"
    done
    die "${SCALE_SET_NAME} の listener が起動しません（${attempt} 回確認）: KUBECONFIG=${KUBECONFIG_FILE} k3s kubectl -n arc-systems logs deploy/arc-gha-rs-controller
runner group ${RUNNER_GROUP} が org ${GITHUB_ORG} に無いと起動しません（先に作る: docs/k3s-runner.md）。
同じ scale set 名を別のクラスタが使っていると session が競合します（このマシンの SCALE_SET_NAME を変えてください。このまま make k3s-runner-remove をすると、共有している GitHub 側の scale set が消えます）"
}

apply_controller() {
    local attempt logs
    render_controller "$CONTROLLER_IMAGE" | kube apply -f -
    kube -n arc-runners rollout status "deployment/${CONTROLLER}" --timeout=180s
    # Running だけでは足りない。判定のログは App の鍵・GitHub・RBAC がすべて通った印。
    for attempt in $(seq 1 30); do
        logs="$(kube -n arc-runners logs "deployment/${CONTROLLER}" 2>/dev/null || true)"
        if [[ "$logs" == *'"event":"decision"'* ]]; then
            printf '%s\n' "$logs" | tail -n 1
            return 0
        fi
        sleep "${K3S_POLL_SECONDS:-3}"
    done
    printf '%s\n' "$logs" | tail -n 5 >&2
    die "controller が判定を出しません（${attempt} 回確認）: KUBECONFIG=${KUBECONFIG_FILE} k3s kubectl -n arc-runners logs deployment/${CONTROLLER}"
}

install_scale_set() {
    local max="$MAX_RUNNERS"
    ensure_helm
    check_chart_versions arc-systems/arc "arc-runners/${SCALE_SET_NAME}"

    helm_run upgrade --install arc "${CHARTS}/gha-runner-scale-set-controller" --version "$ARC_VERSION" \
        --namespace arc-systems --create-namespace --wait

    kube create namespace arc-runners --dry-run=client -o yaml | kube apply -f -
    # 鍵はファイルから pipe で Secret へ（argv にも出力にも出ない）。server-side apply は注釈にも残さない。
    kube -n arc-runners create secret generic "$SECRET" \
        --from-literal=github_app_id="$APP_ID" \
        --from-literal=github_app_installation_id="$APP_INSTALLATION_ID" \
        --from-file=github_app_private_key="$K3S_GITHUB_APP_KEY_FILE" \
        --dry-run=client -o yaml | kube apply --server-side -f -

    if [ "$RUNNER_MODE" = overflow ]; then
        # 容量は controller のもの。0 を書くと、割り当て済みで未開始のジョブの runner が無くなる。
        max="$(ars_field '{.spec.maxRunners}')"
        max="${max:-0}"
    else
        delete_controller
    fi
    scale_set_values "$max"
    helm_run upgrade --install "$SCALE_SET_NAME" "${CHARTS}/gha-runner-scale-set" --version "$ARC_VERSION" \
        --namespace arc-runners "${VALUES[@]}" --force-conflicts
    wait_listener
    [ "$RUNNER_MODE" != overflow ] || apply_controller
    log "OK: ${SCALE_SET_NAME} を導入しました（${RUNNER_MODE}）"
}

render() {
    local max="$MAX_RUNNERS" sha
    [ "$RUNNER_MODE" != overflow ] || max=0
    ensure_helm
    scale_set_values "$max"
    helm_run template "$SCALE_SET_NAME" "${CHARTS}/gha-runner-scale-set" --version "$ARC_VERSION" \
        --namespace arc-runners "${VALUES[@]}"
    [ "$RUNNER_MODE" = overflow ] || return 0
    sha="$(source_sha)"
    printf -- '---\n'
    render_controller "k3s-overflow-controller:${sha:0:12}"
}

status() {
    if [ ! -r "$KUBECONFIG_FILE" ] || ! command -v k3s >/dev/null 2>&1; then
        echo "このノードに server の k3s はありません（k3s: $(systemctl is-active k3s || true) / k3s-agent: $(systemctl is-active k3s-agent || true)）"
        return 0
    fi
    kube get nodes
    arc_crd_exists || return 0
    kube -n arc-systems get pods
    kube -n arc-runners get autoscalingrunnersets,ephemeralrunners,deployments,pods
}

cleanup_pending() {
    echo "${SCALE_SET_NAME} の ARC の後始末が終わっていません（GitHub 側の登録を消すための Secret は残しました）。終わってから再実行してください: KUBECONFIG=${KUBECONFIG_FILE} k3s kubectl -n arc-systems logs deploy/arc-gha-rs-controller"
}

remove() {
    local release="" deleting
    if ! command -v k3s >/dev/null 2>&1 || [ ! -r "$KUBECONFIG_FILE" ]; then
        echo "${SCALE_SET_NAME} は入っていません（このマシンに server の k3s がありません）"
        return 0
    fi
    ensure_source
    ensure_helm
    release="$(helm_run list --namespace arc-runners --filter "^${SCALE_SET_NAME}\$" -q)"
    if ars_exists; then
        # release だけ消えた状態（uninstall の途中の失敗）。ARC の後始末には Secret が要るので消さない。
        # 一度変数に受ける（条件の中で呼ぶと、kubectl の失敗が「削除中でない」になる）。
        deleting="$(ars_field '{.metadata.deletionTimestamp}')"
        [ -n "$release" ] && [ -z "$deleting" ] || die "$(cleanup_pending)"
        [ "$FORCE" = yes ] || drain
    elif [ -z "$release" ]; then
        echo "${SCALE_SET_NAME} は入っていません"
    fi
    delete_controller
    [ -z "$release" ] || helm_run uninstall "$SCALE_SET_NAME" --namespace arc-runners --wait
    ! ars_exists || die "$(cleanup_pending)"
    kube -n arc-runners delete secret "$SECRET" --ignore-not-found
}
