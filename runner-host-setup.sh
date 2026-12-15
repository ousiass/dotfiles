#!/usr/bin/env bash
# GitHub Actions self-hosted runner ホストのセットアップ
#   - Linux: systemd / apt 系
#   - macOS: Apple Silicon（arm64）/ launchd / colima（Intel の Mac と Docker Desktop は対象外）
#
# 出所: https://github.com/ousiassllc/actions-runner-setup-base （vendored copy）
#       上流を更新したらこのファイルも追従させる。
#       （macOS 対応と、runner 本体の取得・登録は、このコピー側で先に入れている。後者は同じディレクトリの
#       runner-bootstrap.sh（このリポジトリ独自）に関数を持つ。上流へ取り込むときは差分に注意）
#
# ジョブ実行の前提（パスワード不要 sudo / Docker / Buildx / C コンパイラ。Linux はさらに docker グループ）を
# 整え、登録済み runner をサービス（Linux: systemd / macOS: launchd）として起動する。
#
# runner 本体が無ければ GitHub の最新の actions/runner リリースを取得し（チェックサムを確認）、未登録なら
# config.sh で登録する（登録トークンは gh api でその場で発行して使い、画面・ログ・ファイル・ps に残さない）。
# 登録済み（.runner がある）なら、そのまま前提の整備とサービス化へ進む。取得・登録には runner ユーザーの
# gh（admin:org の権限で認証済み）が要る。
#
# macOS の前提:
#       runner ユーザーが GUI でログインしていること（LaunchAgent は GUI セッションに
#       登録するため。別ユーザーでの実行やログイン前・SSH だけの実行は対象外として止まる）と、
#       Xcode コマンドラインツール・Homebrew が入っていること（無ければ入れ方を案内して止まる）。
#       colima / docker / docker-buildx / docker-compose / fnm / gh / jq / zstd などは runner-tools-install.sh が
#       runner ユーザーとして brew で入れる（入っているものは飛ばす。iOS ビルド用の Ruby 3.x と bundler は
#       ruby@3.4。Homebrew 自体・Xcode 本体・署名証明書は入れない）。Xcode 本体（/Applications/Xcode.app。
#       XCODE_APP で変更可）があれば、xcode-select の切り替えとライセンス同意を sudo -n で試す。
#       再起動後の自動ログインは設定しない（README の前提）。
#
# 実行:
#   make runner-setup
#   make runner-setup RUNNER_USER=ci-runner RUNNER_DIR=/opt/runners/foo
#   sudo bash runner-host-setup.sh
#   sudo RUNNER_USER=ci-runner RUNNER_DIR=/opt/runners/foo bash runner-host-setup.sh
#
# 既定値:
#   RUNNER_USER  sudo を呼び出したユーザー（${SUDO_USER}）
#   RUNNER_DIR   $RUNNER_USER のホームディレクトリ配下の actions-runner
#   RUNNER_ORG   登録先の org。既定は無い（黙って特定の org に登録しない）。端末から実行すると gh で取った
#                一覧から番号で選び、確認を取る（RUNNER_ORG があれば、その org が初期選択で Enter で採用）。
#                端末が無いとき（CI・パイプ）は RUNNER_ORG の指定でだけ登録し、無ければ登録せずにエラーで止まる
#   RUNNER_NAME  runner 名（ホスト名 hostname -s）
#   RUNNER_GROUP runner group（Default）
#   RUNNER_GH_BIN gh の場所（PATH の gh）。sudo の PATH に無い場所に gh があるときに指す
#   RUNNER_REPLACE 1 にすると、同名の runner が org にあれば置き換えて登録する（既定は置き換えない）
# ラベルは OS と CPU から自動で付ける（macOS: self-hosted,macOS,ARM64 / Linux: self-hosted,linux,x64）。
#
# 失敗したらその場で止まる（set -e）。何度実行しても同じ結果になる。
#
# PATH の扱い（runner-path-guard.sh が定義と判定を持つ）:
#   runner のサービス（runsvc.sh）は起動時に <runner dir>/.path があれば PATH を
#   丸ごとそれで上書きする。.env の PATH= より後に効くので、.path が PATH の正になる。
#   そのためこのスクリプトは .path と .env の両方へ安定 PATH を書き、さらに起動のたびに
#   .path を検査して外れていれば自動修復するガードを設置する。
#     Linux : systemd drop-in の ExecStartPre
#     macOS : launchd の plist の ProgramArguments（ガード経由で runsvc.sh へ exec する）

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=runner-path-guard.sh
. "$SCRIPT_DIR/runner-path-guard.sh"
# shellcheck source=runner-bootstrap.sh
. "$SCRIPT_DIR/runner-bootstrap.sh"

# 既定値は固定。テストが /etc を触らずに済むよう、環境変数で向け先だけ差し替えられる。
SUDOERS_FILE="${SUDOERS_FILE:-/etc/sudoers.d/github-runner}"
SYSTEMD_SYSTEM_DIR="${SYSTEMD_SYSTEM_DIR:-/etc/systemd/system}"

