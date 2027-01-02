# shellcheck shell=bash
# k3s-runner.sh の共通部分（設定の読み込み・検証、固定版の取得、kubectl / helm）。source して使う。
# macOS の bash 3.2 でもテストが動く書き方にする（空の配列は ${a[@]+"${a[@]}"} で展開する）。

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}
log() { printf '==> %s\n' "$*"; }

# 優先順位は「環境変数 / make のコマンドライン > PROFILE > 既定値」。`${VAR=値}` は未設定のときだけ入れる
# ので、明示した空（SCALE_SET_LABELS= など）は上書きされない。
load_config() {
    if [ -n "${PROFILE:-}" ]; then
        [[ "$PROFILE" =~ ^[A-Za-z0-9_-]+$ ]] || die "PROFILE は英数字と _ - だけです: ${PROFILE}"
        local file="${K3S_RUNNER_DIR}/profiles/${PROFILE}.env"
        [ -f "$file" ] || die "PROFILE が見つかりません: ${file}"
        # shellcheck source=/dev/null
        . "$file"
    fi
    : "${SCALE_SET_NAME=k3s-overflow}"
    : "${RUNNER_GROUP=k3s-overflow}"
    : "${K3S_ALLOW_DEFAULT_GROUP=}"
    : "${RUNNER_MODE=overflow}"
    : "${MAX_RUNNERS=6}"
    : "${RUNNER_CPU=1}" "${RUNNER_MEMORY=2Gi}"
    : "${DIND_CPU=500m}" "${DIND_MEMORY=1Gi}"
    : "${GITHUB_ORG=ousiassllc}"
    : "${SCALE_SET_LABELS=self-hosted,Linux,X64}"
    : "${K3S_FLANNEL_IFACE=}" "${K3S_NODE_IP=}" "${K3S_SERVER_RESERVED=}" "${K3S_AGENT_RESERVED=}"
    : "${K3S_ALLOW_USERNS=}" "${K3S_URL=}" "${K3S_TOKEN_FILE=}"
    : "${ARC_HOME=${HOME}/.config/arc-k3s-test}"
    : "${RUNNER_SOURCE_REPO=ousiassllc/gke-selfhosted-runners}"
    : "${RUNNER_SOURCE_REF=65f77f0a287deae0defc823da820a25e79e4b276}"
    : "${RUNNER_SOURCE_DIR=}"
    : "${K3S_GITHUB_APP_ID=}" "${K3S_GITHUB_APP_INSTALLATION_ID=}"
    : "${K3S_GITHUB_APP_KEY_FILE=${ARC_HOME}/private-key.pem}"
    : "${APP_NAME=}" "${FORCE=}" "${CONFIRM=}"
}

# match <変数名> <正規表現>
match() {
    [[ "${!1}" =~ $2 ]] || die "${1} の値が不正です: '${!1}'"
}

# 副作用の前にまとめて検証する。値は helm の引数・YAML・k3s の起動引数に入る。
validate_config() {
    local label rest
    match SCALE_SET_NAME '^[a-z0-9]([a-z0-9-]{0,38}[a-z0-9])?$'
    # chart は runnerGroup を引用符なしで描画する。末尾の空白は落ち（"Default " が Default になる）、
    # null は YAML の null になって ARC が Default group を使うので、どちらも通さない。
    match RUNNER_GROUP '^[A-Za-z0-9]([A-Za-z0-9._ -]*[A-Za-z0-9._-])?$'
    [[ ! "$RUNNER_GROUP" =~ ^[Nn][Uu][Ll][Ll]$ ]] || die "RUNNER_GROUP の値が不正です: '${RUNNER_GROUP}'"
    match MAX_RUNNERS '^[1-9][0-9]?$'
    match RUNNER_MODE '^(overflow|always)$'
    match RUNNER_CPU '^[0-9]+m?$'
    match DIND_CPU '^[0-9]+m?$'
    match RUNNER_MEMORY '^[0-9]+(Mi|Gi)$'
    match DIND_MEMORY '^[0-9]+(Mi|Gi)$'
    match GITHUB_ORG '^[A-Za-z0-9-]+$'
    match K3S_FLANNEL_IFACE '^[A-Za-z0-9._-]*$'
    match K3S_NODE_IP '^[0-9.]*$'
    match K3S_ALLOW_USERNS '^(yes)?$'
    match K3S_ALLOW_DEFAULT_GROUP '^(yes)?$'
    match K3S_SERVER_RESERVED '^[A-Za-z0-9=.,-]*$'
    match K3S_AGENT_RESERVED '^[A-Za-z0-9=.,-]*$'
    match ARC_HOME '^/.'
    match RUNNER_SOURCE_REPO '^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$'
    [ -n "$RUNNER_SOURCE_DIR" ] || match RUNNER_SOURCE_REF '^[0-9a-f]{40}$'

    # LABELS_JSON: ARC の runnerScaleSetLabels を jsonpath で出した形と同じ（比較に使う）。
    LABELS_JSON=""
    rest="${SCALE_SET_LABELS:+${SCALE_SET_LABELS},}"
    while [ -n "$rest" ]; do
        label="${rest%%,*}"
        rest="${rest#*,}"
        [[ "$label" =~ ^[A-Za-z0-9._-]+$ ]] || die "SCALE_SET_LABELS の値が不正です: '${SCALE_SET_LABELS}'"
        LABELS_JSON="${LABELS_JSON:+${LABELS_JSON},}\"${label}\""
    done
    LABELS_JSON="[${LABELS_JSON}]"
    CONTROLLER="${SCALE_SET_NAME}-controller"
    # shellcheck disable=SC2034 # scaleset.sh が使う
    SECRET="${SCALE_SET_NAME}-github-app"
    KUBECONFIG_FILE="${ARC_HOME}/kubeconfig"
}

