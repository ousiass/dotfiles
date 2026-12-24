.DEFAULT_GOAL := help

.PHONY: help pull install update reset fugu swarm-console runner-setup runner-tools clean clean-system clean-timer diag test

help: ## このヘルプを表示
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

pull: ## ローカル変更を stash しつつ git pull --rebase
	git pull --rebase --autostash

install: ## dotfiles と各種ツールをセットアップ（idempotent）
	./install.sh

update: ## インストール済みツールを最新版に更新
	./update.sh

reset: ## ツールを一括削除して install.sh で再インストール（検証用）
	./reset-tools.sh

fugu: ## Fugu だけ単独でインストール（~/.env の SAKANA_API_KEY を使う）
	./install.sh fugu

swarm-console: ## swarm-console だけ単独でインストール（~/bin/swarm-console に sha256 照合して配置 → systemd ユーザーサービス登録。config.toml が無ければ起動せず手順を表示。配置済みならバイナリは触らない）
	./install.sh swarm_console

runner-setup: ## GitHub Actions self-hosted runner ホストをセットアップ（runner 本体の取得・登録とサービス化まで。.path が PATH の正。sudo 必須。登録先の org に既定は無く、端末なら gh の一覧から番号で選ぶ（RUNNER_ORG=<org> は初期選択）。端末が無ければ RUNNER_ORG=<org> が必須で、無いと止まる。RUNNER_USER / RUNNER_DIR / RUNNER_NAME / RUNNER_GROUP / RUNNER_REPLACE でも上書き可。macOS は XCODE_APP（Xcode.app の場所）も可。Linux と Apple Silicon の macOS）
	sudo env RUNNER_USER="$(RUNNER_USER)" RUNNER_DIR="$(RUNNER_DIR)" RUNNER_ORG="$(RUNNER_ORG)" RUNNER_NAME="$(RUNNER_NAME)" RUNNER_GROUP="$(RUNNER_GROUP)" RUNNER_REPLACE="$(RUNNER_REPLACE)" XCODE_APP="$(XCODE_APP)" bash ./runner-host-setup.sh

runner-tools: ## runner のジョブが使うツール（macOS は brew で colima/docker/fnm/gh/jq/ruby@3.4 など。Xcode.app があれば xcode-select の切り替えとライセンス同意も sudo -n で試す）の足りないものだけ入れる。何度でも可
	./runner-tools-install.sh

clean: ## キャッシュ類を掃除（消しても再生成されるものだけ）
	./cleanup.sh

clean-system: ## sudo が必要な掃除（journal / snap / fstrim）
	./cleanup.sh system

diag: ## 容量と I/O の現状を表示（何も消さない）
	./cleanup.sh diag

clean-timer: ## 週次の自動掃除を systemd timer に登録（sudo 不要）
	@mkdir -p $(HOME)/.config/systemd/user
	@ln -sf $(CURDIR)/systemd/dotfiles-cleanup.service $(HOME)/.config/systemd/user/
	@ln -sf $(CURDIR)/systemd/dotfiles-cleanup.timer $(HOME)/.config/systemd/user/
	systemctl --user daemon-reload
	systemctl --user enable --now dotfiles-cleanup.timer
	@systemctl --user list-timers dotfiles-cleanup.timer --no-pager

test: ## 回帰テストを実行（cleanup.sh / runner-path-guard.sh / runner-host-setup.sh / runner-tools-install.sh / swarm-console の install / agent-skills のリンク / cloudflared の apt ソース / bash 3.2 可搬性 / evals の dry 配線 / ousiass-design スキルの同期と検出レシピ / スキルに omp 自身への /exit 指示が無いこと / issue-ready の結果 JSON（区分 category を含む）・pr-batch の進み具合コメントの契約 / merge-sweep の 3 か所の同期と禁止事項の文面・進み具合と最終報告のコメントの例・ベースが違う PR を外さないこと / desktop-qa の MCP クライアント / git 事前ガードと閉じキーワード検査 / merge-sweep の補助スクリプト（stage の許可リスト・結果コメントの必須化・mktemp・3 版の同期） / pr-flow の引数の解釈・マージの条件（gh をスタブにして head SHA の一致・CI・コンフリクトを確かめ、条件を満たすときだけ --merge --match-head-commit でマージすること）と 3 か所の同期 / 実装開始前のベース最新化（worktree を origin/<base> 起点にし、issue-sweep の最新化の失敗を黙殺しないこと・pr-flow の最新ベース取り込みの基準）の 3 か所の同期 / spinoff の起票に上限が無く、残った draft を起票すること / omp の thinking が task は medium、主セッション等は high であること / fish の conf.d が /mnt/nvme/tmp のあるマシンだけ TMPDIR を設定し、指定済みの値は上書きしないこと）
	./tests/cleanup_test.sh
	./tests/runner_path_guard_test.sh
	./tests/runner_host_setup_test.sh
	./tests/runner_tools_install_test.sh
	./tests/swarm_console_install_test.sh
	./tests/agent_skills_link_test.sh
	./tests/cloudflared_install_test.sh
	./tests/portability_test.sh
	./tests/evals_dry_test.sh
	./tests/ousiass_design_check_test.sh
	./tests/desktop_qa_skill_test.sh
	./tests/skill_no_self_exit_test.sh
	./tests/git_guard_test.sh
	./tests/issue_ready_pr_batch_test.sh
	./tests/pr_flow_test.sh
	./tests/base_refresh_skills_test.sh
	./tests/merge_sweep_scripts_test.sh
	./tests/spinoff_issue_test.sh
	./tests/omp_model_roles_test.sh
	./tests/fish_tmpdir_test.sh