OS="$(uname -s)"
case "$OS" in
Linux) ;;
Darwin)
	# Rosetta 下の端末では uname -m が x86_64 になるため、CPU 自体が arm64 かを sysctl で見る。
	if [ "$(uname -m)" != arm64 ] && [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" != 1 ]; then
		echo "対象外です: macOS は Apple Silicon（arm64）のみ対応しています（このホスト: $(uname -m)）。" >&2
		echo "Intel の Mac は対象外です。" >&2
		exit 1
	fi
	# brew は /opt/homebrew/bin。sudo 経由では PATH に無いことがあるので、後ろへ足して探せるようにする。
	# 環境変数 RUNNER_BREW_PATHS で差し替えられる（runner-tools-install.sh と同じ変数名・既定値。
	# 空にすると何も足さない。`:-` ではなく `-` なので空文字も有効）。テストが、実機の本物の brew を
	# 拾わないようにするため。
	RUNNER_BREW_PATHS="${RUNNER_BREW_PATHS-/opt/homebrew/bin:/opt/homebrew/sbin}"
	if [ -n "$RUNNER_BREW_PATHS" ]; then
		export PATH="$PATH:$RUNNER_BREW_PATHS"
	fi
	# iOS ビルドの Xcode 本体の場所。runner-tools-install.sh にも渡す（sudo は環境変数を引き継がない）。
	# 空文字でも既定になる（Makefile が空のまま渡すため）。
	XCODE_APP="${XCODE_APP:-/Applications/Xcode.app}"
	;;
*)
	echo "対象外です: 未対応の OS です: ${OS}（Linux と macOS のみ対応）" >&2
	exit 1
	;;
esac

if [ "$(id -u)" -ne 0 ]; then
	echo "root で実行してください: sudo bash $0" >&2
	exit 1
fi

# runner を実行するユーザー。svc.sh install [user] に渡す値と一致させる。
RUNNER_USER="${RUNNER_USER:-${SUDO_USER:-}}"
if [ -z "$RUNNER_USER" ]; then
	echo "RUNNER_USER を決められません（sudo 経由でないため \$SUDO_USER が空です）。" >&2
	echo "RUNNER_USER=<user> を指定してください: sudo RUNNER_USER=ci-runner bash $0" >&2
	exit 1
fi

# ユーザーのホームディレクトリ。macOS には getent が無いので dscl で取る。
runner_user_home() {
	case "$OS" in
	Darwin) dscl . -read "/Users/$1" NFSHomeDirectory 2>/dev/null | sed -n 's/^NFSHomeDirectory:[[:space:]]*//p' ;;
	*) getent passwd "$1" | cut -d: -f6 ;;
	esac
}

if ! home=$(runner_user_home "$RUNNER_USER") || [ -z "$home" ]; then
	echo "ユーザーが見つかりません: $RUNNER_USER" >&2
	exit 1
fi

# macOS: LaunchAgent は GUI ログイン中のセッションにだけ登録できる。runner ユーザーが
# コンソールにログインしている前提で、そうでなければ対象外として止める（別ユーザーでの実行や
# ログイン前・SSH だけのホストは想定しない）。
if [ "$OS" = Darwin ]; then
	console_user=$(stat -f %Su /dev/console 2>/dev/null || true)
	if [ -z "$console_user" ] || [ "$console_user" = root ]; then
		# /dev/console の所有者が root のとき（ログイン画面のまま）か、取れなかったとき（GUI の無い環境）
		echo "対象外です: macOS では、runner ユーザー（${RUNNER_USER}）が GUI でログインしている必要があります（いまは誰もログインしていません）。" >&2
		echo "  ${RUNNER_USER} で GUI ログインしたまま、そのユーザーのターミナルから実行してください。ログイン前・SSH だけの実行は対象外です。" >&2
		exit 1
	fi
	if [ "$console_user" != "$RUNNER_USER" ]; then
		echo "対象外です: macOS では、runner ユーザー（${RUNNER_USER}）が GUI でログインしている必要があります（現在のログインユーザー: ${console_user}）。" >&2
		echo "  ${RUNNER_USER} に切り替えてログインしたまま、そのユーザーのターミナルから実行してください。別ユーザーでの実行は対象外です。" >&2
		exit 1
	fi
fi

RUNNER_DIR="${RUNNER_DIR:-$home/actions-runner}"

