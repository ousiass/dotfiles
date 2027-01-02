> 注: このファイルは `~/dotfiles` リポジトリ全体（fish / nvim / tmux / install scripts / `.claude/` 配下のスキル類すべて）の変更履歴です。

## [Unreleased]

### 🔧 Improvements / 改善

- Add the input-only border token `--border-field` to the Ousiass design skills / `ousiass-design-guide` と `ousiass-design-check`（`.claude` / `.codex` 両方）に入力欄専用のトークン `--border-field`（Light `#86868a` / Dark `#6b6b6e`、色見本つき）を追加した。`--border` はページの区切りだけに使い、入力欄の状態（hover `--mute`・focus-visible `--focus`・エラー `--danger`・disabled .4）を定めた。check は入力欄の枠に `--border` を使っていれば指摘する（C14）。入力欄は選択中・ホバー中の行の上に置かず、行の中で編集させる入力欄だけは枠を `--mute` にする（C14 は指摘せず、行の中で `--mute` 以外の枠なら指摘する）。タグ欄の外枠も `--border-field` にした。基準の固定 SHA は brand-guide `151d515`（`--border-field` を足した PR #108 のマージコミット）
- Lower the omp `task` role thinking to medium / `omp/config.yml` の `modelRoles.task` と `retry.fallbackChains.task` の先頭（`cursor/claude-sonnet-5-6`）の thinking を `high` から `medium` に下げた。`@task` を使う実装・レビューのサブエージェント（`develop`/`review`/`task`）が対象で、`default`/`plan`/`advisor`/`slow`/`vision` は `high` のまま。bundled の `reviewer`/`security-reviewer` は `task.agentModelOverrides` を `@default` に変えて `high` のまま（フォールバックも `fallbackChains.default`）。`omp/README.md` と `omp/skills/harness-model/SKILL.md` も合わせ、回帰テスト `tests/omp_model_roles_test.sh` を `make test` に追加
- Bump omp `modelRoles` and cursor `retry.fallbackChains` to Claude 5.6 / `omp/config.yml` の `modelRoles`（`default`/`task`/`plan`/`advisor`/`vision` を `anthropic/claude-sonnet-5-6:high`、`slow` を `anthropic/claude-opus-5-6:high`）と `retry.fallbackChains` の cursor 側（`cursor/claude-sonnet-5-6:*`・`cursor/claude-opus-5-6:high`）を Claude 5.5 から 5.6 に更新。`omp/README.md` と `omp/skills/harness-model/SKILL.md` も合わせた

### 🐛 Bug Fixes / バグ修正

- Repair git hook failures in `issue-sweep` instead of stopping (`.claude` / `.codex` / `omp/skills`, `-en`) / `issue-sweep` に git フック（pre-commit / pre-push）失敗時の対応が無く、準備不足で止まりうる状態だったのを、`pr-flow` / `pr-batch` / `merge-sweep` と同じく迂回せず原因を直すようにした。`--no-verify` は付けず、`core.hooksPath` は上書きせず、テストの削除・skip・緩和もしない。新しい worktree の準備不足（依存パッケージ未インストール、指定ツール版の未使用。例: `GOTOOLCHAIN=go1.26.12` / `go.mod` の toolchain）なら確認を取らずに準備して同じ commit / push を再実行する。修正の試行は最大 3 回で、止めるのは上限超過か秘密情報・権限・課金など利用者の対応が要るときだけ。実装プロンプトと CI fix プロンプトにも同じルールを載せ、回帰テスト `tests/issue_sweep_hook_repair_test.sh` を `make test` に追加
- Resume `pr-flow` from the unfinished step instead of failing on a stale head, and release drafts (`.claude` / `.codex` / `omp/skills`) / `pr-flow` を同じ引数で呼び直すと、前回の push で head が動いて古い `--head` と食い違い、ドラフトも残ったまま止まっていたのを直した（#120）。push は `scripts/resume.sh push` が「push 前 → push 後」を git の共通ディレクトリに記録してから行うので、直後に中断しても自分の push だと分かる。呼び直しでは head・ドラフト・チェックを取り直し、自分の push で動いただけなら残りの工程を続ける（マージはしない。push 後の head を `--head` に渡す新しい依頼が要る）。それ以外の更新（他人の push・解除したドラフトが戻された）は、差分を示して止まる。`--merge` のときは、指摘が残らず・コンフリクトなし・CI が全部通ったドラフトの PR を `merge-pr.sh --ready` で解除する
- Align Ousiass design skills with the brand-guide app UI rules (`f9e28d2`) / `ousiass-design-guide` と `ousiass-design-check`（`.claude` / `.codex` 両方）を brand-guide main `f9e28d2`（PR #106 のマージコミット）に合わせた。アプリ画面の文字 5 段の 13px・15px を違反にしないようにし、角丸・枠なしのカード・フォーカスリング・部品の状態・Nefos 共通アイコン枠・行長を反映した。下が写真・映像・白い資料になりうる浮かぶガラス（フローティングツールバーを含む）は不透明にする
- Start every implementation from the latest `origin/<base>` and let `pr-flow` take in the latest base (`.claude` / `.codex` / `omp/skills`, `-en` variants, `references/`) / 実装開始前のベースを `origin/<base>` 起点にそろえ、`pr-flow` が最新のベースを自動で取り込むようにした（#108）。`pr-flow` は `--fix` のとき、ベースが遅れている（`mergeStateStatus` が `BEHIND`）／コンフリクトしている（`CONFLICTING`）PR に、`git fetch origin` のうえ `git merge --signoff --no-ff origin/<base>` で最新のベースを取り込んで続行する（rebase・force push・`--no-verify` は使わない）。機械的に解ける範囲（競合の無いマージ・両側の追記・整形だけの差など）は自動で解消し、同じ行・同じ関数を両側が違う意味で変えている・仕様や API の意図がぶつかる・テストの期待値を変えるしか無い、といった仕様判断・設計判断が要るコンフリクトだけを `git merge --abort` して `判断待ち` で止める基準を手順に明文化した（取り込みの push で head が変わるので同じ実行ではマージしない）。`bug-fix-wt` は `git branch --show-current` 依存をやめて `--base <branch>` を受け取り、`git fetch origin` 後の最新の `origin/<base>` から worktree を切る（`-en` と `.claude` / `.codex` の `references/worktree-setup.md` も同じ内容に）。`impl-wt` は `--base`（省略時は開始時のブランチ）を受け取り、`git worktree add --no-track -b <作業ブランチ> <パス> origin/<base>` と起点を明示する（`references/worktree-setup.md`・`branch-naming.md`）。`issue-sweep`（`.claude` / `.codex` / `omp/skills` と `-en`）は、バッチの worktree をローカルの `<base>` ではなくフェッチ直後の `origin/<base>` から切り、ラウンドごとの最新化の `|| true` による失敗の黙殺をやめた（3 回まで取り直し、取れなければ `BASE_REFRESH=failed` としてそのラウンドの新規起動を見送り、連続 5 ラウンド失敗で打ち切る。オーナーの checkout を動かす `git pull --ff-only` も廃止）。前回の残存 worktree／ブランチを再利用するときは、最新の `origin/<base>` との差分を確認し、遅れていれば `git merge --signoff --no-ff origin/<base>` で取り込む手順を `bug-fix-wt`・`impl-wt`・`issue-sweep` に入れた。`.claude/README.md` と `omp/README.md` の説明と、回帰テスト `tests/base_refresh_skills_test.sh`（`make test`）も合わせた
- Relax `issue-ready` readiness criteria (`.claude` / `.codex` / `omp/skills`) / `issue-ready` のレディ判定を緩めた（#106、nefos-base#166 と同じ方針）。「Issue に書かれていないことは『足りない』側に倒す」を廃止し、コードや仕様書を読めば実装者が妥当な判断で着手できる粒度なら ready に通す（`not_ready` は、本当にユーザー判断が割れる仕様上の未決と、何をするか自体が不明なときだけ）。バグの再現手順（前提の環境・ログインの方法・データ）は機械的な必須をやめ、内部バグ・スピンオフはコード上の対象箇所と症状・期待挙動で ready に通す（再現手順の不足を理由にするのは、症状の説明だけでは何が起きているか特定できないときに限る）。出力 JSON の形式・`maybe_done` / `needs_verify` の区分・読み取り専用ルールは変えていない。
- Make `merge-sweep` progress and result comments reliable / `merge-sweep`（`.claude` / `.codex` / `omp/skills` の 3 版を同じ文面・同じスクリプトに）の統合 PR のコメントを、補助スクリプト `scripts/progress.sh`・`open-pr.sh`・`finish.sh`（共通部品 `lib.sh`）だけで書くようにした。ousiass-license #166 の進み具合が許可外の stage `done`（`pr-batch` の語）で書かれた・結果のコメントが書かれなかった、nefos-base #93・#100 で統合 PR がドラフトでなく進み具合も結果も 0 件だった（手順が散文だけで実行できるコマンドが無く、書き忘れても気づけなかった）、mam #1273 で PR 本文の共有の一時ファイル `/tmp/ms_body.md` が別の実行と混ざった、の 3 件への対応。`progress.sh` は stage を許可の 10 個（`reviewing`・`merging`・`resolving-conflict`・`fixing`・`local-checks`・`ci-waiting`・`ci-fixing`・`ready`・`needs-decision`・`failed`）に絞り、`--current` の付け方も検証して 1 件のコメントを書き換える（無ければ作る）。`open-pr.sh` は統合 PR をドラフトで作る手順の中で最初の進み具合のコメントを作る。`finish.sh` は成功・失敗・判断待ち・全部外れたのどの終わり方でも最終報告の前に実行し、進み具合を止まる段階へ・`ready` ならドラフトを外し・結果のコメントを 1 件足し（同じ内容なら増やさない）、読み直して足りなければ非 0 で終わる（`head_sha` が統合 PR の head と違うときも）。PR 本文・コメント本文の一時ファイルは実行ごとの `mktemp`。`tests/merge_sweep_scripts_test.sh` を `make test` に追加（gh をスタブにして上の挙動と 3 版の同期を確かめる）
- Stop dropping PRs with a different base in `merge-sweep` / `merge-sweep`（`.claude` / `.codex` / `omp/skills` の 3 版を同じ文面に）が、PR の元のベース（`baseRefName`）が統合 PR のベース `<base>` と違うだけでは組から外さないようにした（手順 0 の外す条件から「ベースが `<base>` と一致しない」を削除。OPEN でない・ドラフト・レビューで危ない・両方の意図を残せないコンフリクトは変えない）。`<base>` から切ったまとめのブランチへ、ほかの PR と同じく `git merge --signoff --no-ff`・コンフリクト解消・直しで取り込む。レビュー用の差分は `git diff origin/<baseRefName>...<head>`（PR 自身のベースからなので、その PR の変更だけが出る）にし、ベースが違うときはまとめのブランチへ実際に入る差分 `git diff origin/<base>...<head>` と `git log --oneline origin/<base>..<head>` も見て（ベース側のブランチの別の変更も一緒に入るため）、最終報告の「PR ごと」の表（元のベースの列を追加）と統合 PR の本文に控える。`mergeable` は PR 自身のベースに対する値なので、取り込めるかの判断には使わない。マーカー・JSON のキー・stage / status の値は変えていない。`tests/issue_ready_pr_batch_test.sh` に、3 か所の文面と、実際の git でベースが違う PR の差分が PR の変更だけになり `--signoff --no-ff` で取り込めることの検査を追加
- Ask per PR before dropping unmergeable PRs in `pr-batch` / `pr-batch`（`.claude` / `.codex` / `omp/skills` の 3 版を同じ文面に）で、マージできない PR（ドラフト・fork・必須レビュー不足・ベース違い）が 1 つでもあれば、どの PR もマージせず `判断待ち` で止まり、最終報告の「聞きたいこと」に PR ごとに「組から外してよいか」と理由を書くようにした。全部に答えが出てから 1 回だけ決め、全部「外してよい」なら外した PR を除いた同じ引数で新しく 1 回走らせて残りを続ける（外した PR は開いたまま）。「外さない」が 1 つでもあれば出し直さず止まったまま。手順 1 で直しきれず残った PR も同じ聞き方にし、手順 4（ベースへ入った後の PR のマージ失敗）は再実行では外せないと明記。`tests/issue_ready_pr_batch_test.sh` に 3 版の文面の確認を追加
- Remove the omp self-exit step from `merge-closeout` / `merge-closeout` から omp 自身がペインを終了する手順（`/exit` → `cd ~` → `clear`）と最終結果の「omp 終了」行を削除。ペインの終了は swarm-console の `pane_close`（窓口役）が行う。`.claude/CLAUDE.md` の完了報告にも「ペインの終了は窓口役がやる。自分ではせず、報告にも未実施と書かない」を追記し、`omp-instruction-card`・`pr-merge`・`omp/README.md` の終了処理への言及を整理

### ✨ New Features / 新機能

