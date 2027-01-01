# shellcheck shell=bash
# ジョブを失わずに scale set を閉じる（元の arc/stop-overflow.sh と同じ手順。always mode にも使える）。
# controller を止め、割り当て済みのジョブがすべて runner で動くまで容量をその数に保ち、閉じて終了を待つ。
# 何度実行してもよく、途中で失敗した停止の続きからも進む。source して使う。

# 生きている listener は long poll（約 50 秒）ごとに件数を出す。その 2 倍待って runner がそろわなければ出ていない。
STUCK_POLLS=12

drain_sleep() { sleep "${K3S_POLL_SECONDS:-10}"; }

# assigned: listener が runner を求めているジョブの数。
assigned() {
    local n
    n="$(kube -n arc-runners get ephemeralrunnerset "$SCALE_SET_NAME" --ignore-not-found -o 'jsonpath={.spec.replicas}')"
    echo "${n:-0}"
}

# count_runners: LIVE（ジョブを受けられる・実行中の runner）と STARTED（うちジョブのあるもの。ARC は消さない）。
count_runners() {
    local list name phase job
    list="$(kube -n arc-runners get ephemeralrunners -o 'jsonpath={range .items[*]}{.metadata.name}{"|"}{.status.phase}{"|"}{.status.jobId}{"\n"}{end}')"
    LIVE=0 STARTED=0
    while IFS='|' read -r name phase job; do
        [[ "$name" == "${SCALE_SET_NAME}-runner-"* ]] || continue
        case "$phase" in Succeeded | Failed | Outdated) continue ;; esac
        LIVE=$((LIVE + 1))
        [ -z "$job" ] || STARTED=$((STARTED + 1))
    done <<<"$list"
}

set_capacity() {
    kube -n arc-runners patch autoscalingrunnerset "$SCALE_SET_NAME" --type merge -p "{\"spec\":{\"maxRunners\":$1}}" >/dev/null
}

# listener_jobs <容量>: その容量で動く listener の最後の報告にある、GitHub 側のジョブ数。EphemeralRunnerSet は
# 容量で頭打ちになり、新しい listener が報告するまで古い数が残るので、全部は分からない。
listener_jobs() {
    local attempt line
    local max_re="[ ,]\"?max\"?[=:]${1}([^0-9]|\$)" job_re='"assigned job"[=:]([0-9]+)'
    for attempt in $(seq 1 30); do
        drain_sleep
        # 生きている listener は 1 分に 1 回は件数を出す。それより古い行は信じない。
        line="$(kube -n arc-systems logs -l "actions.github.com/scale-set-name=${SCALE_SET_NAME}" --tail=200 --since=120s 2>/dev/null |
            grep -F 'Calculated target runner count' | tail -n 1 || true)"
        if [[ "$line" =~ $max_re && "$line" =~ $job_re ]]; then
            echo "${BASH_REMATCH[1]}"
            return 0
        fi
    done
    die "listener が容量 ${1} で報告しません（${attempt} 回確認）。ジョブが残っているかもしれません: KUBECONFIG=${KUBECONFIG_FILE} k3s kubectl -n arc-systems logs -l actions.github.com/scale-set-name=${SCALE_SET_NAME}"
}

# ARC は listener の新しい報告を待つ間は runner を作らない。作り直した listener はすぐ報告する。
restart_listener() {
    echo "runner がそろわないので listener を作り直します"
    kube -n arc-systems delete pod -l "actions.github.com/scale-set-name=${SCALE_SET_NAME}"
}

drain() {
    local deployment current jobs asked attempt i stuck=0 restarts=0 shown=""
    local check="確認: KUBECONFIG=${KUBECONFIG_FILE} k3s kubectl -n arc-systems logs deploy/arc-gha-rs-controller"
    ars_exists || die "${SCALE_SET_NAME} は入っていません"
    deployment="$(kube -n arc-runners get deployment "$CONTROLLER" --ignore-not-found -o name)"
    [ -z "$deployment" ] || kube -n arc-runners scale deployment "$CONTROLLER" --replicas=0
    # 動いている controller は scale set をまた開ける。
    wait_controller_gone

    while :; do
        current="$(ars_field '{.spec.maxRunners}')"
        count_runners
        if [ "$current" = 0 ]; then
            jobs="$(listener_jobs 0)"
        else
            jobs="$(assigned)"
            # 0 は、この容量の報告がまだ無いだけのことがある（前の停止が失敗した後など）。
            [ "$jobs" != 0 ] || jobs="$(listener_jobs "$current")"
        fi
        if [ "${jobs} ${STARTED}" != "$shown" ]; then
            shown="${jobs} ${STARTED}"
            echo "待機中: 割り当て済み ${jobs} 件、うち実行中 ${STARTED} 件"
        fi
        if [ "$jobs" -le "$STARTED" ]; then
            # 割り当て済みはすべて実行中: 閉じても runner は消えず、新しいジョブも入らない。
            stuck=0 restarts=0
            if [ "$current" != 0 ]; then
                set_capacity 0
                continue
            fi
            [ "$jobs" != 0 ] || break
        elif [ "$current" = 0 ] && [ "$stuck" -lt "$STUCK_POLLS" ]; then
            # 終わったばかりの runner は listener が数え直す前に消える。続く不足だけがジョブ。
            stuck=$((stuck + 1))
            continue # listener_jobs が待った
        elif [ "$current" = 0 ]; then
            echo "閉じた scale set に割り当て済み ${jobs} 件が実行されていないので、その分だけ開けます"
            stuck=0
            set_capacity "$jobs"
            # 新しい容量の報告が出るまで、replicas 0 はジョブが無いことを意味しない。
            for attempt in 1 2 3; do
                asked=0
                for i in $(seq 1 "$STUCK_POLLS"); do
                    asked="$(assigned)"
                    [ "$asked" = 0 ] || break
                    drain_sleep
                done
                [ "$asked" = 0 ] || break
                [ "$attempt" -lt 3 ] || die "${jobs} 件が割り当て済みですが EphemeralRunnerSet が runner を求めません（${i} 回確認）。容量は ${jobs} のままです。${check}"
                restart_listener
            done
            continue
        else
            # 持っている数より下げると runner を失い、上げると新しいジョブが入る。
            [ "$current" = "$jobs" ] || set_capacity "$jobs"
            if [ "$LIVE" -ge "$jobs" ]; then
                stuck=0 restarts=0
            else
                stuck=$((stuck + 1))
            fi
            if [ "$stuck" -ge "$STUCK_POLLS" ]; then
                [ "$restarts" -lt 3 ] || die "listener を ${restarts} 回作り直しても runner がそろいません。容量は ${jobs} のままです。${check}"
                restart_listener
                stuck=0 restarts=$((restarts + 1))
            fi
        fi
        drain_sleep
    done
    echo "OK: ${SCALE_SET_NAME} を止めました（ジョブなし・容量 0）。再開は同じ変数で make k3s-runner"
}