require_not_root() {
    [ "$(id -u)" -ne 0 ] || die "root では実行しないでください（必要な箇所だけ sudo を呼びます）"
}

require_linux_amd64() {
    [ "$(uname -s)" = Linux ] && [ "$(uname -m)" = x86_64 ] || die "x86_64 の Linux だけが対象です"
}

make_arc_home() {
    mkdir -p "$ARC_HOME"
    chmod 0700 "$ARC_HOME"
}

# download <url> <sha256> <dest>: digest が一致するまで実行も展開もしない。
download() {
    curl -fsSL --proto '=https' --tlsv1.2 --retry 3 -o "$3" "$1"
    printf '%s  %s\n' "$2" "$3" | sha256sum -c --quiet - || die "checksum が一致しません: ${1}"
}

# ensure_source: 手順の元（Dockerfile・values.yaml・版）を固定 commit で用意し、SRC と版の変数を設定する。
ensure_source() {
    if [ -n "$RUNNER_SOURCE_DIR" ]; then
        SRC="$RUNNER_SOURCE_DIR"
    else
        SRC="${ARC_HOME}/source"
        if [ ! -d "${SRC}/.git" ] || [ "$(git -C "$SRC" rev-parse --verify -q HEAD || true)" != "$RUNNER_SOURCE_REF" ]; then
            log "${RUNNER_SOURCE_REPO}@${RUNNER_SOURCE_REF} を取得します"
            make_arc_home
            mkdir -p "$SRC"
            git -C "$SRC" init -q
            git -C "$SRC" -c credential.helper= -c 'credential.helper=!gh auth git-credential' \
                fetch -q --depth 1 "https://github.com/${RUNNER_SOURCE_REPO}.git" "$RUNNER_SOURCE_REF"
            git -C "$SRC" checkout -q --detach FETCH_HEAD
        fi
    fi
    [ -f "${SRC}/arc/versions.env" ] || die "${SRC}/arc/versions.env がありません"
    # shellcheck source=/dev/null
    . "${SRC}/arc/versions.env"
}

source_sha() {
    git -C "$SRC" rev-parse HEAD || die "${SRC} の commit が分かりません（git の checkout が必要です）"
}

# index 指定の上書き（containers[0] / initContainers[2]）が指す先を、元の並びで確かめる。
check_values_structure() {
    local got
    got="$(awk '
        /^[^ #]/ || /^    [^ #]/ { sec = $1 }
        sec == "initContainers:" && /^      - / { i = i " " ($2 == "name:" ? $3 : "?") }
        sec == "containers:" && /^      - / { c = c " " ($2 == "name:" ? $3 : "?") }
        END { print "init:" i " containers:" c }
    ' "${SRC}/arc/values.yaml")"
    [ "$got" = "init: init-dirs init-dind-externals dind containers: runner" ] ||
        die "${SRC}/arc/values.yaml の構造が想定と違います（${got}）。この版には対応していません"
}

# ensure_helm: HELM に固定版の helm を設定する。無ければ一度だけ取得する。
ensure_helm() {
    HELM="${ARC_HOME}/bin/helm-${HELM_VERSION}"
    [ ! -x "$HELM" ] || return 0
    require_linux_amd64
    make_arc_home
    (
        tmp="$(mktemp -d)"
        trap 'rm -rf "$tmp"' EXIT
        download "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz" "$HELM_SHA256" "${tmp}/helm.tgz"
        tar -xzf "${tmp}/helm.tgz" -C "$tmp" linux-amd64/helm
        mkdir -p "${ARC_HOME}/bin"
        install -m 0755 "${tmp}/linux-amd64/helm" "$HELM"
    )
}

kube() {
    KUBECONFIG="$KUBECONFIG_FILE" k3s kubectl "$@"
}

helm_run() {
    KUBECONFIG="$KUBECONFIG_FILE" "$HELM" "$@"
}

require_kubeconfig() {
    [ -r "$KUBECONFIG_FILE" ] || die "${KUBECONFIG_FILE} がありません（server で make k3s-runner を先に実行してください）"
}

# ars_field <jsonpath>: 無ければ空。
ars_field() {
    kube -n arc-runners get autoscalingrunnerset "$SCALE_SET_NAME" --ignore-not-found -o "jsonpath=$1"
}

# ARC を入れる前は CRD が無く、AutoscalingRunnerSet の get は失敗する。
# if の条件で呼ぶと set -e が効かないので、確認できないことを「無い」にしない。
arc_crd_exists() {
    local crd
    crd="$(kube get crd autoscalingrunnersets.actions.github.com --ignore-not-found -o name)" ||
        die "ARC の CRD を確認できません"
    [ -n "$crd" ]
}

ars_exists() {
    local name
    arc_crd_exists || return 1
    name="$(kube -n arc-runners get autoscalingrunnerset "$SCALE_SET_NAME" --ignore-not-found -o name)" ||
        die "AutoscalingRunnerSet を確認できません"
    [ -n "$name" ]
}

wait_controller_gone() {
    local attempt pods
    for attempt in $(seq 1 30); do
        pods="$(kube -n arc-runners get pods -l "app.kubernetes.io/name=${CONTROLLER}" -o name)"
        [ -n "$pods" ] || return 0
        sleep "${K3S_POLL_SECONDS:-3}"
    done
    die "${CONTROLLER} の Pod が残っています（${attempt} 回確認）"
}