# runner 本体の取得・登録の設定。入力の検証とホスト名の取得は、未登録（.runner が無い）のときだけ行う
# （登録済みのホストで、これまで動いていた実行が止まらないように）。
# runner 本体の CPU。macOS は上で Apple Silicon（arm64）に限っている。
if [ "$OS" = Darwin ]; then runner_machine=arm64; else runner_machine="$(uname -m)"; fi
runner_gh_bin=""
runner_labels=""
if [ ! -f "$RUNNER_DIR/.runner" ]; then
	# 登録先の org は既定値を持たない（黙って特定の org に登録しない）。決め方:
	#   - 端末があるとき: gh の一覧から番号で選ばせ、確認を取る（gh が使えるようになってから:
	#     Linux は下、macOS は 2/5）。環境変数 RUNNER_ORG があれば、その org が初期選択（Enter で採用）。
	#   - 端末が無いとき（CI・パイプ）: 環境変数 RUNNER_ORG があればそれで登録する。無ければ登録せずに止まる。
	# 名前の既定はホスト名、group の既定は Default（RUNNER_NAME / RUNNER_GROUP で指定できる）。
	# org・名前・group は API のパスや引数に入るので、英数字と - _ . だけを許す（group は空白も可）。
	RUNNER_ORG="${RUNNER_ORG:-}"
	RUNNER_NAME="${RUNNER_NAME:-$(hostname -s || true)}"
	RUNNER_GROUP="${RUNNER_GROUP:-Default}"
	runner_org_source="RUNNER_ORG の指定"
	runner_interactive=0
	if runner_is_interactive; then runner_interactive=1; fi
	# 取得・登録は runner ユーザーが / を cwd にして実行するので、相対パスだと root と見る場所がずれる。
	case "$RUNNER_DIR" in
	/*) ;;
	*)
		echo "RUNNER_DIR は絶対パスで指定してください: ${RUNNER_DIR}" >&2
		exit 1
		;;
	esac
	case "${RUNNER_REPLACE:-}" in
	"" | 0 | 1) ;;
	*)
		echo "RUNNER_REPLACE は 1（置き換える）か空（置き換えない）で指定してください: ${RUNNER_REPLACE}" >&2
		exit 1
		;;
	esac
	re_org='^[A-Za-z0-9][A-Za-z0-9-]*$'
	re_name='^[A-Za-z0-9][A-Za-z0-9._-]*$'
	re_group='^[A-Za-z0-9][A-Za-z0-9._ -]*$'
	if { [ -n "$RUNNER_ORG" ] && ! [[ "$RUNNER_ORG" =~ $re_org ]]; } || ! [[ "$RUNNER_NAME" =~ $re_name ]] || ! [[ "$RUNNER_GROUP" =~ $re_group ]]; then
		echo "RUNNER_ORG / RUNNER_NAME / RUNNER_GROUP に使えない文字があります（英数字と - _ . のみ。group は空白も可）: org=${RUNNER_ORG} name=${RUNNER_NAME} group=${RUNNER_GROUP}" >&2
		exit 1
	fi
	# 登録に要るものを、sudoers・apt・brew より前に確かめて早く止まる。
	# gh は RUNNER_GH_BIN で指定できる（既定は PATH の gh。macOS は /opt/homebrew/bin を足して探す）。
	runner_gh_bin="${RUNNER_GH_BIN:-$(command -v gh || true)}"
	if ! runner_labels=$(runner_default_labels "$OS" "$runner_machine"); then
		echo "対象外です: この OS / CPU の runner は登録できません: ${OS} ${runner_machine}" >&2
		exit 1
	fi
	# org が決まっておらず端末も無ければ、sudoers・apt・brew より前に、何も登録せずに止まる。
	if [ -z "$RUNNER_ORG" ] && [ "$runner_interactive" -eq 0 ]; then
		echo "登録先の org が決まっていません。既定の org は無く、黙って登録しません（端末が無いので選ばせることもできません）。" >&2
		echo "次のどちらかで、もう一度実行してください。" >&2
		echo "  make runner-setup RUNNER_ORG=<org>" >&2
		echo "  sudo RUNNER_ORG=<org> bash $0" >&2
		echo "端末から実行すれば、gh で取った org の一覧から番号で選べます。" >&2
		exit 1
	fi
	# macOS の gh は 2/5（runner-tools-install.sh）で入るので、そこで確かめて org も選ぶ。Linux はここで行う。
	if [ "$OS" = Linux ]; then
		runner_gh_ready "$RUNNER_USER" "$runner_gh_bin" || exit 1
		if [ "$runner_interactive" -eq 1 ]; then
			RUNNER_ORG=$(runner_select_org "$RUNNER_USER" "$runner_gh_bin" "$RUNNER_NAME" "$RUNNER_GROUP" "$RUNNER_ORG") || exit 1
			runner_org_source="対話で選択"
		fi
	fi
fi

# ジョブの shell 相当の PATH（OS ごとに runner-path-guard.sh が定義する）。
runner_path=$(runner_stable_path "$home")

# Docker 公式 apt（docker-ce / docker-ce-cli）が入っているか。docker-ce は docker.io と Conflicts で、
# Ubuntu の docker-buildx は docker.io に依存し docker-compose-v2 も docker.io を Recommends するので、
# このホストでは docker.io 系を入れない。dpkg が管理中の状態（installed / unpacked / triggers-pending など）は
# 入っている扱い（docker.io を入れると衝突する）。未導入・not-installed・removed 後に設定だけ残る config-files は
# 入っていない扱いにする。
is_docker_ce_host() {
	local pkg status
	for pkg in docker-ce docker-ce-cli; do
		status=$(dpkg-query -W -f='${db:Status-Status}' "$pkg" 2>/dev/null) || continue
		case "$status" in
		not-installed | config-files | "") ;;
		*) return 0 ;;
		esac
	done
	return 1
}

# macOS: runner ユーザーとして、ジョブと同じ最小環境（非ログイン）でコマンドを実行する。
# root のままだと colima の docker context（ユーザーの ~/.docker）が見えない。
runner_exec() {
	(cd / && sudo -u "$RUNNER_USER" -H env -i HOME="$home" PATH="$runner_path" "$@")
}

# サービス管理（svc.sh）。macOS の svc.sh は root での実行を拒否し、実行したユーザーの
# LaunchAgent（~/Library/LaunchAgents）として登録するため、runner ユーザーで呼ぶ。
# 呼び出し元は $RUNNER_DIR にいること。
run_svc() {
	if [ "$OS" = Darwin ]; then
		sudo -u "$RUNNER_USER" -H ./svc.sh "$@"
	else
		./svc.sh "$@"
	fi
}

echo "runner user: $RUNNER_USER"
echo "runner dir : $RUNNER_DIR"
echo

echo "== 1/5 パスワード不要 sudo =="
# ariga/setup-atlas が sudo install で /usr/local/bin へ atlas を置くため必須。
#
# 検証してから設置する。壊れた内容を /etc/sudoers.d/ へ置くと sudo 自体が使えなくなり、
# その端末からの復旧手段を失うため（tee してから visudo -c だと壊れた状態が一瞬でも残る）。
#
# 注意: NOPASSWD: ALL は、この runner で走る任意のワークフローに実質 root を与える。
# runner group の対象リポジトリを限定し、public リポジトリへ提供しないことが前提。
#
# macOS の root のプライマリグループは wheel（root グループは無い）。
if [ "$OS" = Darwin ]; then
	root_group=wheel
else
	root_group=root
fi
if [ -f "$SUDOERS_FILE" ] && grep -qE "^${RUNNER_USER}[[:space:]]+ALL=\(ALL\)[[:space:]]+NOPASSWD:[[:space:]]*ALL$" "$SUDOERS_FILE"; then
	echo "  既に設定済み: $SUDOERS_FILE"
else
	tmp=$(mktemp)
	printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$RUNNER_USER" >"$tmp"
	chmod 0440 "$tmp"
	visudo -c -f "$tmp"
	install -m 0440 -o root -g "$root_group" "$tmp" "$SUDOERS_FILE"
	rm -f "$tmp"
	visudo -c
	echo "  設置: $SUDOERS_FILE"
fi

if [ "$OS" = Darwin ]; then
	echo "== 2/5 Xcode CLT / Homebrew / ツール（colima / docker / docker-buildx / docker-compose など）=="
	# Xcode CLT（GUI のダイアログが出る）と Homebrew（所有者がユーザー）は、このスクリプトでは入れず、
	# 足りなければ入れ方を案内して止まる。それ以外のツールは下で runner-tools-install.sh が入れる。
	#
	# cc（C コンパイラ）は Xcode コマンドラインツールが提供する。go test -race は cgo を必要とし、
	# actions/setup-go は C コンパイラを入れない。
	if ! xcode-select -p >/dev/null 2>&1; then
		echo "Xcode コマンドラインツール（C コンパイラ cc）が入っていません。" >&2
		echo "  xcode-select --install を実行し、インストールが終わってからもう一度実行してください。" >&2
		exit 1
	fi
	echo "  Xcode コマンドラインツール: $(xcode-select -p)"
	if ! brew_bin=$(command -v brew); then
		echo "Homebrew が見つかりません。" >&2
		echo "  https://brew.sh の手順で入れ（Apple Silicon の既定は /opt/homebrew）、もう一度実行してください。" >&2
		exit 1
	fi
	echo "  Homebrew: $brew_bin"
	# 足りないツール（colima / docker / docker-buildx / docker-compose / fnm / gh / jq / shellcheck / zstd / ruby@3.4 など）は
	# runner-tools-install.sh が、runner ユーザーとして brew で入れる（入っているものは飛ばす）。
	# Homebrew 自体・Xcode 本体・署名証明書は入れない（案内か表示だけ）。Xcode 本体があれば、同じスクリプトが
	# xcode-select の切り替えとライセンス同意を sudo -n で試す（パスワードを求められるなら案内だけ）。
	# docker-buildx / docker-compose 単体では docker CLI から見えないことがある。その場合は最後の確認で案内する。
	sudo -u "$RUNNER_USER" -H env PATH="$PATH" RUNNER_BREW_PATHS="$RUNNER_BREW_PATHS" XCODE_APP="$XCODE_APP" bash "$SCRIPT_DIR/runner-tools-install.sh"
	echo "  runner に要るツール: そろっている"
	# gh は、いま入ったばかりかもしれないので解決し直す。未登録なら、colima を起動して待つ前に確かめて止まる。
	if [ ! -f "$RUNNER_DIR/.runner" ]; then
		runner_gh_bin="${RUNNER_GH_BIN:-$(command -v gh || true)}"
		runner_gh_ready "$RUNNER_USER" "$runner_gh_bin" || exit 1
		if [ "$runner_interactive" -eq 1 ]; then
			RUNNER_ORG=$(runner_select_org "$RUNNER_USER" "$runner_gh_bin" "$RUNNER_NAME" "$RUNNER_GROUP" "$RUNNER_ORG") || exit 1
			runner_org_source="対話で選択"
		fi
	fi

	echo "== 3/5 colima =="
	# brew services は runner ユーザーの LaunchAgent（homebrew.mxcl.colima）として登録するので、
	# runner ユーザーのログイン後に自動で上がる。起動済みなら何もしない。
	sudo -u "$RUNNER_USER" -H "$brew_bin" services start colima
	docker_ready=0
	for _ in {1..60}; do
		if runner_exec docker info >/dev/null 2>&1; then
			docker_ready=1
			break
		fi
		sleep 2
	done
	if [ "$docker_ready" -ne 1 ]; then
		echo "  colima の docker に接続できません（2 分待った）。runner ユーザーで colima status / brew services info colima を確認してください。" >&2
		exit 1
	fi
	echo "  $RUNNER_USER で docker info が通った"
else
	echo "== 2/5 Docker / Buildx / Compose / C コンパイラ / zstd =="
	# docker.io ホストでは、docker.io 単体では buildx が入らず、COPY --chmod を含む Dockerfile が
	# 「the --chmod option requires BuildKit」で失敗するため docker-buildx を明示する。
	#
	# build-essential は go test -race のため。競合検出は cgo（= gcc）を必要とし、
	# actions/setup-go は Go ツールチェーンだけを入れて C コンパイラは入れない。
	export DEBIAN_FRONTEND=noninteractive
	apt-get update
	# zstd は actions/cache が tar の圧縮に使う。build-essential と同じく、docker の種類に関係なく入れる。
	#
	# docker の入れ方は 2 通りで、混ぜない。
	#   - Docker 公式 apt（docker-ce / docker-ce-cli / docker-buildx-plugin / docker-compose-plugin）:
	#     docker-ce は docker.io と Conflicts なので、docker.io を入れると衝突する。buildx / compose も
	#     公式の plugin 側が持っているので、docker.io 系（docker-buildx / docker-compose-v2）は入れない。
	#   - Ubuntu の docker.io: docker-buildx と、`docker compose` が通らないときだけ docker-compose-v2 を足す。
	packages=(build-essential zstd)
	if is_docker_ce_host; then
		echo "  Docker 公式 apt の docker-ce / docker-ce-cli が入っているので、docker.io / docker-buildx / docker-compose-v2 は入れない"
	else
		packages=(docker.io docker-buildx "${packages[@]}")
		if ! docker compose version >/dev/null 2>&1; then
			packages+=(docker-compose-v2)
		fi
	fi
	apt-get install -y "${packages[@]}"
	# docker-ce-cli だけ（リモートの daemon を使う構成など）では docker.service が無い。runner は同じホストの daemon を使うので止める。
	if ! systemctl cat docker.service >/dev/null 2>&1; then
		echo "docker.service がありません。runner は同じホストの docker daemon を使うので、docker-ce（または docker.io）を入れてください。" >&2
		exit 1
	fi
	systemctl enable --now docker

	echo "== 3/5 docker グループ =="
	# usermod は既存プロセスに反映されない。この後で svc.sh install / start するので
	# 新しいプロセスとして起動され、runner の再起動は不要になる。
	# 既にサービスが動いている状態で実行した場合は 4/5 の svc.sh start では足りず、
	# systemctl restart が必要になる（そのため 5/5 で稼働プロセスの Groups を検査する）。
	usermod -aG docker "$RUNNER_USER"
	echo "  $RUNNER_USER の所属: $(id -nG "$RUNNER_USER")"
fi

echo "== runner 本体の取得・登録（未取得・未登録のときだけ）=="
# 登録済み（.runner がある）なら何もしない。本体が無ければ GitHub の最新リリースを取得し、未登録なら
# config.sh で登録する。取得・展開・gh・config.sh は runner ユーザー、ディレクトリの作成と
# Linux の依存パッケージだけ root（runner-bootstrap.sh の冒頭に権限の分け方がある）。
if [ -f "$RUNNER_DIR/.runner" ]; then
	echo "  登録済み: $RUNNER_DIR/.runner"
else
	# gh は Linux が冒頭、macOS が 2/5 の直後に確認済み（runner_gh_bin に解決済み）。
	if [ -x "$RUNNER_DIR/config.sh" ]; then
		echo "  runner 本体は取得済み: $RUNNER_DIR"
		# 展開の最後（config.sh の後、マーカーを消す前）で止まった場合の残りを片付ける
		rm -f "$RUNNER_DIR/.runner-extracting"
	else
		echo "  runner が無いので新規に取得・登録します: $RUNNER_DIR"
		echo "  （別の場所に既存の runner があるなら中断し、RUNNER_DIR=<path> を指定してください）"
		runner_fetch "$OS" "$runner_machine" "$RUNNER_USER" "$RUNNER_DIR" "$runner_gh_bin"
	fi
	# 依存パッケージは冪等。前回 apt が失敗して止まっても、再実行で入る（Linux のみ。root）。
	runner_install_deps "$OS" "$RUNNER_DIR"
	echo "  登録先の org: ${RUNNER_ORG}（${runner_org_source}）"
	runner_register "$RUNNER_USER" "$RUNNER_DIR" "$RUNNER_ORG" "$RUNNER_NAME" "$RUNNER_GROUP" \
		"$runner_labels" "$runner_gh_bin" "${RUNNER_REPLACE:-}"
fi
# svc.sh は config.sh が作る。登録済みのはずなのに無ければ、RUNNER_DIR が runner のディレクトリではない。
if [ ! -x "$RUNNER_DIR/svc.sh" ]; then
	echo "runner ディレクトリが見つかりません: ${RUNNER_DIR}（svc.sh がありません）" >&2
	echo "RUNNER_DIR=<path> で指定してください。" >&2
	exit 1
fi

if [ "$OS" = Darwin ]; then svc_manager=launchd; else svc_manager=systemd; fi
echo "== 4/5 PATH 設定と $svc_manager サービス化 =="
# ジョブの shell は非ログイン・最小環境で起動するため、fish の fnm 初期化も
# shell/paths.sh も読まれず node / npx が見えない（exit 127）。
# 安定 PATH（runner-path-guard.sh の runner_stable_path）を runner に渡す。fnm の
# aliases/default は node の更新に追従するシンボリックリンクなので、バージョンを固定せずに済む。
#
# 渡し口は 2 つ。実効的に効くのは .path（runsvc.sh が PATH を丸ごと上書きするため、.env より優先）。
#   - <runner dir>/.path : 後述（svc.sh install の後で書く）
#   - <runner dir>/.env  : Listener が読む。二重化だが害は少ない
# PATH= 行は置き換えるだけで、何度実行しても重複しない。
env_file="$RUNNER_DIR/.env"
# 稼働中の runner へ反映するには再起動が必要な変更があったか（.path / .env / macOS の plist）。
needs_restart=0
if [ ! -e "$env_file" ]; then
	: >"$env_file"
	chown "$RUNNER_USER" "$env_file"
	chmod 644 "$env_file"
fi
if grep -qxF "PATH=$runner_path" "$env_file"; then
	echo "  $env_file の PATH は設定済み"
else
	# sed -i は GNU と BSD で引数が違うため使わない。cat で書き戻して所有者・権限を保つ。
	tmp=$(mktemp)
	# grep -v は 1 行も残らないとき rc=1。読み取りエラー（rc=2）は握りつぶさず止める。
	grep -v '^PATH=' "$env_file" >"$tmp" || [ $? -eq 1 ]
	cat "$tmp" >"$env_file"
	rm -f "$tmp"
	# 末尾が改行で終わっていないと直前の行に連結されてしまう。
	if [ -s "$env_file" ] && [ -n "$(tail -c1 "$env_file")" ]; then
		echo >>"$env_file"
	fi
	echo "PATH=$runner_path" >>"$env_file"
	needs_restart=1
	echo "  $env_file に PATH を設定した"
fi

cd "$RUNNER_DIR"
if [ -f .service ]; then
	echo "  既にサービス化済み: $(cat .service)"
elif [ "$OS" = Darwin ]; then
	# launchd の svc.sh はユーザー引数を取らない（sudo -u で渡したユーザーの LaunchAgent になる）。
	run_svc install
else
	./svc.sh install "$RUNNER_USER"
fi
# Linux: systemd の unit 名 / macOS: LaunchAgent の plist のパス
unit=$(cat .service)

# .path は svc.sh install / config.sh を実行したシェルの PATH で書かれる。
# svc.sh install が書き直す可能性があるため、その後で検査・修復する。
path_file="$RUNNER_DIR/.path"
rc=0
runner_repair_path_file "$path_file" "$home" || rc=$?
case "$rc" in
0)
	chown "$RUNNER_USER" "$path_file"
	needs_restart=1
	echo "  $path_file を安定 PATH に設定した"
	;;
1) echo "  $path_file は書き換え不要" ;;
*)
	echo "  $path_file を修復できませんでした" >&2
	exit 1
	;;
esac

# 起動のたびに .path を検査して自動修復するガードを設置する。
# ガードは runner ユーザーで走り、runner dir 内の .path だけを触る。
guard_script="$RUNNER_DIR/path-guard.sh"
install -m 755 -o "$RUNNER_USER" "$SCRIPT_DIR/runner-path-guard.sh" "$guard_script"

if [ "$OS" = Darwin ]; then
	# launchd に ExecStartPre 相当は無いので、plist の ProgramArguments を
	#   path-guard.sh --exec <runner dir> <home>
	# に差し替える。ガードが .path を直してから runsvc.sh へ exec する（起動のたびに走る）。
	# plist は svc.sh install が生成した既知の形（ProgramArguments が runsvc.sh 1 要素）を前提にし、
	# 想定と違えば壊さずに止まる。所有者を保つため mv せず中身を書き戻す。
	# 修復内容は <home>/Library/Logs/<label>/stdout.log で追える。
	plist="$unit"
	label=$(basename "$plist" .plist)
	if [ ! -f "$plist" ]; then
		echo "  LaunchAgent の plist が見つかりません: ${plist}（.service と食い違っています。svc.sh uninstall してから再実行してください）" >&2
		exit 1
	fi
	if grep -qF "<string>$guard_script</string>" "$plist"; then
		echo "  既に設置済み: $plist"
	else
		runsvc_line="<string>$RUNNER_DIR/runsvc.sh</string>"
		new_plist=$(mktemp)
		found=0
		while IFS= read -r line || [ -n "$line" ]; do
			if [[ "$line" == *"$runsvc_line"* ]]; then
				indent="${line%%<*}"
				printf '%s<string>%s</string>\n' "$indent" "$guard_script"
				printf '%s<string>--exec</string>\n' "$indent"
				printf '%s<string>%s</string>\n' "$indent" "$RUNNER_DIR"
				printf '%s<string>%s</string>\n' "$indent" "$home"
				found=1
			else
				printf '%s\n' "$line"
			fi
		done <"$plist" >"$new_plist"
		if [ "$found" -ne 1 ]; then
			rm -f "$new_plist"
			echo "  plist の ProgramArguments が想定と違うため書き換えません: ${plist}（$runsvc_line が見つかりません）" >&2
			exit 1
		fi
		# 書き戻す前に検証する（壊れた plist を置くと launchd が runner を読み込めなくなる）。
		if command -v plutil >/dev/null 2>&1 && ! plutil -lint "$new_plist" >/dev/null; then
			rm -f "$new_plist"
			echo "  生成した plist が不正なため書き換えません: $plist" >&2
			exit 1
		fi
		cat "$new_plist" >"$plist"
		rm -f "$new_plist"
		needs_restart=1
		echo "  設置: $plist の ProgramArguments をガード経由にした"
	fi

	# plist / .path / .env は起動（load）時にしか読まれない。稼働中の runner は、ジョブ
	# （Runner.Worker）が走っていなければ再起動し、走っていれば再起動を促すだけにする。
	# svc.sh start（launchctl load）は読み込み済みだと失敗するため、稼働中のときは呼ばない。
	was_active=0
	# 完全一致で見る（actions.runner.org-repo.mac は ...mac2 の部分文字列になるため、list の出力は grep しない）。
	sudo -u "$RUNNER_USER" -H launchctl list "$label" >/dev/null 2>&1 && was_active=1
	if [ "$was_active" -eq 0 ]; then
		run_svc start
	elif [ "$needs_restart" -eq 1 ]; then
		if pgrep -u "$RUNNER_USER" -f Runner.Worker >/dev/null; then
			echo "  ジョブ実行中のため runner を再起動していません。反映するには" >&2
			echo "  ジョブが無くなってから runner ユーザーで cd $RUNNER_DIR && ./svc.sh stop && ./svc.sh start を実行してください" >&2
		else
			run_svc stop
			run_svc start
			echo "  設定反映のため runner を再起動した"
		fi
	else
		echo "  既に起動済み: $label"
	fi
else
	# ガードは systemd drop-in の ExecStartPre で起動のたびに実行する。
	# 修復内容は journalctl -u $unit で追える。
	dropin_dir="$SYSTEMD_SYSTEM_DIR/$unit.d"
	dropin_file="$dropin_dir/path-guard.conf"
	dropin_body="[Service]
ExecStartPre=\"$guard_script\" \"$RUNNER_DIR\" \"$home\""
	if [ -f "$dropin_file" ] && [ "$(cat "$dropin_file")" = "$dropin_body" ]; then
		echo "  既に設置済み: $dropin_file"
	else
		mkdir -p "$dropin_dir"
		printf '%s\n' "$dropin_body" >"$dropin_file"
		echo "  設置: $dropin_file"
	fi
	# 内容が同じでも副作用は無い。drop-in を読み込ませてから起動する。
	systemctl daemon-reload

	# .path / .env は runner の起動時にだけ読まれる。稼働中だった場合は再起動が必要だが、
	# 実行中のジョブ（Runner.Worker）を落とさないよう、ジョブが無いときだけ行う。
	was_active=0
	systemctl is-active --quiet "$unit" && was_active=1
	./svc.sh start
	if [ "$needs_restart" -eq 1 ] && [ "$was_active" -eq 1 ]; then
		if pgrep -u "$RUNNER_USER" -f Runner.Worker >/dev/null; then
			echo "  ジョブ実行中のため runner を再起動していません。PATH を反映するには" >&2
			echo "  ジョブが無くなってから sudo systemctl restart $unit を実行してください" >&2
		else
			systemctl restart "$unit"
			echo "  PATH 反映のため runner を再起動した"
		fi
	fi
fi

echo "== 5/5 確認 =="
if [ "$OS" = Darwin ]; then
	# macOS には /proc も docker グループも無い。runner ユーザーが、ジョブと同じ最小環境で
	# docker / buildx / compose / node / cc を使えるかで確かめる。
	echo "--- runner ユーザーの docker ---"
	runner_exec docker --version
	if runner_exec docker info >/dev/null 2>&1; then
		echo "  OK: $RUNNER_USER で docker info が通る"
	else
		echo "  NG: $RUNNER_USER で docker info が通りません（colima status を確認）" >&2
	fi
	runner_exec docker buildx version \
		|| echo "  NG: docker buildx が使えません（runner-tools-install.sh が ~/.docker/config.json の cliPluginsExtraDirs に足しているはずです。make runner-tools を流し直し、brew info docker-buildx の caveats と見比べてください）" >&2
	runner_exec docker compose version \
		|| echo "  NG: docker compose が使えません（runner-tools-install.sh が ~/.docker/config.json の cliPluginsExtraDirs に足しているはずです。make runner-tools を流し直し、brew info docker-compose の caveats と見比べてください）" >&2
	echo "--- .path の PATH から node / npx / cc ---"
	# .path が PATH の正（runsvc.sh が丸ごと上書きする）。それだけを頼りに引けるかを見る。
	if sudo -u "$RUNNER_USER" -H env -i HOME="$home" PATH="$(<"$path_file")" bash --noprofile --norc -c 'command -v node npx cc'; then
		echo "  OK: .path の PATH で node / npx / cc が見える"
	else
		echo "  NG: .path の PATH では node / npx / cc が見えません（fnm で node を入れ、fnm default を設定してください。cc は xcode-select --install）" >&2
	fi
	echo "--- iOS ビルドの前提（xcodebuild / ruby 3.x / bundler / bun）---"
	# Xcode 本体が無いホストは NG にせず、表示だけにする（iOS ビルドを回さないホストもある）。
	# xcodebuild は xcode-select の指す先を使う（ジョブと同じ最小環境で見る）。
	if [ -d "$XCODE_APP" ]; then
		runner_exec xcodebuild -version \
			|| echo "  NG: xcodebuild が動きません（sudo xcode-select -s ${XCODE_APP%/}/Contents/Developer と sudo xcodebuild -license accept を実行してください。make runner-tools を流し直しても整えます）" >&2
	else
		echo "  Xcode 本体が無いホスト（${XCODE_APP}）: xcodebuild は確認しない"
	fi
	# ruby / bundle / bun は、上の node と同じく .path の PATH だけを頼りに引く（システムの Ruby 2.6 より brew の Ruby が先か）。
	path_exec() { sudo -u "$RUNNER_USER" -H env -i HOME="$home" PATH="$(<"$path_file")" "$@"; }
	if v=$(path_exec ruby -v 2>&1) && [[ "$v" == "ruby 3."* ]]; then
		echo "  OK: ${v}"
	else
		echo "  NG: .path の PATH の ruby が 3.x ではありません（${v:-見つかりません}）。brew の ${RUNNER_RUBY_FORMULA} が .path の先にあるか確認してください（make runner-tools と make runner-setup を流し直す）" >&2
	fi
	if v=$(path_exec bundle -v 2>&1); then
		echo "  OK: ${v}"
	else
		echo "  NG: .path の PATH で bundle が動きません（${v:-見つかりません}）。bundler は brew の ${RUNNER_RUBY_FORMULA} に同梱されます" >&2
	fi
	if v=$(path_exec bun --version 2>&1); then
		echo "  OK: bun ${v}"
	else
		echo "  NG: .path の PATH で bun が動きません（${v:-見つかりません}）。./install.sh（lib/tools/bun.sh）で入れてください" >&2
	fi
else
	docker --version
	# docker-ce ホストの buildx / compose は公式 apt の plugin（このスクリプトは入れない）。
	# 無くてもここで止めず、後ろの検査まで流して案内だけ出す。
	docker buildx version \
		|| echo "  NG: docker buildx が使えません（docker.io ホストなら docker-buildx、Docker 公式 apt のホストなら docker-buildx-plugin を入れてください）" >&2
	docker compose version \
		|| echo "  NG: docker compose が使えません（docker.io ホストなら docker-compose-v2、Docker 公式 apt のホストなら docker-compose-plugin を入れてください）" >&2
	gcc --version | head -1
	echo "--- Runner.Listener の実 PATH から node / npx ---"
	# .env を見るだけでは、runsvc.sh が .path で PATH を上書きするバグを検知できない。
	# 稼働中の Listener の環境変数（/proc/<pid>/environ）が本当の PATH なので、それを検査する。
	# 再起動直後は Listener がまだ居ないことがあるので、少し待つ。
	pid=""
	for _ in 1 2 3 4 5 6 7 8 9 10; do
		pid=$(pgrep -u "$RUNNER_USER" -f Runner.Listener | head -1 || true)
		[ -n "$pid" ] && break
		sleep 1
	done
	if [ -n "$pid" ]; then
		listener_path=$(tr '\0' '\n' <"/proc/$pid/environ" | sed -n 's/^PATH=//p' | head -1)
		if [[ ":$listener_path:" != *":$home/.local/share/fnm/aliases/default/bin:"* ]]; then
			echo "  NG: Runner.Listener (pid $pid) の PATH に $home/.local/share/fnm/aliases/default/bin がありません" >&2
			echo "      PATH=$listener_path" >&2
			echo "      sudo systemctl restart $unit を実行してください（.path は ${path_file}）" >&2
		elif sudo -u "$RUNNER_USER" -H env -i HOME="$home" PATH="$listener_path" bash --noprofile --norc -c 'command -v node npx'; then
			echo "  OK: Runner.Listener (pid $pid) の PATH で node / npx が見える"
		else
			echo "  NG: Runner.Listener (pid $pid) の PATH では node / npx が見えません（fnm で node を入れ、fnm default を設定してください）" >&2
		fi
	else
		echo "  Runner.Listener が見つかりません（起動直後なら数秒待って systemctl status $unit を確認）" >&2
	fi
fi
echo "--- コンテナ内の名前解決 ---"
# docker build 中の DNS 障害は、デプロイが長時間待ってから落ちて初めて気づくため
# セットアップ時点で検知する。自動修正はしない（/etc/docker/daemon.json の "dns" はホスト固有）。
if [ "$OS" = Darwin ]; then
	runner_exec docker run --rm alpine nslookup proxy.golang.org >/dev/null 2>&1 \
		|| echo "  NG: コンテナから名前解決できません (colima の dns 設定を確認: README の GitHub Actions self-hosted runner 節)" >&2
else
	docker run --rm alpine nslookup proxy.golang.org >/dev/null 2>&1 \
		|| echo "  NG: コンテナから名前解決できません (docker の dns 設定を確認: README の GitHub Actions self-hosted runner 節)" >&2
fi
echo "--- NOPASSWD sudo ---"
sudo -l -U "$RUNNER_USER" | grep -i nopasswd || echo "  NOPASSWD が見つかりません" >&2
echo "--- runner サービス ---"
if [ "$OS" = Darwin ]; then
	run_svc status || true
else
	systemctl is-enabled "$unit" || true
	systemctl is-active "$unit" || true
	echo "--- runner のグループ反映（稼働プロセス）---"
	# gsr-helper の doctor（job.dockergroup）と同じ判定。「グループ追加済みなのに
	# permission denied が出続ける」= 稼働プロセスへの未反映を切り分けるため。
	# 上で見つけた Listener（pid）をそのまま使う。
	if [ -n "$pid" ]; then
		docker_gid=$(getent group docker | cut -d: -f3)
		# Groups 行だけを見る。status 全体を grep すると Pid や Uid の数値に当たる。
		groups_line=$(awk '/^Groups:/{$1=""; print}' "/proc/$pid/status")
		if printf ' %s ' $groups_line | grep -q " ${docker_gid} "; then
			echo "  OK: Runner.Listener (pid $pid) は docker グループを持っている"
		else
			echo "  NG: Runner.Listener (pid $pid) に docker グループが反映されていない" >&2
			echo "      sudo systemctl restart $unit を実行してください" >&2
		fi
	else
		echo "  Runner.Listener が見つかりません（起動直後なら数秒待って systemctl status $unit を確認）" >&2
	fi
fi

echo
if [ "$OS" = Darwin ]; then
	cat <<EOS

次にやること（このスクリプトからは検証できない）:

  ラベル
    runner のラベルに macOS と ARM64 が付いていること。runs-on: [self-hosted, macOS, ARM64]
    は 3 つを AND で要求し、欠けているとジョブはエラーにならず無期限に queued で止まる。
    $home/Library/Logs/$label/stdout.log で Listening for Jobs の後に Running job が出れば付いている。

  ログイン
    runner も colima も runner ユーザーの LaunchAgent なので、そのユーザーが macOS にログインして
    いる間だけ動く。再起動後も動かすには、そのユーザーの自動ログインを設定する。

  runner group の対象リポジトリ（admin:org 権限が必要 / API から機械的に検証できない）
    org の Settings -> Actions -> Runner groups で確認する。
      - 対象リポジトリを「選択したリポジトリ」にし、使うリポジトリだけを明示的に追加する
      - public リポジトリへの提供は既定（提供しない）のまま変更しない
    NOPASSWD: ALL を入れた以上、ここが fork PR 経由で第三者のコードが
    この runner 上で走ることを防ぐ唯一の層になる。
EOS
else
	cat <<EOS

次にやること（このスクリプトからは検証できない）:

  ラベル
    runner のラベルに linux と x64 が付いていること。runs-on: [self-hosted, linux, x64]
    は 3 つを AND で要求し、欠けているとジョブはエラーにならず無期限に queued で止まる。
    journalctl -u $unit で Listening for Jobs の後に Running job が出れば付いている。

  runner group の対象リポジトリ（admin:org 権限が必要 / API から機械的に検証できない）
    org の Settings -> Actions -> Runner groups で確認する。
      - 対象リポジトリを「選択したリポジトリ」にし、使うリポジトリだけを明示的に追加する
      - public リポジトリへの提供は既定（提供しない）のまま変更しない
    NOPASSWD: ALL を入れた以上、ここが fork PR 経由で第三者のコードが
    この runner 上で走ることを防ぐ唯一の層になる。
EOS
fi