- Set `TMPDIR=/mnt/nvme/tmp` in fish when the directory exists / `fish/conf.d/tmpdir.fish` を追加。`/mnt/nvme/tmp` があるマシンだけ `TMPDIR` を設定し、指定済みの値（親の環境・`~/.env`）は上書きしない。回帰テスト `tests/fish_tmpdir_test.sh` を `make test` に追加し、CI の `test` ジョブで fish を入れるようにした
- Add `category` to `issue-ready` result (`.claude` / `.codex` / `omp/skills`) / `issue-ready` の判定 JSON に区分 `category`（`ready`・`not_ready`・`maybe_done`〔閉じ忘れ候補〕・`needs_verify`〔確認待ち〕）を追加し、nefos-base PR #87（#77）・`dependencies.md` §3.1 v1.25 にそろえた。`maybe_done`・`needs_verify` は `ready: false`、`category` は省略でき、旧形式（`category` なし）も読める。手順に、レディの観点より前に区分を確かめる段を足した（両方に当たるときは `needs_verify` を優先。具体的な証拠があるときだけ選ぶ。選んだらレディの観点は確かめず、Issue を閉じない・ラベルを付けない・コメントしない）。`scripts/emit-result.sh` の第 2 引数で区分を受け取れる（`true` / `false` も従来どおり使える。キーは `number` → `ready` → `category` → `reasons` → `checked_at` の順）。3 か所（codex の frontmatter 2 行だけ違う）を同期し、`tests/issue_ready_pr_batch_test.sh` に区分と手順の文面の検査を追加
- Add `pr-flow` skill (`.claude` / `.codex` / `omp/skills`) / `/pr-flow <PR> [--fix] [--post-comments] [--merge] [--head <SHA>]` を追加。Nefos Base の単発 PR フロー（nefos-base Issue #50）が呼ぶ、PR 1 本のスキル。状態・head・ベース・CI・コンフリクトを確かめ、PR の差分と既存の指摘をレビューし、旗を選んだものだけ行う（既定は安全側：コードを直さない・GitHub へ書かない・マージしない）。`--fix` は worktree で直してテストし `git commit -s` で `git push origin HEAD:refs/heads/<PR のブランチ>`、`--post-comments` は結果を PR にコメント 1 件で投稿、`--merge` はレビュー OK・CI 通過・コンフリクトなしのとき `gh pr merge <PR> --merge --match-head-commit <SHA>` でマージ。`--merge` があっても 40 桁の `--head` が無い・PR の `headRefOid` と違う（push で head が変わった）ときはマージせず、理由を報告する。旗のあとの条件の行が旗と食い違うときは安全側にして報告し、引数が読めなければ何もせず `失敗`。`scripts/parse-args.sh`（引数の解釈）と `scripts/merge-pr.sh`（マージ条件の確認とマージ）を持ち、`tests/pr_flow_test.sh`（gh をスタブにした回帰テスト。`make test` に追加）で固定。マージ手順は、紐付いた Issue を `gh issue view <n> --json state` で 1 件ずつ確かめて OPEN（または読めない）ならマージしない／マージ操作のあとに state が読めないときは読み直し、それでも読めなければ `merge-pr.sh` が終了コード 12 で「マージされたか確認できない」を返し、「マージしていない」とは報告せず `判断待ち`／直しの push が無いのに CI が未了のときは最大 30 分だけ待ち、待ったあとも head・CI・コンフリクトを確かめ直す／`merge-pr.sh` の終了コード 1・2 の扱いと `--check` に 40 桁の head SHA が要ることを SKILL.md に明記／`git fetch` は `+refs/heads/<base>:refs/remotes/origin/<base>` のように refspec を明示、とした
- Add git pre-guard and closing-keyword check for Claude Code and omp / `git` / `gh` の事前ガード `.claude/hooks/guard-git.sh` を追加。Claude Code は `settings.json` の `PreToolUse`（matcher `Bash`）、omp は `omp/extensions/git-guard.ts`（`tool_call` で同じスクリプトを呼ぶ）から使い、判定ロジックは 1 本に共有する。`git commit` の `-s` なし・`--amend`・メッセージ中の閉じキーワード、`git merge` の `--signoff` なし（`--abort` `--continue` `--quit` は許可）、`--no-verify`、`git push` の force、`git rebase`、`git reset --hard`、`-c core.hooksPath`、`gh pr merge` の `--squash` `--rebase` `--admin` `--auto` を exit 2 と 1 行の理由でブロックする。`&&` `;` `|` `bash -c` でつないだコマンドも検査し、文字列中の語は誤検知しない。`.claude/CLAUDE.md` に「コミットは `git commit -s`、merge は `--signoff`」と「Git ガード」を追記。`tests/git_guard_test.sh` を `make test` に追加
- Sync Ousiass design skills with brand-guide PR #103 (toast glass, glass over white, neutral pill) / `ousiass-design-guide` の要約と `ousiass-design-check`（`.claude` / `.codex` 両方）を brand-guide PR #103 に合わせた。C4 の「中立の『下書き』だけは `--mute`」を、中立のステータスピルは地 `--surface-sel`・文字 `--mute-on-soft`・`--r-full`・縁なし（見本 `.pill.neu`）で状態色のピルとは別の形、に置き換えた。C11 に、浮かぶガラス（ポップオーバー・トースト・上のバー・ナビ）の下が写真・映像・白い資料になりうる画面では不透明の `--surface` `#1c1c1a`（縁 `--surface-border`・ハイライト `--surface-highlight`）にし、ガラスの濃さを上げる・縁取りを足す・スクリムを敷くはしない、を追加（白い下地の上のガラスは `--ink` 2.74:1）。検出レシピ 3 本と見本（`finding-glass-over-white.html` / `pass-opaque-over-white.html` / `finding-neutral-pill-mute.html`）・テストを追加。ガイドの固定 SHA を `2aa23ad`（フル SHA `2aa23ad52c9fb664c6ff5857312e26aa055a6726`。PR #103 の head。#103 のマージ後に上げ直す）にした。#93 に積んでいる
- Update brand-guide pinned SHA to `ff36156` / `ousiass-design-guide` と `ousiass-design-check`（`.claude` / `.codex` 両方）が基準にする brand-guide の固定 SHA を旧版から `ff36156`（フル SHA `ff36156d9e0c9cae9d679d3ff4bf0e7fc8049041`）に更新した。`brand-guide.md` の取り込み時点・ソース URL、`check-criteria.md` の固定 SHA、テストのフィクスチャのコメントを差し替えただけで、#102 マージに合わせて提案値の扱いを公開値に変えた（値は同じ）
- Add worktree prep, pre-return check and post-merge watch to omp skills / sweep 系・`bug-fix-wt`（`sweep-common-en` / `bug-fix-wt-en` にも同内容）は cwd が無い・リポジトリのルートのとき、最初に `git fetch origin` → `git worktree add --no-track -b <branch> /mnt/nvme/<org>/.wt/<名前> origin/<base>` で worktree を作り、push は `git push -u origin HEAD:refs/heads/<branch>` と宛先を明示する。`pr-report` に「返却前の確認」（PR URL・head 40 桁・`gh api compare` のコミット本数・Signed-off-by と GitHub Verified を分けた署名・PR 本文・CI・mergeStateStatus。「本文は Refs #N だけ」なら `gh pr edit --body` で直してから書く）を足し、`bug-fix-wt` と single-pr の sweep が最後に書く。`omp-done-check` はその欄を `gh` で突き合わせる。`merge-closeout` はマージ後に base の push で動く CI と自動リリースを `gh run watch` で待ち、run id・結果・新しいタグ・Release（無ければ「リリースのワークフローなし」）を報告する。リリースは手動で出さない
- Add `desktop-qa` skill / Windows 実機のデスクトップアプリを puppet-remo（Nefos Remote）の MCP で QA するスキルを `.claude/skills/desktop-qa/` に追加。接続・操作権 → CI の Windows 成果物（無ければクロスビルド）→ 入れる前の状態の記録 → 対象リポジトリの `qa/desktop-checklist.md` を 1 項目ずつ OK/NG・根拠・スクショ → 片づけ → レポート。今の道具（screenshot・get_ui_tree・launch_app・クリップボードなど）での手順を基本に、ファイル転送・許可コマンド実行・出るまで待つ道具が足されたときの分岐を書いた。チェックリストの例は nefos-inbox（PR #459 の 11 項目を一般化）と nefos-veil（「AI 変換中」ラベル・素顔・仮想デバイス名）。MCP クライアント `scripts/remo.py` はトークンを出力に出さず、セッション ID を保存して呼び出しをまたいで操作権を保つ（`tests/desktop_qa_skill_test.sh` が偽サーバーで確認）
- Add progress and result comments to `merge-sweep` / `merge-sweep`（`.claude` / `.codex` / `omp/skills` の 3 版を同じ文面に）が、Nefos Base の読む進み具合と最終報告を統合 PR のコメントに残すようにした。最初に取り込めた PR の時点で統合 PR をドラフトで作り（全部外れたら作らない）、`<!-- nefos-base:merge-sweep:progress -->` で始まるコメントを 1 件だけ作って、段階が変わるたびに `gh api` の PATCH で同じコメントを書き換える（マーカーのあとに JSON コードブロック 1 つ `{"version":1,"stage","current_pr","included","excluded","pending","ci_fix_count","updated_at"}`、その下に人向けの 1 行。`stage` は `reviewing`・`merging`・`resolving-conflict`・`fixing`・`local-checks`・`ci-waiting`・`ci-fixing`・`ready`・`needs-decision`・`failed` の固定の英字）。止まるとき（`ready`・`needs-decision`・`failed`）に `<!-- nefos-base:merge-sweep:result -->` のコメントを 1 件足し（`{"version":1,"status":"ready|needs-decision|failed|no-pr","base","branch","integration_pr","head_sha","ci","included","excluded","close_candidates","untested","decision_needed"}`）、`ready` なら `gh pr ready` でドラフトを外す。全部外れて PR が無いときは `no-pr` の JSON を最終報告にだけ載せる。同じ JSON は最終報告にも入れる。マーカー・stage・JSON の各項目は SKILL.md の表にまとめた。マーカーの形（行頭の `<!-- nefos-base:… -->`）と JSON は `pr-batch` の `nefos-base:pr-batch` コメントにそろえ（`pr-batch` 自体は変えない）、`pr-batch` が段階ごとに 1 行を足すのに対し、こちらは進み具合を 1 件書き換える。元の PR には引き続き何も書かず、統合 PR もマージしない。元の PR を閉じるのは統合 PR のマージ後に呼び出し元（Base）で、スキルの説明をその書き方に直した。`tests/issue_ready_pr_batch_test.sh` に、SKILL.md の例の JSON がマーカー・キーの順・stage / status の値・型の表どおりかの検査を追加
- Add `merge-sweep` skill (`.claude` / `.codex` / `omp/skills`) / `/merge-sweep #<pr>… [--base <base>] [--max-fix <N>]` を追加。開いている複数の PR を、最新の `origin/<base>` から切った `merge-sweep/<UTC の日時>` のブランチへ、PR ごとに「レビュー（バグ・仕様や Issue との食い違い・テスト不足・セキュリティ、PR に付いた未解決の指摘・bot の指摘も拾う）→ `git merge --signoff --no-ff` → コンフリクトを両方の意図を残して解消 → まとめのブランチ側で直す」と進めて取り込み、ベースへ統合 PR を 1 本出し、CI の全ジョブが終わるまで待つ（落ちたら `--max-fix`（既定 3）まで追加コミットで直す。超えたら `判断待ち`）。元の PR のブランチには push せず、元の PR へのコメント・返信・resolve・close もしない。統合 PR もマージせず、本文は `Refs #N` のみ（`Fixes` / `Closes` は書かない）。入れないほうがいい PR は組から外して続け、全部外れたら PR を作らず止める。マージ後に閉じる候補として、取り込んだ元の PR の番号を最終報告に並べる。`pr-batch` は変えない。`tests/issue_ready_pr_batch_test.sh` の同期チェックと禁止事項の文面チェックに merge-sweep を追加
- Add `issue-ready` and `pr-batch` skills (`.claude` / `.codex` / `omp/skills`) / Nefos Base が呼ぶ 2 つのスキルを追加（#96・#97、nefos-base `docs/architecture/dependencies.md` §3）。`issue-ready` は `/issue-ready #<番号> [--json]` で、Issue が実装にそのまま進められるか（実装は目的・受け入れ条件・範囲と仕様書との合致、バグは再現手順・期待する動き・実際の動き）を質問なしで判定し、`--json` では標準出力の最後に `{"issue_ready": {"number", "ready", "reasons"（1 件 200 字・10 件まで）, "checked_at"}}` を 1 行で返す（`scripts/emit-result.sh` が上限と `ready` / `reasons` の矛盾を保つ）。Issue・ラベル・リポジトリには何も書かない。`pr-batch` は `/pr-batch #<pr>… [--review fix|ai] [--base <base>] [--max-fix <N>]` で、各 PR の指摘の対応とコンフリクトの解消 → `pr-batch/<日時>` へマージコミットで集める → CI を 1 回 → ベースへマージコミットでマージ → 各 PR のマージ済みを確認（なっていなければその PR をマージコミットでマージ）→ まとめのブランチを削除、まで無人で進める。直しの回数が `--max-fix` を超える・テストを消すしか無い・利用者の操作が要る・マージできない理由が残った PR があるときは、どの PR もマージせず最終報告の状態を `判断待ち` にして止める。各段階に入るたび、PR に `<!-- nefos-base:pr-batch {"batch": …, "step": …, "attempt": …} -->` の 1 行を付ける（`scripts/progress-comment.sh`）。`tests/issue_ready_pr_batch_test.sh` を `make test` に追加 omp 19.5.1 は `~/.claude/skills` を読まない（`skills.enableClaudeUser` が設定に無い）ため、`omp/skills` にも同じ中身を置いた。`pr-batch` はテストの skip・無効化・期待値を消して通すこともしない。
- Add Dark soft glass tier to Ousiass design skills / `ousiass-design-guide` と `ousiass-design-check`（`.claude` / `.codex` 両方）で、Dark の面を三段（浮かぶガラス・ソフトガラス・不透明）にした（brand-guide PR #102 の提案値）。一覧・カード・設定のパネルなど普通の内容の面はソフトガラス（`--surface-soft` `rgba(20, 20, 18, .55)`・`blur(20px) saturate(1.4)`・縁 `--surface-soft-border` `rgba(255, 255, 255, .10)`・ハイライト `--surface-soft-highlight` `rgba(255, 255, 255, .05)`。`backdrop-filter` が無ければ `#1c1c1a` に `--surface-border` と `--surface-highlight`）で、浮かぶガラスより濃く縁も弱くする。不透明（`#1c1c1a`・縁 `.08`・ハイライト `.04`）は、ターミナル・ログ・コード・長い表・メール本文など文字がびっしり詰まった面と白い中身の上のモーダルだけ。行のホバー `#262624`・選択 `#2a2a2a` と Light は変えない。ソフトガラスは地と同じか少し暗い色味にし、落ち影は浮かぶガラスだけにする（ソフトガラスに影を付けない）。ソフトガラス上の文字は光の中心 `#212121` の合成後 `#1a1a19` で `--ink` 17.42:1・`--mute` 5.13:1（濃さ .55）。`ousiass-design-check` の C13 を三段に広げ、機械検出のレシピ 3 本（ソフトガラスのトークン・浮かぶガラスの値の取り違え・不透明の一覧）を追加。`tests/ousiass_design_check_test.sh` に捕まる例（`finding-surface-tier`）と通る例（`pass-dark-glow` の一覧ソフトガラス＋不透明のログ）・コントラストの計算の検査を追加
- Add Dark surface border and top highlight to Ousiass design skills / `ousiass-design-guide` と `ousiass-design-check`（`.claude` / `.codex` 両方）に、Dark の不透明の面（一覧・本文・表・カード・不透明モーダル。塗り `#1c1c1a`）は枠なしの一色にせず、縁 `--surface-border` `rgba(255, 255, 255, .08)` と上辺のハイライト `--surface-highlight` `rgba(255, 255, 255, .04)` を足す規定を追加（brand-guide PR #102 の提案値）。ガラスの縁（.18）より弱く、行のホバー `#262624`・選択 `#2a2a2a` には縁を付けず、Light は変えない。`ousiass-design-check` に C13 と機械検出のレシピ 2 本（縁なしの一色の面の候補・縁とハイライトのトークンの使用）を足し、`tests/ousiass_design_check_test.sh` に捕まる例（`finding-surface-flat.html`）と通る例（`pass-dark-glow.html`）の検査を追加
- Fix Ousiass dark page background and glass, add five guide proposals / `ousiass-design-guide` と `ousiass-design-check`（`.claude` / `.codex` 両方）で、ダークの地を「ベタ `#0e0e0e`・グラデなし」から brand-guide main `cd2d0fb5` の公開値（インク `--page` `#0e0e0e` の上に右上の光・左下の光・上下のフェード・粒の 5 枚。動きなし・`pointer-events: none`・`z-index: -1` にしない）に置き換え、斜めグラデ 1 枚・ベタ 1 色・`#000` / `#050505` を違反にした。ガラスはナビ・上のバー・ポップオーバー・モーダル・トースト・フローティングツールバーに使い、一覧・本文・表・カードは不透明 `#1c1c1a` のまま、光が見える端の余白かすき間を残す。`backdrop-filter` が無い環境と白い内容の上のモーダルは不透明 `#1c1c1a`。あわせて、ページ全体のスクロールバー（`:root` と子孫の両方に指定・B7）、等幅の主コンテンツの最小 14px（T9）、`--accent-soft` / 行ホバー上の補助文字は `--mute-on-soft`（C12）、行の選択肢はホバー `--row-hover`・選択 `--accent-soft`（C8）、`--shadow-modal` の Dark 40%（S3）を追加。検出レシピ・見本 HTML・`tests/ousiass_design_check_test.sh` も更新。ライトは変更なし
- Update Ousiass design guide for dark solid background and glass / `ousiass-design-guide` の `brand-guide.md` にダークのページ背景（ベタの `#0e0e0e`、グラデなし、`#000` は使わない）、不透明の面（`--surface` ダーク `#1c1c1a`・行ホバー `--row-hover` ダーク `#262624`・選択中 `#2a2a2a`）、浮いている部品だけのガラス（モーダル・ポップオーバー・ドロップダウン・トースト・重なるヘッダー。`rgba(20, 20, 18, 0.42)`・`blur(28px) saturate(1.7)`・`box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.28), 0 12px 32px rgba(0, 0, 0, 0.35)`。`backdrop-filter` が無い環境は `#1c1c1a`）を追加。`ousiass-design-check` の `check-criteria.md` は C8（面が `#1c1c1a` / `#262624` / `#2a2a2a` 以外の旧値 `#141414` など）・C9（ダークの地が `#0e0e0e` 以外: `#000` / `#050505` / グラデ）・C10（平らな面にガラス）・C11（ガラスの下で文字が読めない）を違反にし、検出レシピと回帰テスト（`tests/ousiass_design_check_test.sh`、見本 HTML 4 本）を追加。ライトは変更なし。`.claude` / `.codex` 両方（#87）
- Add `--close` / `--head` / `--yes` to `merge-closeout` / `/merge-closeout <PR> [--close "#12 #13"] [--head <SHA>] [--yes]` に変更。`--close` に書いた Issue だけをマージ後に `--reason completed` で close し、無ければ `gh issue close` を実行しない（`closingIssuesReferences` や本文の `#N` から close 対象を拾う手順を廃止）。`--head` は `headRefOid` との一致を確かめて `gh pr merge --merge --match-head-commit <SHA>` でマージ、`--yes` は手順 2 の確認カードを省く。マージ前に `Closes` 紐付けを読み取り専用で検出し、ベースがデフォルトブランチで `--close` に無い OPEN の Issue があれば（GitHub が自動 close してしまうため）マージせず報告して止まる。引数が読めないときは聞き返さず失敗として返す。マージ後に close した Issue と close しなかった Issue の state を `gh` で確かめ、最終結果に書く
- Add `pr-report` / `pr-merge` / `ci-rerun-watch` skills (omp) / PR 1 本を無人で扱う 3 スキルを `omp/skills/` に追加（使い方は `omp/README.md` の「PR 1 本を扱う無人向けスキル」）。`pr-report` は state・base・mergeable・head を取り、コミット本数を `gh api compare` で全体と指定 SHA 以降に分けて数え、署名を「Signed-off-by あり/なし」と「GitHub Verified」に分けてコミットごとに書く。必須チェックごとの最新 run id と conclusion・PR 本文・スクショ・変更ファイルとあわせて、平文の返信下書き（人名・経緯なし）と JSON 要約を出す。本文が Refs のみの依頼で他の文があればフラグを立て、`refs-only=` が明示されたときだけ `gh pr edit --body 'Refs #N'` で直す（それ以外は読み取りのみ）。`pr-merge` は期待 head・base・OPEN・MERGEABLE・CI の失敗なしを確かめ、外れたら止めて報告し、よければ `gh pr merge --merge --match-head-commit`（squash / rebase / admin / auto / ブランチ削除なし）で 1 本だけマージして、一覧の Issue だけを指定の理由で close し、マージコミットと親を報告する。`ci-rerun-watch` は失敗したジョブだけ `gh run rerun --failed` で 1 回回して完了まで見守り、ジョブごとの runner 名・labels・OS・conclusion・最初に失敗したステップとエラー行を報告し、`avoid=` のランナーに当たれば報告する（`cancel-on-avoid` の指定があればキャンセル）。コードは変えない。`merge-chain` / `merge-closeout` / `RULES.md`（`.claude/CLAUDE.md`）は変更せず、マージ方式・完了報告の書式・skipped の区別は RULES.md を参照する
- Add `merge-chain` skill (omp) / 複数の PR を `/merge-chain <owner/repo> #A #B ...` の順に 1 本ずつマージするスキルを `omp/skills/` に追加。最初に main の CI が全部 success か確かめ（実行中は 5 分おきに待つ）、PR ごとに「指示された head と一致するか確認 → `CONFLICTING` なら PR ブランチの worktree で `git merge --signoff origin/main`（衝突は両方の変更を残し、版番号が重なれば main 側を先に振り直す。マーカー残りは `rg` で確認し、コミットは `-s` で `Refs #<Issue>` のみ）→ 新しい head の PR CI が緑 → `gh pr merge --merge --match-head-commit` → main の CI（あれば release）が緑」と進める。CI の失敗がツール導入・ネットワーク由来のときだけ `gh run rerun --failed` を 1 回して記録し、コードの失敗・2 回目の失敗・head の不一致は止めて報告する。最後に PR ごとの旧 head・新 head・PR CI・マージコミット・main CI・出たタグを表で報告ファイルに書く。amend / rebase / force push / squash / `reset --hard` / `--no-verify` / main への直接 push / リモートブランチ削除 / Issue・PR の close とコメント / 手動のリリース・タグ操作は禁止。`omp/skills/` はディレクトリごとリンクされるため登録作業は不要
- Add `ousiass-design-guide` / `ousiass-design-check` skills / Ousiass 全プロダクト共通の UI デザインガイド（brand-guide、`ousiassllc/brand-guide`）を、npm / Go 配布ではなくスキルで共通参照する。`ousiass-design-guide` は仕様書・docs へ「ガイド準拠」節（トークン名での参照・採用部品・ガイド未収載・逸脱表）を書くためのテンプレと要約（`references/brand-guide.md`）を持つ。`ousiass-design-check` はプリズムはキービジュアルのみ・SemiBold は見出しとボタンのみ・Iconoir 16/20/24・モーション・中央モーダルと外側クリックで閉じる・コーチマークはグレー ink、などの準拠チェック（`references/check-criteria.md`）と、`design-fix` に渡せるレポートを出す。`.claude/skills` と `.codex/skills` に追加。`design-review` は変更せず（Ousiass 準拠に特化した別スキル）、`design-spec` は Ousiass 案件で共通トークンをヒアリングせず `ousiass-design-guide` に任せる旨を 1 行追加
- Split `ousiass-design-check` issues by category / GitHub Issue 出力を 1 件のレポートではなく、指摘があるカテゴリ（C / T / S / I / M / O / B）ごとに 1 件ずつ作る形に変更（`.claude` / `.codex` 両方）。親 Issue は作らず、タイトルは `ousiass-design-check: <カテゴリ名>(<ID>)(<ブランチ名>, <日付>)`。件数の全体像・URL 一覧・ガイドのズレはチャットで報告する。ローカル MD / PR コメントは従来どおり全体を 1 つにまとめる。`templates/report.md` に「カテゴリ別 Issue の形式」を追加
- Add `ousiass-design-sweep` skill / `ousiass-design-check`（カテゴリ別 Issue）→ `design-fix` を、check が 2 回連続で 0 件になるまで反復する sweep。fix は Issue 本文の対象ファイルが重ならないものを並列、重なるものと読み取れないものは 1 worktree で直列にして競合を避ける。lock・prelude・事前ガード・single-pr/multi-pr は `sweep-common` / `issue-sweep` を再利用し、証跡は `.sweep/design-metrics.jsonl`。諦めた Issue は `ousiass-design-sweep-stuck` ラベルで次の check の重複起票を防ぐ。最後の check のあと、ループ中に溜まった spinoff を一括起票し、続けて同じ並列パイプラインで 1 回だけ実装してから終わる（`/bug-fix` / `/impl --auto --no-pr`。実装後の再 check なし、実装中に出た新しい spinoff は追わず列挙のみ。`[ガイド提案]` と既存 Issue との重複は実装対象外）。終了理由は `clean` / `manual_intervention` / `hard_cap_reached` / `fix_ineffective` / `agent_failed` / `aborted`。unchecked 項目は「問題なし」にせずレポートに残す
- Add dark background / switch / slider rules to Ousiass design guide / 試運転の指摘を反映（`.claude` / `.codex` 両方）。`ousiass-design-check` の `check-criteria.md` に C8（ページ背景は `--bone`＝`#050505`、パネル・カード・サイドバーは `--surface`＝`#141414`、真っ黒 `#000` の直置き禁止）、O10（スイッチ：トラック 36×20・つまみ 14・OS 標準トグル禁止）、O11（スライダー：トラック高 4・つまみ 16・標準 range と `accent-color` だけの指定を禁止）と機械検出レシピを追加。`ousiass-design-guide` の `brand-guide.md` に「ダーク背景」「スイッチ」「スライダー」を追加し、P1 部品にあった「スライダーは `accent-color: var(--accent)`」の記述を新ルールと矛盾しないよう「§4 スライダー」への参照に差し替えた。要約の取り込み時点 SHA は、公開ガイドの該当コミット `5305e63`（真っ黒キャンバス禁止・スイッチ・スライダーの定義）に更新（`622ea73` からの差分は `index.html` と `tokens-preview.html` のみで、追記内容と一致を確認）
- Tighten status colors and controls in Ousiass design check / `check-criteria.md` の C4 を状態色 4 トークンの HEX（Light / Dark）照合に置き換え（トークン定義の値違い・4 トークン外の色相・淡い塗り〔文字 / 枠 40% / 地 10%〕の逸脱を検出。ピンク・ローズ等は 🔴）。C8 に Light 側の値と `rgb(0,0,0)` を、O10 / O11 にラベル Regular 15・値表示 Mono などガイドの詳細を反映し、機械検出レシピに C4 を追加（C4 の定義値照合はトークン定義ファイルを除外しない）。`brand-guide.md` に状態ピルの色指定と Don't（`#000`・標準のスイッチ / スライダー・4 トークン外の状態バッジ）を追加。`.claude` / `.codex` 両方
- Split `--mute` by theme in Ousiass design guide / 公開ガイド `73d8cf6`（Light の AA 4.5:1 対応）に合わせ、`--mute` を Light `#6b6b6e` / Dark `#8b8b8e` に分離（旧: 両方 `#8b8b8e`）。`brand-guide.md` のコアトークン表と注記を更新し、要約の取り込み時点を `73d8cf6` に更新。`check-criteria.md` の C6 を HEX 照合・AA 4.5:1 に強化し（値の不一致・本文への使用は 🟠）、機械検出レシピに `--mute` の値照合を追加。`.claude` / `.codex` 両方
- Sync `ousiass-design-guide` / `ousiass-design-check` to brand-guide `5d816f8` / brand-guide の見出しとスクロールバーの変更を、`.claude` / `.codex` の両スキル（要約・テンプレート・チェック項目・レポート）へ取り込んだ。見出しは「タグ（文書の意味構造）と表示サイズ（視覚的な役割）を独立に指定する・H1 は必須でない・`h1`=40 や見本の 24/18/16 を規範にしない」（check は T6〜T8）。スクロールバーは range スライダーとは別物として、縦・横・両方向で 8px・矢印なし・透明 track/corner・`--mute` の full 角丸 thumb・hover/active は ink 35%/65%、Chromium 121 以降の優先関係（`@supports selector(::-webkit-scrollbar)` 内で標準指定を `auto` に戻す）、`forced-colors: none` 限定、Firefox の近似や OS のオーバーレイなど環境差の例外、ネイティブ操作の維持（check は B1〜B6）。判定は 準拠 / 指摘 / 仕様上の例外 / 未確認 の 4 区分で、レポートに項目 ID・対象・SHA/アンカー・テーマ・方向・状態・環境・操作結果を残せる。`--mute` の Light を `#6b6b6e` に更新（正本どおり）。スイッチ・スライダー等、同 SHA の他の変更は要約に未反映。配布機構（`link_codex_skills` / `omp.sh`）は変更なし（#77）
- Add `ousiass-design-check-split` skill (trial) / `ousiass-design-check` と同じ基準・重大度・カテゴリ別 Issue 形式のまま、項目を 4 グループ（色 / 文字と形 / UI 部品 / 重なり・動き・アイコン）に分けて並列 agent で確認する試作スキル。agent は担当した全項目の確認状況（`checked` / `unchecked`）を返し、欠けた項目は 1 回だけ再実行、それでも欠ければ「未確認」にする（黙って飛ばさせない）。基準は `ousiass-design-check/references/check-criteria.md` を参照し複製しない。`ousiass-design-check` は変更なし、`.claude` のみ（`.codex` には未追加）
- Add `ousiass-design-sweep-split` skill (trial) / `ousiass-design-sweep` の check 工程だけを、`ousiass-design-check-split` の観点別 4 グループ並列 agent に差し替えた sweep。**差分だけを書き、fix の並列パイプライン・判定・spinoff 実装・P-0・`--abort` は `ousiass-design-sweep` をそのまま使う**（複製しないのでずれない）。各 agent の返答はファイルに保存して `jq` で統合（`(id,file,line)` の重複を除く）し、Issue 化は 1 つの Agent に任せてメインはコードも統合結果も読まない。coverage を metrics の `design-sweep-check` 行に残す。`.claude` のみ。`ousiass-design-check-split` は単体でも使える
- Add O12 (progress / loading) to Ousiass design check / `check-criteria.md` に O12 を追加し、プログレスバー（track `--accent-soft`・fill `--accent`・高さ 6・`--r-full`）・スピナー（20px・線 2px）・スケルトンのガイド見た目と、標準 `<progress>` / `<meter>`・青や虹色の充填の禁止、機械検出レシピを足した。ガイド（`brand-guide.md` §4「進捗」）には定義があったが、チェック項目が無く検出されていなかった。`.claude` / `.codex` 両方
- Add `ui-trim` skill / 冗長なUI（重複する操作・使われない導線・常に非表示の要素）と冗長な文言（繰り返し・UI を見ればわかる説明・同義の重複・常時表示には長い補足）を検出し、削除・簡潔化・ヘルプ（モーダル等）への移動を提案して Issue にする `/ui-trim` を追加。コードは変更せず、修正は `/impl #<Issue番号>` に渡す。ラベル・エラー文言・破壊的操作の確認文は削除提案しない。法務/課金/同意の表記は「要判断」に分ける。`design-review` は変更なし（#73）
- Add swarm-console to install pipeline / 最新リリースの `swarm-console_<版>_linux_amd64` を `SHA256SUMS` で sha256 照合してから `~/bin/swarm-console/swarm-console` に通常ファイルで配置する（照合が合わなければ何も置かず失敗。シンボリックリンクにしない＝自己更新の条件。配置済みならスキップし、更新は本体の自己更新に任せる）。`make swarm-console` / `./install.sh swarm_console` で単独実行できる。linux/amd64 以外はスキップ
- Register swarm-console as a systemd user service / `systemd/swarm-console.service`（上流の `deploy/swarm-console.service` と同じ）を `~/.config/systemd/user` にリンクし、`daemon-reload` → `enable` → `loginctl enable-linger` まで行う。`config.toml` が無ければ起動せず設定の手順（`setup` / `token add`）を表示する。`config.toml` とトークンはマシンごと・秘密なので dotfiles では管理しない（作り方は README）
- Add `~/bin/swarm-console` to PATH / `fish/conf.d/paths.fish` と `shell/paths.sh` の両方に追加（`~/bin` にリンクは張らず、フォルダそのものを通す）
- Add unslop skill (CC BY 4.0) / [heydamir/unslop](https://github.com/heydamir/unslop) の `skills/unslop` を `.agents/skills/unslop/` に取り込み（取り込み元は `a6f121e`。`SKILL.md` に「Ousiass 製品では brand-guide を優先する」の 1 文を足したほかは上流のまま。作者・ライセンス・出典・変更点は `NOTICE.md`）。実体は 1 か所で、`link_local_agent_skills` が `~/.agents/skills`（Codex）→ `~/.claude/skills`（Claude Code / omp）・`~/.codex/skills`・`~/.cursor/skills` へ symlink する。`install.sh` に組み込み済み。Playwright（chromium）と ffmpeg は任意の依存で dotfiles は入れない（README）
- Select the runner-setup org from a list / `make runner-setup` は登録先の org の既定（`ousiassllc`）を持たなくなった。端末から実行すると、`gh` で取った owner の org の一覧から番号で選び、「この org に、この名前・group で登録します」の確認（`y` のときだけ登録）を取る。`RUNNER_ORG` があればその org が初期選択（空の Enter で採用）。端末が無いときは `RUNNER_ORG` の指定でだけ登録し、無ければ何も登録せずに指定方法を出してエラーで止まる。設定ファイル（`~/.env`）からの自動決定はしない。登録済みのホストの再実行には影響しない
- Add common git / safety rules to omp RULES / `.claude/CLAUDE.md`（omp の `~/.omp/agent/RULES.md` の実体）に共通ルールを追加。`## Git Commits` にコミットは `git commit -s`（cherry-pick も `-s`）・`--amend` / rebase / force push / `reset --hard` をしない（直しは新しいコミットを足す）、`## Git Merge` にローカル merge は `--signoff`・リモートブランチは作業用でも削除しない（`gh pr merge` に `--delete-branch` を付けない）、`## 高負荷ホストでの実行` にプロセスは PID を指定して止める（`pkill` / `killall` / 名前指定は使わない）、`## 完了報告` にトークン・鍵・パスワードをチャット・ログ・報告に出さない、を追記。スキル側には複製しない

### 🐛 Bug Fixes / バグ修正

- Fix cloudflared apt source on Ubuntu 26.04 (resolute) / `install_cloudflared` が `lsb_release -cs` の codename を apt ソースに埋め込んでいたため、`pkg.cloudflare.com/cloudflared` に Release が無い新しい Ubuntu で `make install` が「Release ファイルがありません」で止まっていた。Cloudflare の案内どおり codename を使わず `any main` にし、古い codename のままの既存 `cloudflared.list` も上書きする（cloudflared が導入済みでも、`install` / `update` が list を `any` に直す。list が無い＝apt 以外で入れたホストには足さない）。gh / gcloud の apt ソースは `stable` / `cloud-sdk` 固定で codename 非依存のため変更なし
- Fix `make install` / `make update` aborting at the first `apt-get update` / 古い codename（resolute など）の `cloudflared.list` が残っているホストでは、最初の「apt パッケージをインストール / 更新」の `apt-get update` が Release エラーで落ち、後ろにある cloudflared のステップ（#69 の書き換え）まで届かなかった。`install_packages` / `update_packages` が `apt-get update` の前に `cloudflared_refresh_apt_list` を呼び、list があって any 以外の codename のときだけ any に直す（any ならそのまま・list が無ければ作らない）

### 🧪 Tests / テスト

- Add `tests/ousiass_design_check_test.sh` / `.claude` と `.codex` の ousiass-design 参照ファイル・テンプレートの一致、基準 SHA の整合、`check-criteria.md` の T6〜T8 / B 検出レシピを `grep -E` に読み替えて `tests/fixtures/ousiass-design-check/` の見本から期待どおりの候補を拾うことを確認する（`rg` 無しの CI・macOS でも動く。レシピは候補検出のみで合否は判定しない）（#77）
- Add `tests/swarm_console_install_test.sh` / curl・systemctl・loginctl・uname をスタブにして、sha256 照合（不一致は失敗・何も置かない）、配置済みスキップ、config.toml の有無での起動可否、linger、対象外環境を検証する。`make test` に組み込み済み
- Add `tests/agent_skills_link_test.sh` / HOME を一時ディレクトリにして、取り込み済み skill が Codex・Claude Code・omp・Cursor の読み場所すべてから実体 1 か所に解決されること、再実行で変化しないこと、自作 skill を上書きしないこと、bunx が無くても動くことを検証する。`make test` に組み込み済み
- Add `tests/cloudflared_install_test.sh` / sudo・curl・apt-get をスタブ（`/etc` は一時ディレクトリへ付け替え）にして、lsb_release が `resolute` を返す環境でも apt ソースが `any main` になること、古い codename の既存 `cloudflared.list` が（導入済み・update 経路も含めて）上書きされることを検証する。`make test` に組み込み済み。最初の `apt-get update`（`install_packages` / `update_packages`）より前に古い list が直ること、any の list は書き直さないこと、list が無ければ作らないことも検証する（`apt-get` スタブは古い codename の list があると `update` で Release エラーにする）

## [v0.13.0] - 2026-09-29

ディスク/キャッシュの自動掃除（systemd timer・シンボリックリンク対応・go-build 残骸掃除）を整備しつつ、oh-my-pi (omp) を install パイプラインへ本格導入し、sweep/impl 系スキルの移植・modelRoles によるモデル方針の一本化・停止ガード/WATCHDOG・fallback チェーンまで作り込んだリリース。本線は Sonnet 5.5、`slow` は Opus 5.5 に更新した。

### ✨ New Features / 新機能

- Add disk cleanup commands / `make clean` / `clean-system` / `diag` を追加。go-build はサイズ閾値超のときだけ全消し、docker は volume を残し、Claude Code の subagents ログは退避、fish の `_tide_prompt_` 残骸も掃除する。`log.sh` は `LOG_TAG` でタグ差し替え可能にした
- Add `make runner-setup` / Actions Runner ホストのセットアップを追加
- Add weekly automated cleanup via systemd timer / go-build は 20 worktree の `-race` ビルドで4日 230GB まで育つため、毎週日曜4:00に `cleanup.sh` を実行。閾値300GB、`Nice=10`/`IOSchedulingClass=idle` で他作業を邪魔しない
- Clean up `$TMPDIR` go-build leftovers / kill されたビルドが残す `$TMPDIR/go-build<乱数>/` を `GO_TMP_AGE_DAYS`（既定1日）経過後に `-mmin` 精度で掃除する（実測42個4.8GB）
- Add oh-my-pi (omp) to install pipeline / 公式インストーラに `--binary` を渡し prebuilt バイナリで導入（`bun -g` は postinstall ブロック・Rosetta 下 x86_64 生成のため回避）。設定と MCP 定義は dotfiles 管理下に置き、Claude / Codex と共有する
- Add omp subagent definitions / `.claude/agents` を omp が意図的にスキップするため専用実体を追加。モデルは定義に書かず `modelRoles` の `@task`/`@slow` で解決する
- Port sweep/impl skills to omp / native provider（priority 100）が claude provider（80）を上書きする仕組みを使い、`Agent` ツール参照を `task`、`AskUserQuestion` を `ask` に置換、ハーネス分岐は `modelRoles` 委譲に統一
- Port sweep dependency skills to omp / `halt` / `bug-report` / `design-fix` / `design-request` / `design-review` を移植し、omp 版スキルから未移植スキルへの参照をゼロにした
- Add omp harness-model skill / 手順スキルからモデル方針を `harness-model` へ集約する元の構造を維持し、`modelRoles`/`task.agentModelOverrides` の解決を明記
- Add subagent-resolved-model badge / ロール経由の間接指定が意図どおり解決されたか sweep 上で可視化する
- Enable LSP for omp subagents / 既定 `task.enableLsp: false` を有効化し、`review` エージェントが診断付きでレビューできるようにする
- Add always-on user rules for omp / omp の rules プロバイダに claude が無く `~/.claude/CLAUDE.md` が読まれないため、同方針を `RULES.md` として追加（後に `CLAUDE.md` へ一本化、下記 Improvements 参照）
- Limit opus to `slow` only, enable advisor / `reviewer`/`security-reviewer`/`review` を sonnet に下ろし opus は `slow` のみに限定。`plan`/`advisor` も sonnet にし、未設定だった `vision` を明示
- Add cross-provider fallback chains and concurrent request cap to omp
- Add extended sweep stop-guard and WATCHDOG to omp
- Add noise-suppression display settings + luna (scout/sonic) triage & commit-draft routing / `hideThinkingBlock`/`textVerbosity`/`display.pinnedAgents` を追加し `sonic` を smol→commit に再割当。`issue-sweep` フェーズ1-2を scout（トリアージ）/review（分割判定）の2段に分離し、commit メッセージ/PR タイトル下書きを `sonic(@commit)` 経由に統一 (#16, #17, #18)
- Raise issue-sweep softRequestBudget and add worktree resume / `task.softRequestBudget` を200→400に引き上げ、budget切れ/force-stop の worktree を削除せず次回起動時に自動再利用して resume。metrics に `budget_exhausted` status・`worktree` フィールド、レポートに Preserved worktrees セクションを追加。あわせて TypeSafe Jev compaction プラグインのシークレット導線を整備 (#19, #20)
- Wire omp-jev-compaction plugin into install pipeline / 公式 `omp plugin install jerryfane/omp-jev-compaction` がこの omp バージョンでは失敗するため、`TYPESAFE_API_KEY` 存在時に git clone/pull → npm install → `omp plugin install` まで自前で自動化し `install.sh`/`update.sh` に配線
- Launch omp via `o` fish alias / 一発起動できるようにした
- Promote issue-sweep retry #2 to develop-slow / 実装再試行の2回目だけ `@slow` に昇格
- Add auto-fix and scope-mode selection to spec-review/spec-refine / 番号ズレ等の意味を変えない指摘は ask せず自動修正し、仕様間矛盾・実装乖離・意味が変わる指摘のみ対話確認する運用に変更。自動修正はファイル単位で1コミット、対話確認は指摘ごとに1コミットに統一。`spec-refine` に `--scope diff|full` を追加

### 🔧 Improvements / 改善

- Strip harness-compat notes from agent systemPrompt / frontmatter 以降は毎ターンモデルへ送られるため、ハーネス対応表は不要なトークンだった
- Update omp smol/tiny/commit roles to gpt-6-luna / 後継モデルへ更新後、openai（API キー）プロバイダが未認証で解決できない問題を認証済みの `openai-codex` へ向け直して解消
- Raise omp tiny/commit effort to medium / `commit` はコミットメッセージ/changelog の規約遵守に理解力が要り、`tiny` は auto-thinking の難易度分類と停止検出を担うため `low` では後段の判断に響く
- Restore omp approvalMode to yolo / write のみ自動承認・exec 毎回確認という安全側の既定が、bash を常用するコーディングエージェントと sweep の両方を実質毎ターン止めていた
- Clean up remaining Claude-era wording in omp skills/agents
- Unify remaining sweep skills' Stop Hook wording to 停止ガード
- Consolidate omp RULES.md into CLAUDE.md / CLAUDE.md と RULES.md の確認ツール記述が食い違い二重ロード時に矛盾していたため、RULES.md を廃止し CLAUDE.md 実体に一本化
- Raise Jev compaction.thresholdPercent to 50 / 発火を早める
- Rename report-sweep flags and stop it creating PRs / `--single-pr`/`--multi-pr` を `--bundle`/`--per-feature` に改名。report-sweep はバグは Issue のみ・機能要望は Issue+ブランチ+spec-gen までが役割で、PR のレビュー・マージは後段の `/impl` が担うため、専用の P-0-2 ラッパでブランチの束ね方だけ確認しPRモードを聞かない/作らないようにした
- Bump `modelRoles.slow` to Claude Opus 5.5 (Closes #30)
- Bump `modelRoles` mainline to Claude Sonnet 5.5 / `default`/`task`/`plan`/`advisor`/`vision` を更新。cursor 側の `retry.fallbackChains` は `models.db` 実測で effort suffix 付き top-level エントリが無いため Sonnet 5 のまま据え置き (Closes #31)

### 🐛 Bug Fixes / バグ修正

- Fix cleanup silently no-op'ing through symlinked caches / go-build と Claude Code projects を NVMe へ退避しシンボリックリンク化したところ、`du`/`find` が既定で引数のシンボリックリンクを辿らず掃除が空振りしていた。`du -D`/`find -H` に変更し回帰テストを追加
- Fix macOS Homebrew install hanging / `NONINTERACTIVE=1` を渡し RETURN 待ちで `install.sh` 全体が止まるのを防ぐ
- Fix sweep stop-guard blocking on locks it doesn't own / lock の PID が自分の祖先に居るかで所有者判定し、別セッションの sweep まで止めてしまう問題を修正
- Fix develop/default agent final Summary language drift / 最終 Summary が英語のまま出るケースがあったため、出力言語ブロックと CLAUDE.md の Language 節に日本語指示を明記
- Fix issue-sweep batch size causing mid-batch stalls / 1バッチの既定上限を3（重い unit は1）に下げ、soft budget 到達による途中停止→再開の反復を抑えた

### 📝 Documentation / ドキュメント

- Document disk cleanup usage, targets, env vars, and operational guidance in README
- Document automated cleanup and symlink handling
- Document go-build `$TMPDIR` cleanup rationale
- Correct README on fstrim / 月1回の手動実行という記述を訂正し、Ubuntu 標準の `fstrim.timer` が週次で既に走っていることを明記
- Extract omp config rationale into omp/README.md / `config.yml` は書き込み操作のたびにコメントを失うため、設定意図をこちらへ移した
- Document new omp settings, stop-guard, and WATCHDOG rationale
- Correct documented CLAUDE.md read-scope for omp to match measured behavior
- Fix fish alias table prose to match actual `o`/`h` behavior
- Add advisor output-language (Japanese) instruction to WATCHDOG
- Reorganize WATCHDOG heading hierarchy

### 🏗️ Infrastructure / 基盤

- Add Claude Code generated artifacts/backups to `.gitignore`
- Set Claude Code default model to `opus[1m]`
- Regenerate copilot fish completions
- Absorb omp's config.yml write-back reserialization as the new plain-YAML baseline

## [v0.12.0] - 2026-09-13

Cursor CLI を install パイプラインに載せ、Claude 用スキルを Cursor からも使えるようにしつつ、サブエージェントのモデルだけハーネスで分けたリリース。Claude Code では従来どおり Opus、Cursor では親モデル（Grok / Composer）を継承して Other Models 枠を食わない。

### ✨ New Features / 新機能

- Add Cursor CLI to install.sh / `cursor-agent` の導入・更新を `install.sh` / `update.sh` / `reset-tools.sh` に追加し、fish の PATH にも載せる
- Link Claude skills into ~/.cursor/skills / 自作スキルと外部 agent-skills を `~/.cursor/skills/<name>` にも symlink し、Cursor CLI / IDE と Cloud Agents の同期対象から見えるようにする
- Split subagent models by harness / `harness-model` スキルと `.cursor/agents`（`model: inherit`）を追加。Claude Code の `.claude/agents` は `opus` のまま、sweep / refine の `subagent_type: claude` を `review` / `develop` に置き換える
- Detect missing Issue assignee in impl verification gate / `verify-scope.sh` が GitHub Issue の assignee 漏れを検知するようにし、`impl` / `issue-sweep` / `refine-sweep` のゲートに載せる

## [v0.11.0] - 2026-09-06

E2E テストと品質監査のスキル群（`e2e-turbo` / `e2e-record` / `test-audit` / `kuuhaku`）を追加し、あわせて sweep 系スキルの共有 reference を `sweep-common/` に切り出して実行時に無言で失われていたガードを塞いだリリース。sweep 側の修正は「シェル変数が Bash 呼び出しをまたいで持ち越される」という誤った前提が根にあり、ベースブランチ直コミット防止のガードが常に素通りしていた。

### ✨ New Features / 新機能

- Add `e2e-turbo` skill / Playwright E2E を並列前提の構造から設計し、全量を数分で完走させるスキルを追加。**3軸 project 分割 + 二段並列**、**storageState 事前生成**（全テストから UI ログインを消す）、**per-test Factory + teardown**（テスト間共有状態を構造的に禁止し `fullyParallel` を成立させる）、**impact-map**（PR では影響 spec のみ実行）の4本柱で構成し、並列度だけ上げると flaky が爆発するため Iron Law とセットで適用する
- Add `e2e-record` skill / テスターの画面録画を対話形式で Playwright E2E テストに変換し、PR 作成まで行うスキルを追加。録画対象はローカル / ステージングから選べる
- Add `test-audit` skill / テスト・カバレッジ・CI の抜け漏れを3軸（テストが存在し意味を持つか / 計測と閾値の仕組みがあるか / PR で強制されるか）で監査し、レポートまたは Issue を生成するスキルを追加。判定基準を「ジョブが存在するか」ではなく**「落ちてもマージできるか」**に置き、required status check 未登録・`continue-on-error: true`・`|| true`・`--passWithNoTests`・E2E が `schedule` のみ、といったゲートの形骸化を検出する。コードと CI 設定は変更しない
- Add `kuuhaku` skill / 仕様書の1画面分を HTML に変換し、疑問への回答往復を通じて仕様の空白を検出するスキルを追加 (#4)
- Add verification gate to `impl` skills / `verify-scope.sh` をコミット前ゲート（2-6）として必須実行にし、未実装パターン / `fix` 型の回帰テスト有無 / テストと lint の exit code を機械チェックする。FAIL 時は失敗ログを develop に渡して緑になるまで再試行し、同じ FAIL が2回続いたら別アプローチを強制する。あわせて repo プロファイルを `~/.claude/cache/` にリポジトリ別キャッシュ（git common dir がキーなので worktree 間で共有）し、実装前のコンテキストパックをサブエージェントを立てず impl 自身が作成する
- Add lock and state.json lifecycle to `spec-sweep` / `report-sweep` / 両スキルは state.json も lock も作らないまま single-pr 経路で `single-branch-mode.md` の state.json 更新手順を使う建て付けで、prelude も state.json から `base_branch` を読むためガードが実質無効だった。`issue-sweep` と同じフェーズ0（多重起動チェック + 初期化）と `--abort` を追加し、対話が主体のため lock は実行フェーズ直前でのみ取得する

### 🔧 Improvements / 改善

- Extract shared sweep references into `sweep-common/` / 4つの sweep スキルが共有する `branch-preflight.md` / `single-branch-mode.md` / `notifications.md` が `issue-sweep` 配下に置かれ、他スキルから `~/.claude/skills/...` のハードコードで参照されていた。プロジェクト同梱の `.claude/skills/` に置かれると壊れるため、専用ディレクトリへ移して参照を相対パスに統一した
- Rework `refine-sweep` issue consumption into an in-flight pipeline / worktree の所有者とマージの責任者が `issue-sweep` と逆だった（同じ `.sweep/` を共有し同じ Stop Hook に監視される2スキルで前提が逆）のを、sweep 側が worktree を作りパスを埋めて渡し、agent は `/impl --auto --no-pr` → PR 作成までで返す方式に統一。メインが in-flight テーブルを持ち、ラウンド冒頭の `gh pr list` 1コールで全 PR を観測してマージする。wave バリアを廃してスロット補充方式にし、CI 待ちが実装スロットを食い潰さないようにした
- Stop auto-merging the final PR in single-pr mode / 統合ブランチからベースブランチへ出す最終 PR を sweep 側でマージせず、CI 緑を確認したら Ready to merge 通知のみ出して open のままユーザーに返すようにした。レビューとマージは人が行う。`issue-sweep` の multi-pr モードと `refine-sweep` の各 Issue agent の自動マージは従来どおり維持する
- Restructure `e2e-turbo` into feature-vertical directories / ディレクトリ構成を feature 縦割りに変更し、`.linterly.yml` があれば行数上限を spec 分割基準に反映することを明記した

### 🐛 Bug Fixes / バグ修正

- Fix shell variables assumed to persist across Bash calls / Bash ツールは呼び出しごとに新しいシェルのため、P-0 で定義した `$base_branch` / `$int_branch` / `assert_not_base` が2回目以降は空文字と未定義関数になっていた。`set -u` もないため `assert_not_base` は `cur == ""` との比較になって常に素通りし、**ベースブランチ直コミット防止というガードの存在理由が無言で失われていた**。P-0-0 で `$SWEEP_DIR/prelude.sh` を生成し、変数と関数を毎回読み直す方式に統一した
- Fix `issue-sweep` merging PRs with no CI runs / マージ条件が `waiting == 0` ∧ `failed_checks` 空 ∧ `state == OPEN` だけだったため、PR 作成直後で `statusCheckRollup` が空配列のときも成立していた。agent が PR を作った直後のラウンドで必ずここを通るため、このレースは常態だった。`checks_total ≥ 1` を条件に加え、CI を持たないリポジトリ向けに2ラウンド連続で0件なら CI 無しと判定する
- Fix `issue-sweep` PR listing dropping its own PRs / `gh pr list --state all --limit 100` は closed/merged も含むため、活動的なリポジトリでは in-flight の PR が窓から押し出され、「CI 実行中」のまま永久に残るか同じバッチを二重起動していた
- Fix spinoff detection keyed on an undefined variable / `$sweep_start_iso` の代入が参照より後にあり、その元の `$sweep_start_ts` はスキル中のどこにも代入がなかった。`created:>=` が空になり全 open Issue が返るため、spinoff 追跡が無関係な Issue を再 sweep するか0件で握り潰すかに倒れていた。`state.json` に `round_started_at` を持たせ、周回カウンタも `.round` に一本化した
- Fix spinoff count measuring string length / `${#spinoff_ids}` が改行区切り文字列の文字数を返していたため、通知の件数が実際と食い違っていた
- Fix `refine-sweep` severity mapping and threshold check / major に対応する severity ラベルが未定義で、`severity:medium` がどのバケツにも入らず `--max-minor` の勘定からも `critical/major == 0` の判定からも漏れていた。critical = `severity:critical` / major = `severity:high` / minor = それ以外、という対応表をフェーズ1に置いて唯一の定義とした
- Fix `refine-sweep` state.json schema diverging from `issue-sweep` / 同じ見出しで「sweep 系スキル共通の進行状態ファイル」を宣言しているのに、片方が廃止した `evidence` / `last_counts` をもう片方が持ち、空なら次フェーズへ進むことを禁止行動にしていた。証跡を `refine-metrics.jsonl` 一本に統一した
- Fix `refine-sweep` referring to `.sweep/` by relative path / `issue-sweep` が29箇所すべてで `$SWEEP_DIR` を使うのに対し `refine-sweep` は全て相対パスで、メインスレッドが cwd を動かすと別の場所を見ていた
- Fix `sweep_notify` reading `.sweep/` by relative path / cwd が worktree のとき通知が無言で no-op になっていた（`|| return 0` のため気づけない）
- Fix `spec-sweep` / `report-sweep` leaving the lock behind / エラー時の再開可否ヒアリングと完了報告の経路で terminal 化と lock 削除が抜けており、Stop Hook に押し戻されて質問できなくなるか、次回起動が「他 sweep 実行中」で弾かれていた
- Fix `spec-sweep` 1-2 exceeding the 4-question limit / 「1項目1質問に厳守」と書きながら5項目を聞いていた。項目間の話である依存関係を、全項目名が揃う 1-1 へ移した
- Fix `report-sweep` double approval / 1-3「計画確定」とフェーズ2「一括承認」がどちらも 提示 → `AskUserQuestion` → `TaskCreate` をしており、一括承認を選んでいても同じ承認を2度求めていた
- Fix `report-sweep` not referencing its bundled templates / `templates/bug.md` / `feature.md` が存在するのに 3-4 にパスの記載がなく、Claude がテンプレを読まず自前で本文を書いていた。起票経路によって Issue の形が変わると後段の `/bug-fix` `/impl` が読み取れなくなる
- Fix sweep-common references pointing at non-existent phase numbers / reference は必要なときだけ読む設計のため、読んだ側が存在しない手順を探しに戻っていた。番号参照をイベント名に置き換え、番号は本体だけが持つようにした
- Fix `issue-sweep` metrics using a singular `skill` field / agent は `skills` 配列を返すのにスキーマは単数で変換規則がなく、先頭1つに潰すと `bug-fix` と `impl` が混在したバッチの集計が壊れていた

### 📝 Documentation / ドキュメント

- Trim sweep prohibition lists to non-obvious traps / 「実測で1セッション1万往復」が4箇所、「諦めたらキューから消す」が7箇所に全文で重複し、禁止行動の大半が本文の手順の言い換えになっていた。「手順どおりに読んでも踏みうる罠」だけに絞り、`issue-sweep` 45 → 30行、`refine-sweep` 33 → 22行に削減
- Document `--parallel` as decrease-only / デフォルト5・上限5で実質下げることしかできないのに「上限」と書かれ上げられるように読めていた。あわせて `parallel` / `max_inflight` を state.json に持たせ、判定式が実際の値を指すようにした
- Document the GNU coreutils requirement / `date -u -d @ts` と `timeout` は GNU 依存で macOS では動かないのに、24h 前の算出だけ BSD フォールバックがあるという中途半端な状態だった。前提条件に明記し、中途半端なフォールバックは削除した

## [v0.10.0] - 2026-09-03

sweep 系スキルの研磨タイミングを見直し、Stop Hook との往復で context を浪費していた問題を塞いだリリース。single-pr モードでは作業単位ごとに `refine-git` を回していたが、同じ指摘が作業単位の数だけ重複検出されるうえ、バッチ間の重複・不整合は誰も検出できていなかったため、統合ブランチにすべて積んだ後にまとめて 1 回研磨する方式に変更した。

### 🐛 Bug Fixes / バグ修正

- Fix context burned by Stop Hook round-trips / CI 待ちなどで「待機。」と言ってターンを終える待ち方をすると Stop Hook に押し戻され、1 往復ごとにモデルのターンを 1 回消費していた。過去セッションの実測でブロック 10,946 回（33,120 行中 1/3、2〜3 秒間隔）、フック文言だけでトランスクリプトの 5〜12% を占めていた。待機は 1 つの bash コマンド内で `sleep` を挟んでブロックするよう全 sweep 系スキルに明記した
- Fix duplicated Stop Hook output / `check-issue-queue.sh` と `check-sweep-state.sh` が同じ状況で同じ内容を二重に出力していたのをやめ、`queue.txt` が非空の場面では後者を無言で exit 0 にした
- Fix dead fields printed by `check-sweep-state.sh` / スキーマに存在しない `.iteration`（実際は `round`）と廃止済みの `.last_counts` を毎回出力していたのを削除。issue-sweep の 1 停止あたりのフック出力を 500 → 141 文字に削減

### 🔧 Improvements / 改善

- Move polishing after integration in single-pr mode / 作業単位ごとの `/refine-git` 起動を廃止し、統合ブランチの全差分に対して 1 回だけ研磨するフェーズ S-2-0 を新設。作業単位のマージゲートはテストと lint の通過に変更し、統合研磨で critical/major が残った場合は PR を作るがマージせず人に返す。統合差分は 1 作業単位より大きいため `--max-iter` を 2 → 3 に引き上げた
- Specify blocking CI wait explicitly / 「`gh pr view` を 60 秒間隔で観測」という手段未指定の記述を、`timeout` + `while` + `sleep` で 1 コマンド内にブロックする具体コードへ差し替え（`single-branch-mode.md` S-2-2 / `refine-sweep` の engineer agent）

## [v0.9.0] - 2026-09-01

Playwright で実際にレンダリングした画面のスクリーンショットを見てレビューする `visual-review` スキルを追加したリリース。コードの静的解析（`design-review`）やモックとのコード比較（`mock-drift`）では検出できない、実描画での崩れ・重なり・コントラスト不足を対象にする。HALT（HTMX + Templ + Lit）のようなサーバー内蔵型構成にも対応する。

### ✨ New Features / 新機能

- Add `visual-review` skill / Playwright で画面を実描画してスクリーンショットを撮影し、**デザイン品質・モック乖離・仕様乖離**の3観点をレビューするスキルを追加。`design-review`（コードの静的解析）と `mock-drift`（モック↔実装のコード比較）に対し、「ブラウザで実際にどう見えるか」だけに責務を限定する (#10)
- Add cross-source drift detection / 収集元6種（設定ファイル / Storybook / クライアントルーティング / サーバーサイドルーティング / 仕様書の画面一覧 / モック）を突き合わせ、未実装・仕様未記載・モック未整備・モック取り残し・story 欠落・到達不能を検出する (#10)
- Add visual mock comparison / HTML モックを実装と同じビューポートで撮影して画像同士を並べて比較する。画像カンプはそのまま読み込み、Markdown モックは本文と実描画を照合する (#10)
- Support HALT / HTMX / Web Components / `HX-Request` 付きで取得した部分 HTML をラッパーに埋め込んで撮る**フラグメント撮影**（Storybook が無い構成でのコンポーネント単体レビュー手段）、HTMX のスワップ完了と `customElements.whenDefined()` + `updateComplete` の待機、shadow DOM を貫通する動的要素の隠蔽、`static/dist/` 等のビルド成果物の鮮度確認を実装。待機が無いとカスタム要素が空のまま撮影され、デザイン欠陥として誤報告される (#10)
- Add server-side route collection / Gin / Echo / chi、Rails、Laravel、Django のルート定義から撮影対象を収集する。GET のページルートのみを対象とし、API ルートと**副作用のあるアクションルート（POST / PUT / DELETE）は撮影しない** (#10)
- Add staged image loading to cap token usage / 画像1枚あたり約 1.5k トークンを消費するため、撮影は一括・レビューは段階的読み込み（desktop×light 全件 → モック照合 → 問題があった画面のみ mobile → dark → tablet）を規定。全件読み込みは `--full` 明示時のみ。縦長ページはビューポート単位に自動スライスし、1枚が巨大画像になるのを防ぐ (#10)

## [v0.8.0] - 2026-09-01

sweep 系スキル（`issue-sweep` / `refine-sweep` / `spec-sweep` / `report-sweep`）が作業ブランチを作らないままベースブランチへ直接コミットする事故と、ベースブランチをユーザーに確認せず現在の HEAD を推測で採用する事故を塞いだリリース。

### 🐛 Bug Fixes / バグ修正

- Fix sweep skills committing directly onto the base branch / worktree や作業ブランチの作成に失敗したとき、メインリポジトリでそのまま実装を続けて `develop` / `main` に直接コミットしてしまう経路を塞いだ。作成に失敗した作業単位は諦めて failure を返す
- Fix base branch inferred from the current HEAD / `git branch --show-current` の結果や `develop` を推測でベースブランチに採用していたのをやめ、フェーズ P-0 の選択式ヒアリングで必ず確定させるようにした
- Fix `mode` / `base_branch` wiped by state.json init / `issue-sweep` のフェーズ1-6 が state.json を丸ごと上書きし、P-0 で確定したモードとベースブランチを消していた問題を修正

### ✨ New Features / 新機能

- Add branch preflight phase to sweep skills / 共有 reference `issue-sweep/references/branch-preflight.md` を追加。lock 取得の直後・キュー構築の前に走る**スキップ不可**のフェーズ P-0 で、PR モード（1 PR に集約 / 作業単位ごとに PR）とベースブランチを `AskUserQuestion` で 1 回にまとめて聞く。決定は state.json の `mode` に持たせ、以降のフェーズ分岐の唯一の根拠にする
- Add `assert_not_base` pre-guard / 保護ブランチ（`main` / `master` / `develop` / `staging` / `production`）と `$int_branch` を検査する事前ガードを追加。統合ブランチ作成の直後、統合 merge の直前、`feat/#N` 作成の直後、実装 agent の worktree 作成の直後と初回コミット前に呼ぶ。**事後検知や `git reset` による自動退避はしない**（引っかかったら人に返す）
- Add `--multi-pr` to sweep skills / 作業単位ごとに PR を作る従来モードを明示するフラグを 4 スキルに追加。`--single-pr` と `--base` を含め、指定がなければ P-0 で必ず聞く

### 🔧 Improvements / 改善

- Consolidate base branch selection into P-0 / `single-branch-mode.md` の S-0-1（ベースブランチ確定）を P-0 へ移譲し、同じヒアリング手順が 2 箇所にあった重複を解消。S-0 は統合ブランチの作成だけを担う

## [v0.7.0] - 2026-08-31

Slidev 資料の生成・レビュー用スキル（`slide-gen` / `slide-review`）の追加と、sweep 系スキルの「1 統合ブランチ → 1 PR」集約モードを中心にしたリリース。意匠まわりは配色・スタイルを CSS トークンへ切り出し、コントラストと装飾方針を機械検査できるようにした。

### ✨ New Features / 新機能

- Add `slide-gen` skill / 仕様書などのドキュメントから `slide/` に Slidev のビジュアル資料を生成する `slide-gen` を追加。テンプレート（`slides.md` / `visual.css` / Makefile / wrangler.toml）と検査スクリプト一式を同梱する
- Add `slide-review` skill / Slidev のスライドをレビューし、指摘を 1 件ずつ確認しながら修正する `slide-review` を追加。デザインモードは「機械 + 目視」で、目視の前にコントラストを実測する
- Add `--single-pr` aggregation mode to sweep skills / `issue-sweep` / `refine-sweep` / `spec-sweep` / `report-sweep` に 1 統合ブランチ集約モードを追加。作業単位ごとに PR を作らず、最初に切った統合ブランチ 1 本へ全部積み、最後にベースブランチへ PR を 1 本だけ出す。ベースブランチは `--base <branch>` か開始時の選択式ヒアリングで必ず確定させる（推測で `develop` / `main` を採らない）。手順は共有 reference `issue-sweep/references/single-branch-mode.md` に集約し、各 SKILL.md には差分表を 1 ブロックだけ置いた
- Add `--base-ref <ref>` to `refine-git` / 差分の比較先を明示指定するフラグを追加。集約モードで統合ブランチ基準の差分をレビューさせるための必須プラミングで、明示指定時は `origin/main` へ fallback せずエラーにする
- Add style presets to `slide-gen` / 角丸・カードの地/枠/影・見出しの太さと字間・kicker の横線などを `:root` の意匠トークンへ切り出し、Editorial（既定）/ Soft / Minimal の 3 プリセットを追加。スタイルと配色を独立して選べるようにした
- Add `derive-palette.mjs` / プライマリカラー 1 色から配色トークンを導出するスクリプトを追加。light / dark 双方で本文 4.5:1・構造色 3:1 を満たすまで明度を自動調整し、実測値を出力する
- Add `check-contrast.mjs` / `visual.css` の `:root` から文字色と背景色の組み合わせを実測する検査を追加。`var()` 参照を解決し複数の `:root` を後勝ちで畳むため、プリセットを末尾に追記した状態でも測れる
- Add `check-style.mjs` / グラデーション塗り・光彩・すりガラス・文字の影・絵文字アイコン・ページ内アニメーション・インラインスタイル・色の直書きを機械検出する検査を追加。セレクタを追跡し、画像上の減光など機能的なオーバーレイは通す

### 🐛 Bug Fixes / バグ修正

- Fix dark text tokens scattered across 6 values / dark 背景のテキスト色が 6 段階に散らばっていたのを 3 トークンへ集約
- Fix self-referencing `--v-card-border` / 自己参照になっており既定スタイルでカードの枠線が消えていた問題を修正
- Fix footer contrast below threshold / フッターの色が直書きでコントラストが 2.43:1 と基準未満だった問題を修正
- Fix footer placeholder colliding with Vue interpolation / `global-bottom.vue` のプレースホルダを `___ORG_NAME___` に変更。`{{ORG_NAME}}` は Vue の補間構文と衝突し、置換し忘れてもエラーにならずフッターが空になっていた
- Fix `h2` demoted from title / `h2` をタイトルに戻し、`slide-gen` の入力受け渡しを拡張

### 🔧 Improvements / 改善

- Split `:root` into palette and design blocks / `:root` を配色用と意匠用の 2 ブロックに分け、プリセットの差し替えが互いを壊さないようにした
- Ban decoration-only expression / 情報を 1 つも足さないのに資料を安く見せる装飾を禁止し、機械検査でガードするようにした。例外は画像の上に文字を載せるための減光と破線などのパターンのみ
- Require meaning for emphasis / 意味のない強調を禁止。`.accent` は既定で使わず、付ける理由を presenter note に書けないなら外す。カードの色は区切りの構造であって情報ではないため、カードごとに色を変えない
- Define logo placement / ロゴの置き場所を表紙・フッター・締めの 3 つに定め、dark 背景では白抜き版が要る点を手順に含めた。レビュー観点にも「dark 背景でロゴが沈む」「扱いが不統一 / 主張しすぎ」を追加
- Align `slide-gen` visual checklist with `slide-review` / `slide-gen` の目視チェックリストを強調・装飾の方針に揃えた

### 🏗️ Infrastructure / インフラ

- Make `slide-gen` build web-only / `build` は Cloudflare Workers で配信する静的サイトだけを作るようにし、PDF / PNG 出力を Makefile のターゲットへ分離。Chromium に依存しなくなり Workers Builds でそのまま通る
- Add `make contrast` / コントラスト実測を Makefile のターゲットとして追加

## [v0.6.0] - 2026-08-22

自律実行フロー（`issue-sweep` → `impl` → `refine-git`）の収束性とスループットの作り直しを中心にしたリリース。あわせて `refine` の差分版分離、`spec-audit-git` / `mock-drift` の追加、herdr の導入、install/update スクリプトのツール単位分割を含む。

### ⚠️ Breaking Changes / 破壊的変更

- Split `refine` into `refine` (whole repo) and `refine-git` (diff only) / `refine` を「リポジトリ全体対象」と「PR 差分対象」に分割。`impl` / `impl-wt` / `issue-sweep` が作った PR の研磨は `refine-git` の担当になり、`refine` を機能 PR に使うとスコープが膨張して閾値に到達しなくなる
- Rename `impl-type-r` / `impl-type-wr` to `impl-r` / `impl-wt-r` / `impl-type-r` / `impl-type-wr` を `impl-r` / `impl-wt-r` に改名。旧名では起動できない
- Require explicit `--no-pr` for PR-less sub-skill runs / `impl` / `bug-fix` / `design-fix` の PR 作成スキップを「呼び出し元が明示指示すれば可」という運用から `--no-pr` フラグ必須に変更
- Unify `refine` status vocabulary / `refine` 系の終了 status を `clean` / `iter_limit` / `no_progress` / `agent_failed` / `merge_failed` / `ci_gave_up` の enum に統一（`stuck` 等の独自文字列を廃止）。status を parse する呼び出し元に影響する
- Drop `evidence` from `.sweep/state.json` and `issue` from metrics / `.sweep/state.json` の `evidence` 配列と null 固定だった `last_counts`、`metrics.jsonl` の後方互換 `issue` フィールドを廃止（`issues[0]` で代替）

### ✨ New Features / 新機能

- Add `--auto` autonomous mode to `impl` / `bug-fix` / `design-fix` / 自律実行モード `--auto` を追加。assignee 確認・不足情報のヒアリング・不確定仕様の確認・破壊的変更の確認で停止せず、採用した前提を PR 本文に列挙して進む。Review フェーズは後段の `refine-git` に委ねる（テスト・Format & Lint・Commit・回帰テスト・デザイン検証の省略は禁止のまま）
- Add `--skip-minor` to `refine-git` / minor 指摘を閾値判定と修正対象から外すフラグを追加。`issue-sweep` からの呼び出しは常にこれを渡す
- Add `--max-inflight` to `issue-sweep` / 同時に抱える未マージ PR 数の上限を `--parallel`（実装同時数）から分離
- Add batch implementation to `issue-sweep` / 関連 Issue を 1 worktree / 1 ブランチ / 1 PR にまとめて実装するバッチモードを追加
- Add `spec-audit-git` skill / 差分スコープで仕様乖離・TODO・スキップテストを検知する `spec-audit-git` を追加
- Add `mock-drift` skill / モックと実装の乖離をコンポーネント単位でチェックする `mock-drift` を追加
- Add herdr integration / herdr をインストール対象に追加し、tmux 準拠キーバインドと Claude Code 連携フックを導入
- Add copilot fish completions / GitHub Copilot CLI の fish 補完を追加
- Add `f` / `fc` fish aliases / fugu 起動・再開用の `f` / `fc` エイリアスを追加
- Assign self on start in `impl` / `bug-fix` / 着手時に Issue の assignee へ自分を追加する挙動を追加
- Add `unzip` / `jq` to `install_packages` / インストール対象パッケージに `unzip` と `jq` を追加

### 🐛 Bug Fixes / バグ修正

- Fix non-converging refine loop caused by doc/spec findings / `doc-drift-git` / `spec-audit-git` の指摘は本質的に差分外のドキュメント修正を要求するのに、fix agent が差分内ファイルしか編集できず `out_of_scope_required` で必ず失敗していた問題を修正。`docs/**` / `*.md` / 仕様書は差分外でも編集可にし、修正に差分外の非ドキュメントファイルが必要な指摘は `out_of_scope` に分類する
- Fix unbounded improvement loop in `impl` / `impl` の改善サイクルが「指摘なしまで繰り返す」で上限なしだった問題を修正（上限 3 周、残指摘は PR 本文の「## 残課題」に列挙）
- Fix unreachable CI failure handling in `issue-sweep` / bash の `while` ループ内から `Agent` ツールを呼ぶ実行不能な擬似コードになっており、CI 失敗を検知しても何も起きずに待機が続く問題を修正。状態取得（bash）と判定・agent 再起動（LLM）を分離
- Fix `.sweep/` splitting between worktree and main repo / `.sweep/` を `CLAUDE_PROJECT_DIR` 固定にし、worktree 削除で `refine-metrics.jsonl` と `spinoff-draft.jsonl` が消えていた問題を修正
- Fix `refine-git` silently terminating the caller's sweep / `refine-git` が `issue-sweep` と同じ `state.json` を上書きして `phase=terminal` にし、Stop Hook のブロックが解除されて sweep がキュー途中で終わる経路を所有権ガードで封じた
- Fix Atomic Design guard aborting entire sweeps / フロントエンドで Atomic Design 構造が検出できないと `refine-git` が起動直後に `exit 2` し、全 Issue のマージゲートが落ちていた問題を修正（sweep 経由では警告に降格）
- Fix infinite batch retry across sessions / バッチの試行回数がメモリ上のみで、セッションを張り直すと同じバッチを無限に再試行していた問題を `attempts.json` への永続化で修正（上限 2 回）
- Fix sweep unable to terminate after giving up / 諦めたバッチ / PR をキューに残していたため Stop Hook が停止をブロックし続ける問題を修正。失敗打ち切り時も terminal 化とレポート生成を行う
- Fix `agent-skills` install aborting mid-run / `install_agent_skills` の中断を修正し、MCP 登録の失敗理由を表示するようにした
- Fix Node LTS install ordering / Node LTS のインストールを node 製 CLI より前に移動
- Fix tmux clipboard handling / tmux のクリップボードを OSC 52 送出に一本化（passthrough 有効化を含む）
- Fix `set_default_shell` reliability / `chsh` の反映検証と sudo フォールバックを追加
- Fix Stop hook path resolution / Stop hook のパスを `$HOME` 側に切り替え、未セットアップのプロジェクトでの not found を解消
- Fix `refine-sweep` engineer prompt / merge + Issue close を明示的に指示するよう修正
- Fix herdr split keybindings / herdr の split バインドを tmux 既定の `"` / `%` に統一
- Fix fugu resume alias / fugu 再開エイリアスを修正
- Fix nvim checkhealth warnings / nvim の checkhealth warning を整理
- Fix invalid permission rule / 無効な `Write(.sweep/**)` 許可ルールを削除
- Fix shellcheck warnings / shellcheck の warning 指摘を解消

### 🔧 Improvements / 改善

- Rebuild `issue-sweep` phase 2 as an in-flight pipeline / 「実装 N 件 → 全 PR の CI 待ち → また N 件」というバリアを撤去し、スロットが空いた瞬間に次のバッチを起動する方式に変更。CI 時間が実装 agent 0 本の空白にならない
- Cut review iterations in `refine-git` / 2 周目以降は前回 critical/major を出した観点のみ再走、`doc-drift-git` / `spec-audit-git` はドキュメントを触った反復のみ、`--no-merge` 時の最終 re-review を廃止。`issue-sweep` からは `--max-iter 2` を渡す。1 PR あたりのレビュー agent 起動数が最悪ケースで約 45〜65 本から約 6〜9 本になる
- Collapse duplicate Issue body reads in `issue-sweep` / 依存判定・分割判定・スコープ読み取りで Issue 本文を 3 回読んでいたのを「1 Issue = 1 agent = 1 パス」の解析に統合
- Remove `gh` N+1 calls / 親 Issue 展開を 1 コールに、PR の冪等性チェックと状態判定を 1 回の PR 一覧取得に統合。ラウンドあたりの `gh` 呼び出しが in-flight 本数に比例しなくなった
- Unify batch scope calculation / 「disjoint なら並列」と「重なるならバッチ」の逆向きの二重判定をやめ、バッチ編成 1 箇所に統合（同じバッチ = 直列、別のバッチ = 並列）
- Unify `issue-sweep` launch prompt / 1 件用とバッチ用に分裂していた起動プロンプトを 1 本に統合し、worktree は常に sweep 側が作る形にした（worktree の before/after スナップショット差分が不要になった）
- Lighten `Plan` for scoped Issues / `--auto` 時、Issue 本文にスコープ記載があれば `Plan` エージェントを起動せずその記載を実装計画として使う。仕様書探索も worktree ごと 1 回に
- Cap `issue-split-auto` fan-out / Issue 数ぶん同時起動していた分割判定を 5 件ずつのウェーブに制限
- Redesign `refine-sweep` around Issue-driven `impl-wt` / `refine-sweep` を Issue 化 → `impl-wt` で消化するフローに再設計
- Consolidate spinoff issue creation / スコープ外発見の起票をフェーズ3 の `--batch` 1 回に集約し、`issue-sweep` の spinoff 追跡既定を 1 周に絞った
- Change `issue-sweep` split judgment to content-based / 文字数や H2 数のような表層メトリクスによる事前フィルタをやめ、本文と関連仕様書を読んで判定する形に変更
- Remove external taste-skill and trim `issue-sweep` / 外部 taste-skill を除去し `issue-sweep` の冗長な記述を削減
- Split install/update scripts per tool / install / update スクリプトをツール単位に分割し、common ヘルパーも責務単位に分割
- Improve dotfiles update flow / dotfiles 更新処理を改善
- Track copilot CLI options / copilot の fish 補完を最新の CLI オプションに追随
- Revert verbose MCP registration logging / MCP 登録失敗時の詳細ログを削除

### 📝 Documentation / ドキュメント

- Add MIT LICENSE and CONTRIBUTING.md / MIT LICENSE と CONTRIBUTING.md を追加
- Add PR / Issue templates / PR / Issue テンプレートを追加
- Add license and contribution links to README / README にライセンスとコントリビューションの導線を追加

### 🏗️ Infrastructure / インフラ

- Add PR syntax checks / PR 向けに shellcheck / fish / JSON の構文チェックを追加
- Bump `actions/checkout` to v5 / `actions/checkout` を v5 に更新
- Ignore runtime artifacts / ランタイム生成物と marketplace 導入 skill を gitignore に追加

## [v0.5.0] - 2026-07-08

Atomic Design レビューの導入、sweep 系スキルの UX 統一、外部 agent-skills のマニフェスト化、Codex 環境整備を中心にしたリリース。

### ✨ New Features / 新機能

- Add `atomic-review` skill for Atomic Design compliance / Atomic Design 準拠レビュー用 `atomic-review` スキルを Claude / Codex 両方に追加。Next.js / Nuxt v3・v4 / 素の React / 素の Vue を自動判定し、依存方向・配置妥当性・layout 使用・命名・prop drilling・FW 固有ルール（'use client' 境界、Nuxt auto-import、v3→v4 srcDir 差異）をチェック
- Enforce Atomic Design in refine for frontend projects / `refine` / `refine-sweep` のフェーズ 1 に HAS_ATOMIC 検知と `atomic-review` 並列起動を追加。フロントエンド (react/vue/next/nuxt) かつ Atomic 未採用の場合は `termination_reason=atomic_design_required` で中断
- Add `impl-type-r` / `impl-type-wr` skills / `impl → refine` を連続実行し、実装から研磨・CI 緑マージまで一気通貫するスキルを追加（`impl-type-wr` は worktree 隔離版）
- Add `report-sweep` skill / 機能要望とバグ報告を一括ヒアリングし、バグは Issue のみ・機能要望は Issue+ブランチ+`spec-gen` 実行まで走らせる `report-sweep` スキルを追加
- Add `spec-sweep` skill / 複数仕様追加を事前計画で一括ヒアリングし、Issue/ブランチごとに `spec-gen` を順次実行する `spec-sweep` スキルを追加
- Add manifest-based external agent-skills management / 外部 agent-skills をマニフェスト方式（`agent-skills.txt`）で管理する仕組みと `install_agent_skills` を追加
- Add `sync_codex_mcp` helper / Claude の MCP 設定 (`claude-mcp/mcp.json`) を Codex 用 (`~/.codex/config.toml`) に同期する `sync_codex_mcp` を install.sh に追加
- Add global `.codex/AGENTS.md` / Codex 用グローバル指示ファイル `.codex/AGENTS.md` を追加し `install.sh` で `~/.codex/AGENTS.md` に symlink

### 🐛 Bug Fixes / バグ修正

- Fix agent-skills conflict guard to follow symlinks / `install_agent_skills` の Codex 側衝突ガードを symlink 先で判定する形に修正し、既存 symlink スキルとの誤検知を回避
- Fix supabase MCP env loading / supabase MCP の env を sh ラッパー経由で `~/.env` から読む形に変更し、Claude Code / Codex 起動時に env が抜ける問題を修正

### 🔧 Improvements / 改善

- Unify sweep skills on upfront hearing / sweep 系スキル（`issue-sweep` / `refine-sweep` / `report-sweep` / `spec-sweep`）を「初回一括ヒアリング＋以降割り込みなし」の UX に統一
- Extend report-sweep to run spec-gen for feature requests / `report-sweep` の機能要望フローを Issue 作成だけでなく `spec-gen` 実行まで走らせる形に拡張
- Bump supabase MCP 0.5.10 → 0.8.2 / supabase MCP を 0.5.10 から 0.8.2 にバンプ
- Loosen issue-sweep split-from sequential rule / `issue-sweep` の split-from sequential ルールを、並列セーフな条件を満たす場合に限り上書き可能に緩和

### 📝 Documentation / ドキュメント

- Update README with Fugu / Codex skills / partial install / fish aliases / README に Fugu、Codex 用スキル、`./install.sh <name>` 個別実行、fish エイリアス (`x` / `fugu`) の説明を追記
- Trim redundant intros / `SKILL.md` / `AGENTS.md` 冒頭の冗長な紹介文を削除して本題からすぐ読めるように整理

### 🏗️ Infrastructure / インフラ

- Ignore runtime state and plugin lock files / `.sweep/` などのランタイム状態ファイル、`fish_plugins.lock` などのプラグインロックファイルを `.gitignore` に追加

## [v0.4.0] - 2026-06-25

Claude Code 用に育てたスキル一式を Codex CLI / Fugu からも使えるように移植したリリース。

### ✨ New Features / 新機能

- Port 35 Claude skills to Codex CLI format / `~/dotfiles/.claude/skills/` 配下のスキル 35 件（`bug-fix` / `impl` / `refine` / `issue-sweep` / `spec-gen` / `release` 等）を Codex CLI 用フォーマット (frontmatter は `name` / `description` のみ、本文は harness 非依存の自然言語) で `~/dotfiles/.codex/skills/` に再構成。Codex / Fugu でも同じワークフローを呼び出し可能に
- Add `link_codex_skills` helper to install.sh / `lib/common.sh` に `link_codex_skills` を追加し、`install.sh` の `main` から呼んで `~/dotfiles/.codex/skills/<name>` → `~/.codex/skills/<name>` の symlink を idempotent に作成。Codex 公式バンドル (`.system/` 配下) は除外
- Naturalize Claude-specific tool vocabulary / `AskUserQuestion` / `TaskCreate` / `Agent(subagent_type=...)` / `Skill()` / `WebFetch` 等の Claude 固有ツール参照を「選択式で確認」「進捗を管理」「サブエージェントを起動して並列実行」のような harness 非依存表現に置換
- Preserve auxiliary resources verbatim / `templates/` / `references/` / `scripts/` などの補助ファイルは harness 非依存のためそのままコピー（spec-to-hugo の Hugo / Cloudflare Worker テンプレ群、halt-review のチェック基準集、code-review の観点別 references など含む）

## [v0.3.0] - 2026-06-25

Fugu (Sakana AI の Codex 設定バンドル) の install パイプライン統合と、sweep / refine 系スキルの安定化リリース。

### ✨ New Features / 新機能

- Add `install_fugu` to install.sh / `curl -fsSL https://sakana.ai/fugu/install | bash` を install パイプラインに統合。`~/.env` の `SAKANA_API_KEY` を拾えれば非対話で導入、無ければ warn してスキップ
- Add `./install.sh <name>` partial-run mode / 引数指定で個別 `install_*` 関数だけ走らせるモードを追加。全体セットアップを通さず 1 ツールだけ入れ直せる
- Add `make fugu` target / Fugu だけ単独でインストールするための Makefile ターゲットを追加
- Add fish aliases `x` / `fugu` / fish に `codex` / `codex-fugu` を `--dangerously-bypass-approvals-and-sandbox` 付きで叩く `x` / `fugu` エイリアスを追加（Claude の `c` と同じ感覚で起動）
- Add `SAKANA_API_KEY` to `.env.example` / `.env.example` に `SAKANA_API_KEY` のコメント例を追加
- Track all open issues for spinoff in refine-sweep / `/refine-sweep` の 3-0 を spinoff 限定から全 open Issue 追跡に拡張し、残 Issue を `/issue-sweep` へ自動委譲（`impl-wt` 直接起動に変更）
- Add hard_cap and double-confirm review in refine-sweep / `/refine-sweep` に hard_cap と double-confirm review を追加して暴走を抑制
- Add allow_auto_merge preflight and direct merge mode / sweep 系スキルに allow_auto_merge の preflight と direct merge モードを追加
- Auto-continue spinoff tracking until queue empty / sweep の spinoff 追跡を全 Issue 消費するまで自動継続するデフォルトに変更
- Add `.sweep/state.json` and Stop Hook terminal enforcement / sweep 系スキルに `.sweep/state.json` と Stop Hook による terminal 強制を追加

### 🐛 Bug Fixes / バグ修正

- Fix spinoff detection in sweep / sweep の spinoff 検出を `spinoff-issue` 出力に合わせて修正
- Fix fix_ineffective judgement in refine-sweep / `/refine-sweep` の fix_ineffective 判定を件数比較から fingerprint set 比較に変更（同件数でも fingerprint が変わっていれば前進とみなす）

### 🔧 Improvements / 改善

- Unify sweep skills on direct merge / sweep 系スキルを direct merge 一本化（auto-merge を廃止）
- Drop `--max-iter` soft cap in refine-sweep / `/refine-sweep` の周回数ソフト上限 `--max-iter` を廃止し hard_cap に集約
- Switch global gitignore to symlink-based / global gitignore を cp ベースから symlink (`~/.gitignore`) ベースに変更
- Move global gitignore setup to install time / SessionStart hook 方式をやめて dotfiles install 時に global gitignore を設定する方式へ
- Raise refine-sweep `max_minor` default to 5 / `/refine-sweep` の `max_minor` デフォルトを 0 → 5 に変更（`/refine` / `/issue-sweep` と揃える）

## [v0.2.0] - 2026-06-21

`/issue-sweep` / `/refine` / `/refine-sweep` の三点セットを中心とした **自律 Sweep & Refine ワークフロー** の追加。

### ✨ New Features / 新機能

- Add `/issue-sweep` skill for autonomous Issue-to-merge loop / 複数 OPEN Issue をキュー化し Stop Hook と連動して自律的に実装→auto-merge→Issue close まで進める司令塔スキルを追加
- Add `/refine` skill for iterative review-fix-merge polishing / review→修正→再 review を回して critical/major=0 ∧ minor≤閾値 まで PR を磨き上げ auto-merge と Issue close まで実行するスキルを追加
- Add `/refine-sweep` skill for repo-wide continuous polishing / リポジトリ全体に対して 4 観点 review→fix→PR→auto-merge を反復し critical/major=0 まで持っていく全体版 refine を追加
- Add `/issue-split-auto` for non-interactive Issue splitting / 大型 Issue を自律的にサブ Issue へ分割する非対話版スキルを追加（issue-sweep のフェーズ1 から呼ばれる）
- Add Stop Hook + SessionStart Hook for sweep continuity / `.sweep/queue.txt` 残時に停止をブロックする Stop Hook と、セッション開始時にオープン Issue 一覧を注入する SessionStart Hook を追加
- Parallel processing with `--parallel N` / 独立 Issue を最大 5 並列で処理する並列モードを追加
- 4-perspective parallel review / 各反復で `/code-review` / `/doc-drift` / `/spec-audit`（HALT 検知時は `/halt-review`）を並列起動して findings を集約
- Domain-staged parallel PRs in refine-sweep / 仕様書からドメイン一覧（frontend / backend / db / ci 等）を抽出し各反復でドメインごとに別 PR を並列起動、db → backend/frontend/ci の依存ウェーブで実行
- Spinoff Issue auto-tracking / sweep 開始後に作成された Parent ラベル/本文を持つ Issue を spinoff として検出、デフォルト 2 周まで自動再 sweep（`--max-rounds N` で制御、最大 5）
- refine-sweep auto-delegates spinoffs to issue-sweep / refine-sweep のフェーズ3 で spinoff を検出し `Agent(claude)` 経由で `/issue-sweep` を自動起動して実装まで委譲
- Heartbeat-based stale lock recovery / `.sweep/lock` の鮮度判定（2h）で stale を救済し誤ブロックを防止
- Telemetry to `.sweep/metrics.jsonl` and `.sweep/refine-metrics.jsonl` / 各 Issue / 反復の処理結果を JSON 1 行追記
- Project-scoped webhook notifications / `.sweep/notify.url` で Slack / Discord / ntfy.sh を URL パターンから自動判別して通知
- Auto-generated Markdown reports / フェーズ3 終了時に `.sweep/report-{sweep,refine,refine-sweep}-<ts>.md` を自動生成
- Worktree-isolated execution / 各 Issue を独立 worktree で実行、起動前後に差分検知して orphan を毎反復削除、フェーズ3 完了時に `git worktree prune`
- HALT project auto-detection / `*.templ` ファイル存在または仕様書の HALT 記述で自動検知し `/halt-review` を追加
- Parent issue auto-expansion / `/issue-sweep #<parent>` 指定時、`split-from:#<parent>` ラベル付き子 Issue を持つなら子に展開してそのフェーズだけ実装
- Merge gate via refine results / refine 結果を見て critical/major 残ありなら auto-merge を予約せず failure として手動対応へ falls back

### 🔧 Improvements / 改善

- Move sweep runtime state from `.claude/` to `.sweep/` / Claude Code の sensitive-file ガード回避のため sweep 系のキュー・lock・テレメトリを `.sweep/` ディレクトリに移動
- Refresh base branch on each Issue / 各 Issue 着手前に base branch を最新化し、直前のマージ分を取り込んでから次の修正を始める
- Auto-sequential for dangerous cases / 並列度はユーザー確認せず、危険ケースのみ自動で sequential 化
- Enforce CTO discipline in refine-sweep engineer agent / fix → PR → CI 待ちを engineer agent 内に閉じ込めメインスレッドはオーケストレーションに専念
- Set `defaultMode` to `bypassPermissions` for unattended operation / 完全無人化のため defaultMode を bypassPermissions に変更し Skill 許可漏れを補填
- Specify gh/git subcommand-level permission patterns / 許可パターンを具体化（gh/git のサブコマンド単位 + `.claude/` への書き込み）
- Expand `permissions.allow` for sweep operations / `gh pr/issue/run/api/label/workflow/repo/release/auth`, `git status/log/diff/branch/checkout/switch/fetch/pull/push/add/commit/merge/worktree/remote/stash/rev-parse/ls-files/config --local`, POSIX 各種, `curl`, `mkdir/cp/mv/test/kill -0/ps` を事前承認
- Allow `Write/Edit/Read(.sweep/**)` / sweep ランタイムの書き込みを一括許可

### 🐛 Bug Fixes / バグ修正

- Ensure `/refine` always runs inside a worktree / `/refine` も常に worktree 内で動作することを明示
- Move `/refine` from git-diff version to full version / `/refine` を git 版から通常版に切り替え、issue-sweep にも refine を統合

### File layout

| パス | 役割 |
|---|---|
| `.claude/skills/issue-sweep/SKILL.md` | sweep スキル本体 |
| `.claude/skills/refine/SKILL.md` | refine スキル本体 |
| `.claude/skills/refine-sweep/SKILL.md` | refine-sweep スキル本体 |
| `.claude/skills/issue-split-auto/SKILL.md` | 非対話的 Issue 分割スキル |
| `.claude/hooks/check-issue-queue.sh` | Stop Hook 実装 |
| `.sweep/queue.txt` | sweep キュー（gitignore） |
| `.sweep/lock` | 多重起動防止 lock（gitignore） |
| `.sweep/metrics.jsonl` | sweep テレメトリ（gitignore） |
| `.sweep/refine-metrics.jsonl` | refine テレメトリ（gitignore） |
| `.sweep/notify.url` | Webhook URL（gitignore） |
| `.sweep/report-{sweep,refine,refine-sweep}-*.md` | 自動生成レポート（gitignore） |

### Usage example

```bash
# Slack 通知をプロジェクトで有効化
echo "https://hooks.slack.com/services/T0XXX/B0XXX/xxxx" > .sweep/notify.url

# 全 OPEN Issue を端から実装→マージ→close まで
/issue-sweep

# sprint-1 ラベルだけ、並列 3
/issue-sweep label:sprint-1 --parallel 3

# 特定 PR を「軽微指摘 5 個以下」まで研磨
/refine #127

# コードベース全体を critical+major=0 まで磨く
/refine-sweep
```

---

## [v0.1.0] - 2026-05-11

初回ベースラインリリース。Mac / Ubuntu 両対応の dotfiles 一式（シェル・エディタ・言語ツールチェイン・Claude Code スキル群）。

### ✨ New Features / 新機能

#### Install / Update / Reset

- Cross-platform install for Mac and Ubuntu / Mac/Ubuntu 両対応化と言語ツール（uv/bun/rustup/fnm/Go）の自動インストール
- `install.sh` modularization into `lib/` / `install.sh` を `lib/` 配下に責務別分割
- Install `gh` and `gcloud` / `install.sh` に `gh` / `gcloud` のインストール処理を追加
- Install MolePort and Linterly / `install.sh` に MolePort / Linterly のインストールを追加
- Install cloudflared / wrangler / netlify-cli / pm2 / Cloudflare 系 + Node デプロイ系ツール群を追加
- Install Claude Code / Codex CLI / Gemini CLI / 主要 AI CLI を `install.sh` に統合
- `update.sh` and `make update` / 各ツールの update 関数と `update.sh` / `make update` を追加
- `reset-tools.sh` to reset language/AI tools / 言語ツール/AI CLI をリセットして再インストールする `reset-tools.sh` を追加
- Makefile install/update/reset/help targets / Makefile に install/update/reset/help ターゲットを追加

#### Shell / Editor

- Initial nvim / tmux / fish dump and setup / nvim/tmux/fish の初回ダンプとセットアップスクリプトを追加
- gh-dash configuration / gh-dash の設定を dotfiles に追加
- `tide-config.fish` to carry the tide prompt across machines / tide プロンプト設定を新マシンに引き継ぐ `tide-config.fish` を追加
- `cc` alias for `claude --continue` / claude --continue 用の cc エイリアスを追加
- Dotfiles-managed PATH (fish/bash) / PATH 設定を fish/bash 両対応で dotfiles 管理化
- Auto-pull dotfiles on interactive shell start / 対話シェル起動時に dotfiles を自動 pull する fish 設定を追加（後に throttle 削除）

#### Configs / Secrets

- Consolidate `~/.env` as the single env-var store / `~/.env` はsecret/非secret問わず全 env 変数の保管場所
- `.env` body moved to dotfiles, `.mcp.json` reorganized to `claude-mcp/` / `.env` 実体を dotfiles に移動し `.mcp.json` を `claude-mcp/` ディレクトリに整理
- `.claude/` and `.mcp.json` integrated into dotfiles / `.claude/` と `.mcp.json` を取り込み `~/.env` 集約方式に変更

#### Claude Code Skills

- `spec-gen` with project overview document generation / spec-gen にプロジェクト概要ドキュメント生成を追加
- `spec-review` per-finding commit flow / spec-review で指摘 1 件ごとにコミットする手順を追加
- `env-setup` pins TS/JS package manager to bun / env-setup で TS/JS のパッケージマネージャを bun に固定
- `issue-split` copies related spec into sub-issue body / issue-split でサブ Issue 本文に関連仕様を転記
- `spinoff-issue` / `spinoff-issue-en` skills + impl integration / spinoff-issue 系スキルを追加し impl 系から呼び出せるよう接続
- `impl` skills force immediate spinoff Issue creation / impl 系スキルで spinoff-issue の即時作成を強制
- `bug-report` Issue title/label unified rules / bug-report スキルに Issue タイトル・ラベルの統一ルールを追加
- `spec-to-hugo` with Cloudflare Workers + Static Assets deploy / spec-to-hugo に Cloudflare Workers + Static Assets デプロイ設定を追加
- `spec-to-hugo` Basic auth via env / spec-to-hugo に env ベースの Basic 認証を追加

#### Claude Code Settings

- `skipAutoPermissionPrompt` in `settings.json` / `settings.json` に `skipAutoPermissionPrompt` を追加
- `AskUserQuestion` usage principles in CLAUDE.md / CLAUDE.md に AskUserQuestion 利用原則を追加

### 🔧 Improvements / 改善

- Simplify `spec-to-hugo` Cloudflare deploy for UI integration / spec-to-hugo の Cloudflare デプロイを UI 連携前提に簡素化
- Add runtime data entries to `.claude/.gitignore` / `.claude/.gitignore` にランタイムデータ項目を追加
- Remove dotfiles auto-pull throttle / dotfiles 自動 pull のスロットルを削除し毎回実行に変更
- Make `secrets.fish` missing a fatal error in install.sh / secrets.fish が無い場合は `install.sh` をエラー終了させる
- README with command list / README にコマンド一覧を整備

### 🐛 Bug Fixes / バグ修正

- fish PATH adds system paths (`/usr/local/bin` etc.) / fish の PATH に `/usr/local/bin` 等のシステムパスを追加
- `brew install/upgrade` per-package loop for fault tolerance / brew install/upgrade を per-package ループで耐障害化
- `install_go` warns on version-fetch failure instead of aborting / `install_go` の version 取得失敗時に script abort せず警告で継続
- Unfreeze fisher plugin commits for new-machine install / fisher プラグインの commit を解除し新マシンでの install.sh 失敗を修正
- nvim plugin sync uses `Lazy! restore` / install.sh の nvim プラグイン同期を `Lazy! sync` から `Lazy! restore` に変更
- `fnm.fish` loads before `paths.fish` / `fnm.fish` が `paths.fish` より先にロードされる順序問題を修正
- nvim config inconsistencies / nvim 設定の不整合を修正
- `spec-to-hugo` root → /docs/ redirect on edge / spec-to-hugo のルート→/docs/ リダイレクトをエッジ側で処理
- `spec-to-hugo` unified on bun for Cloudflare deploy / spec-to-hugo を bun ベースに統一し Cloudflare デプロイを通す

### 📝 Documentation / ドキュメント

- `~/.env` is the storage location for all env vars / `~/.env` はsecret/非secret問わず全 env 変数の保管場所であることを明記
