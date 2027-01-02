# k3s + ARC の GitHub Actions runner

k3s に [ARC](https://github.com/actions/actions-runner-controller)（`gha-runner-scale-set`）を入れ、ジョブを 1 件ごとに作り直す Pod で実行する。Pod は runner と privileged の dind（docker daemon）。

手順の元（`Dockerfile`、`Dockerfile.controller`、`arc/values.yaml`、`arc/versions.env`、`arc/github_app.py`）は private の `ousiassllc/gke-selfhosted-runners` を固定 commit（`RUNNER_SOURCE_REF`）で `$ARC_HOME/source` に取得して使う。dotfiles にはコピーしない。k3s・ARC・Helm の版も `arc/versions.env` が決める。

runner イメージは、手順の元の `arc` stage の上に `k3s-runner/Dockerfile` で次のツールを足したもの。版は固定し、手順の元と同じ `fetch-release.sh` が GitHub の公開する sha256 と照合して入れる。

| ツール | 版 | 場所 |
| --- | --- | --- |
| [linterly](https://github.com/ousiassllc/Linterly) | 0.3.3（`LINTERLY_VERSION`） | `/usr/local/bin/linterly` |

> **実機では何も動かしていない。** `tests/k3s_runner_test.sh` はすべてスタブで確かめている。k3s の導入、2 ノード構成、Tailscale 越しの通信、ARC と GitHub の挙動は、この文書の手順を実行するまで未確認。

## 前提（すべてのノード）

- x86_64 の Linux。systemd、cgroup v2（`stat -fc %T /sys/fs/cgroup` が `cgroup2fs`）、`sudo`、`git`、`curl`
- sudo なしで使える docker（buildx 付き）
- `gh auth login` 済みで、`ousiassllc/gke-selfhosted-runners` を読める（`RUNNER_SOURCE_DIR` を指定するなら不要）
- root では実行しない（必要な箇所だけ sudo を呼ぶ）

## GitHub App

必要なのは server のノードだけ。権限は org の Self-hosted runners の Read and write。

- 作る: `make k3s-runner-app`（org の owner。`127.0.0.1:8976` で待つので、別のマシンのブラウザからは `ssh -L 8976:localhost:8976 <host>` を通す）。`$ARC_HOME` に `app.env` と `private-key.pem` ができる。名前が使用済みなら `APP_NAME=<名前>`
- 既にある App を使う: `app.env` と `private-key.pem` を `$ARC_HOME` に置く（mode 0600）。または `K3S_GITHUB_APP_ID` / `K3S_GITHUB_APP_INSTALLATION_ID` / `K3S_GITHUB_APP_KEY_FILE`

秘密鍵はリポジトリ、`.env`、Issue、チャットに貼らない。

## 変数

環境変数か `make VAR=値` で渡す。優先順位は「コマンドライン・環境変数 > `PROFILE` のファイル（`k3s-runner/profiles/<名前>.env`） > 既定値」。既定値は gtune の現行構成。

| 変数 | 既定値 | `PROFILE=ol` | 内容 |
| --- | --- | --- | --- |
| `SCALE_SET_NAME` | `k3s-overflow` | `k3s-ol` | scale set 名（`runs-on` にも使える） |
| `RUNNER_GROUP` | `k3s-overflow` | `k3s-ol` | runner group（先に作っておく） |
| `K3S_ALLOW_DEFAULT_GROUP` | 空 | 空 | `RUNNER_GROUP` が `Default`（大文字小文字は問わない）だと `k3s-runner` は何も入れずに止まる。`yes` で警告を出して続ける |
| `RUNNER_MODE` | `overflow` | `always` | `overflow` は既存の runner が全部 busy の間だけ受ける |
| `MAX_RUNNERS` | `6` | `5` | 同時の Pod 数（1..99） |
| `RUNNER_CPU` / `RUNNER_MEMORY` | `1` / `2Gi` | `3` / `3Gi` | runner の requests |
| `DIND_CPU` / `DIND_MEMORY` | `500m` / `1Gi` | `1` / `1Gi` | dind の requests |
| `GITHUB_ORG` | `ousiassllc` | `ousiassllc` | |
| `SCALE_SET_LABELS` | `self-hosted,Linux,X64` | 同じ | カンマ区切り。空（`SCALE_SET_LABELS=`）はラベル無し |
| `K3S_FLANNEL_IFACE` | 空 | `tailscale0` | Pod 間通信に使う interface |
| `K3S_NODE_IP` | 空 | 空 | 空で interface があれば、その最初の IPv4 |
| `K3S_SERVER_RESERVED` / `K3S_AGENT_RESERVED` | 空 | `cpu=1,memory=1536Mi` / `cpu=500m,memory=768Mi` | kubelet の `system-reserved` |
| `K3S_ALLOW_USERNS` | 空 | `yes` | `yes` はノードの `kernel.apparmor_restrict_unprivileged_userns` を 0 にする（`/etc/sysctl.d/99-k3s-runner.conf`。uninstall で削除し、値は再起動で戻る） |
| `K3S_URL` / `K3S_TOKEN_FILE` | | | agent の初回に必須 |
| `ARC_HOME` | `~/.config/arc-k3s-test` | | kubeconfig、App の鍵、helm、source |
| `RUNNER_SOURCE_REPO` / `RUNNER_SOURCE_REF` | 上記のリポジトリ / 固定の 40 桁 | | 手順の元 |
| `RUNNER_SOURCE_DIR` | 空 | | 指定すると、その checkout をそのまま使う（fetch しない） |
| `APP_NAME` | 空 | | `k3s-runner-app` の App 名 |
| `FORCE` / `CONFIRM` | 空 | | `yes` で停止の省略 / uninstall の確認 |

`K3S_*` の起動引数と予約は **k3s を入れるときにだけ**反映する。変えるには `make k3s-uninstall` してから入れ直す。

## make ターゲット

| ターゲット | 内容 |
| --- | --- |
| `k3s-runner` | server で一括（k3s → イメージ → ARC・Secret・scale set・overflow controller）。何度でも可 |
| `k3s-server` / `k3s-agent` | k3s の server だけ / agent として参加して runner イメージを作る |
| `k3s-token` | 参加 token を `$ARC_HOME/node-token`（0600）に複製する。内容は表示しない |
| `k3s-image` | このノードのイメージを作り直す |
| `k3s-runner-app` | GitHub App を作る |
| `k3s-runner-render` | 適用する内容を表示（クラスタは変えない。helm と source は必要なら取得する） |
| `k3s-runner-status` | node と Pod を表示 |
| `k3s-runner-stop` | ジョブを失わずに scale set を閉じる |
| `k3s-runner-remove` | 停止して scale set・controller・Secret を消す。ARC controller と他の scale set は残る |
| `k3s-uninstall` | `CONFIRM=yes` で k3s と `/var/lib/arc-cache` を消す。scale set が残っていれば拒否（`FORCE=yes` で続行） |

## 例: gtune（1 台、overflow）

```bash
make k3s-runner
```

既定値は現行の `k3s-overflow` と同じ名前空間・release 名・controller 名なので、入れ直さずに引き継ぐ想定（未確認）。次の 2 点は変わる。

- Secret が `k3s-overflow-github-app` になる（以前の `k3s-test-github-app` は `k3s-test` が使うので残る）。
- runner group は `k3s-overflow` になる。以前の group のまま使うなら `RUNNER_GROUP=<名前>`。

## 1 台に複数の scale set

名前を変えれば共存する（Secret と controller も名前ごと）。

```bash
make k3s-runner SCALE_SET_NAME=k3s-light SCALE_SET_LABELS= RUNNER_MODE=always MAX_RUNNERS=2
```

`stop` / `remove` にも同じ `SCALE_SET_NAME` を渡す。

## ol-ci（server）+ ol-ci2（agent）

2 台は Tailscale で繋ぐ。Tailscale の ACL で、2 台の間の **tcp 6443**（API）、**udp 8472**（flannel VXLAN）、**tcp 10250**（kubelet）を許可する。

```bash
# 先に GitHub で runner group を作る（下の切り替え手順の 0）

# ol-ci
make k3s-server PROFILE=ol
make k3s-token PROFILE=ol
scp ~/.config/arc-k3s-test/node-token ol-ci2:k3s-token      # mode 0600 のまま

# ol-ci2
make k3s-agent PROFILE=ol K3S_URL=https://<ol-ci の Tailscale IP>:6443 K3S_TOKEN_FILE=$HOME/k3s-token

# ol-ci
make k3s-runner PROFILE=ol

# 参加できたら token の複製を消す
rm ~/.config/arc-k3s-test/node-token                        # ol-ci
rm ~/k3s-token                                              # ol-ci2
```

`PROFILE=ol` はノードの AppArmor の userns 制限を外す（`K3S_ALLOW_USERNS=yes`）。Pod の `/proc/sys` は読み取り専用で、常駐 runner のようにジョブが `sudo sysctl` で外せないため。外さないなら、`PROFILE=ol` を付ける `make k3s-server` / `k3s-agent` / `k3s-runner` の**毎回**に `K3S_ALLOW_USERNS=` を渡す（Chromium の sandbox を使うジョブは失敗する見込み。未確認）。一度外したノードは、空で流し直しても元に戻らない（同じノードの別の scale set が既定値で流したときに、勝手に戻さないため）。戻すには、各ノードで `sudo rm /etc/sysctl.d/99-k3s-runner.conf` して再起動し、以後も `K3S_ALLOW_USERNS=` を付けて流す。

`PROFILE=ol` の runner group は、対象を限った専用の `k3s-ol`。group の対象のリポジトリのジョブは、privileged の Pod から **GitHub App の秘密鍵**（ol-ci の `$ARC_HOME`）を読める。常駐 runner のホストには無かった鍵なので、対象を限る。`RUNNER_GROUP=Default` は拒否する。承知のうえで使うときだけ、`make k3s-runner` の毎回に `K3S_ALLOW_DEFAULT_GROUP=yes` も渡す。

`make k3s-runner` は、全ノードの kubelet が runner イメージを持つことを確かめてから scale set を入れる。

### 大きさの根拠

- 各ノードは 16 スレッド / 約 14 GiB。
- 1 Pod の requests は runner 3 CPU / 3 GiB + dind 1 CPU / 1 GiB = **4 CPU / 4 GiB**。
- k3s の分として server は 1 CPU / 1.5 GiB、agent は 0.5 CPU / 0.75 GiB を予約する。
- そのため 1 ノードに入るのは最大 3 Pod。`MAX_RUNNERS=5` は 3 + 2 に分かれる（scheduler は新しい Pod を requests の空きが多いノードに置く）。
- 1 つの scale set では軽いジョブ（lint、go test）と重いジョブ（e2e、build）の大きさを分けられないので、重い方に合わせる。
- limits は付けない。**1 ノードに重いジョブが 3 件重なると requests を超えて memory pressure / eviction になりうる。** 起きたら `MAX_RUNNERS` を下げる。
- ol-ci は単一障害点（server が落ちるとジョブは動かない）。

## 常駐 runner（ol-ci / ol-ci2）からの切り替え

k3s でジョブが緑になることを確かめる**前に**、常駐 runner を止めない。

0. **専用の runner group を作る**（org の owner が GitHub の画面で行う。`make` は group を作らない。[docs](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/manage-access)）。
   1. org の Settings → Actions → Runner groups → **New runner group**。名前は `k3s-ol`。
   2. Repository access は **Selected repositories** にし、push できる全員にノードの root を任せられる **private のリポジトリだけ**を選ぶ（canary で使うリポジトリも含める）。
   3. **Allow public repositories はオフのまま**にし、public のリポジトリは選ばない。Create group。

   group 名は `RUNNER_GROUP` で渡す。`PROFILE=ol` の既定は `k3s-ol` なので、この名前なら省ける。別の名前にしたら、以下の `make k3s-runner` の毎回にその名前を渡す（省くと `k3s-ol` に戻る）。
1. **先に gtune を直す。** gtune の overflow controller が「既存の runner」に数えるのは、`self-hosted` `linux` `x64` を持ち、名前が `k3s-` などで始まらないものだけ。ARC の runner（`k3s-ol-...`）は数えない。ol-ci / ol-ci2 の常駐 runner を止めると online が 0 台になり、gtune の scale set は 0 に閉じる。止める前に gtune で `make k3s-runner RUNNER_MODE=always` を実行する（gtune が遊んでよければ省ける）。
2. **canary**（常駐 runner は動かしたまま）。上の手順の `make k3s-runner` の代わりに次を実行し、試験用のブランチで `runs-on: k3s-ol-canary` の実際の workflow を走らせて、lint / test / e2e / build が緑になるまで直す。両ノードの memory も見る。常駐 runner と RAM を共有するので `MAX_RUNNERS=1` のままにする。

   ```bash
   make k3s-runner PROFILE=ol RUNNER_GROUP=k3s-ol SCALE_SET_NAME=k3s-ol-canary SCALE_SET_LABELS= MAX_RUNNERS=1
   ```

3. ホストに依存する workflow を直す。runner 名を `ol-ci...` と照合するもの、runner に入れ済みのツール（手順の元の `Dockerfile` にも `k3s-runner/Dockerfile` にも無いもの）を install せずに呼ぶもの、前のジョブが `$HOME` に残したものを使うもの。KVM（`container:` の `--device /dev/kvm`）と userns を使うジョブは canary で確かめる。
4. canary を外して本番を入れる。常駐 runner は動いたままなので、ジョブはどちらにも行く。同じ RAM を使うので `MAX_RUNNERS=3` から始める。`runs-on: [self-hosted, Linux, X64]` も `[self-hosted, linux]` も、ワークフローは書き換えない（gtune の同じラベルの scale set がどちらのジョブも実行したことは、ジョブ履歴で確認した。`k3s-ol` と group `k3s-ol` の組では未確認なので、ここで確かめる）。

   ```bash
   make k3s-runner-remove PROFILE=ol SCALE_SET_NAME=k3s-ol-canary
   make k3s-runner PROFILE=ol RUNNER_GROUP=k3s-ol MAX_RUNNERS=3
   ```

5. 常駐 runner を **1 台ずつ**、ジョブが無いときに止める（`~/actions-runner` で `sudo ./svc.sh stop`。登録の解除や削除はしない）。**止める前に、常駐 runner を使っているリポジトリがすべて group で選ばれていることを確かめる。** 選ばれていないリポジトリのジョブは `k3s-ol` に来ないので、ほかに受ける runner が無ければ queued のままになる。k3s で緑になることを確かめてから、`make k3s-runner PROFILE=ol RUNNER_GROUP=k3s-ol`（`MAX_RUNNERS` は 5 に戻る）。

**戻し方**: 両方で `sudo ./svc.sh start` し、`make k3s-runner-stop PROFILE=ol`、gtune で `make k3s-runner`（overflow に戻る）。GitHub は 14 日を超えて接続の無い self-hosted runner の登録を自動で削除する（[docs](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/remove-runners)）ので、それより後なら `make runner-setup` で登録し直す。

## 運用

- `make k3s-*` には毎回、導入時と同じ変数（ol なら `PROFILE=ol`）を渡す。省くと既定値（gtune の `k3s-overflow`）が対象になる。
- **止める**: `make k3s-runner-stop`。overflow controller を 0 にし、割り当て済みのジョブがすべて動き出すまで容量を保ってから 0 にする。再開は同じ変数で `make k3s-runner`。
- **外す**: `make k3s-runner-remove`（急ぐときだけ `FORCE=yes`。開始前のジョブは runner を失う）。
- **k3s ごと消す**: 全部の scale set を外してから `make k3s-uninstall CONFIRM=yes`（agent が先）。agent を消したら server で `sudo k3s kubectl delete node <名前>`。
- **イメージの更新**: 全ノードで `make k3s-image`。手順の元を新しくするには `RUNNER_SOURCE_REF`（既定値は `k3s-runner/lib.sh`）を、linterly を新しくするには `LINTERLY_VERSION`（`k3s-runner/Dockerfile`）を上げ、全ノードで `make k3s-image` のあと server で `make k3s-runner`。
- **ラベル・org の変更**: ラベルは scale set の作成時にしか送られない。`make k3s-runner-remove` してから入れ直す。
- **ARC の版の変更**: Helm は CRD を更新しないので、固定版と違う chart があると止まる。scale set と controller を外し、`actions.github.com` の CRD を消してから入れ直す。
- **scale set 名**: 同じ名前を 2 つのクラスタで使わない（session が競合する。片方の `remove` は共有の scale set を GitHub から消す）。**既定値は gtune のものなので、他のマシンでは必ず `SCALE_SET_NAME` を変える。**

## セキュリティ

- ジョブは privileged の docker を使えるので、**ノードの root と同じ**。ノードのファイル、他のジョブの token と secrets、`/var/lib/arc-cache`、runner イメージ、**GitHub App の秘密鍵**（`$ARC_HOME` と Secret）を読み書きできる。
- runner group に入れてよいのは、push できる全員にノードの root を任せられるリポジトリだけ。public のリポジトリは入れない。private リポジトリを全部対象にする group では、今後作るリポジトリ、依存パッケージのテストコード、Dependabot の PR も同じ権限になるので、対象を選んだ group にする。`Default` group は `K3S_ALLOW_DEFAULT_GROUP=yes` が無いと拒否する。使う場合は、対象のリポジトリと public の可否を org の設定で確かめる。
- キャッシュのリポジトリ分けは事故を防ぐだけで、境界ではない。
- 秘密鍵が漏れた疑いがあれば、App の鍵を作り直す。
