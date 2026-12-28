# ~/.claude - Claude Code カスタム環境

Claude Code の開発ワークフローを拡張するスキル・エージェント・ツール群。

## ワークフロー

スキルはプロジェクトのライフサイクルに沿って連携する。典型的な流れは以下の通り。

```mermaid
graph TD
    subgraph "プロジェクト開始"
        A["/spec-gen"] -->|"設計ドキュメント + feat Issue"| B["/impl &#35;Issue"]
        B -->|"実装 → レビュー → PR"| C["/code-review-git"]
        C -->|"PR前のセルフレビュー"| C2["/doc-drift-git"]
        C2 -->|"ドキュメント整合性チェック"| D["/release"]
        D -->|"Changelog + タグ + GitHub Release"| E((完了))
    end

    subgraph "運用・保守"
        F["/bug-report"] -->|"バグを調査して Issue 作成"| G["/bug-fix &#35;Issue"]
        G -->|"修正 → テスト → PR"| H((完了))
        I["/code-review"] -->|"コードベース全体の品質チェック"| J((レポート))
        K["/doc-drift"] -->|"ドキュメントと実装の乖離検出"| L((レポート))
    end
```

> **Git 差分版**: `/code-review-git`, `/doc-drift-git` で変更差分のみを対象にチェック可能。

### 典型的なシナリオ

| シナリオ | 手順 |
|---------|------|
| **新機能を作る** | `/spec-gen` → 設計 → `/impl #Issue` → 実装 → `/code-review-git` → セルフレビュー → `/doc-drift-git` → ドキュメント整合性チェック → PR |
| **バグを直す** | `/bug-report` → Issue 作成 → `/bug-fix #Issue` → 修正 → PR |
| **リリースする** | `/release` → Changelog + タグ + GitHub Release |
| **品質を確認する** | `/code-review` で全体チェック、`/doc-drift` でドキュメント乖離チェック |

## スキル (`skills/`)

スラッシュコマンド（`/skill-name`）で呼び出せるワークフロー定義。
日本語版と英語版（`-en`サフィックス）を用意しているスキルもある。

> **Worktree 版**: `-wt` サフィックス付きのスキルは git worktree で隔離した環境で作業し、本体ブランチに影響を与えない。

### 仕様・設計

| スキル | 概要 |
|--------|------|
| `/spec-gen` | 新規プロジェクトの設計ドキュメント一式を対話的に作成。既存仕様書への追記にも対応 |
| `/spec-review` | 仕様書をレビューし、指摘を1件ずつユーザー確認しながら修正 |
| `/issue-split-auto` | 大きな Issue を非対話でスコープ単位のサブ Issue に自動分割（issue-sweep 連携用） |
| `/spec-to-hugo` | 既存の仕様書ディレクトリをHextraテーマのHugoサイトに変換。Mermaid図ズーム・PDF埋め込み・Netlifyデプロイ対応 |
| `/design-spec` | 対話的にデザイン仕様書（UI/UX）を作成・既存ドキュメントに追記 |
| `/design-review` | UIコンポーネントのデザイン品質をレビューし、Issueまたはレポートとして生成 |
| `/ousiass-design-guide` | 仕様書・docs に Ousiass 共通デザインガイド（brand-guide）を参照として取り込む。トークンは名前で参照し、ガイドにない部品は使わない。`design-spec` の土台 |
| `/ousiass-design-check` | 実装・PR・画面が Ousiass 共通デザインガイドに沿っているかを確認しカテゴリ別（C/T/S/I/M/O/B）Issue またはレポートにする。`design-review` は置き換えず、ガイド準拠に特化 |
| `/ousiass-design-check-split` | `/ousiass-design-check` の並列版（単体でも使え、`/ousiass-design-sweep-split` の check 部品）。同じ基準・Issue 形式で、色 / 文字と形 / UI 部品 / 重なり・動き・アイコンの 4 グループを並列 agent で確認し、全項目の確認状況（coverage）を返させて読み飛ばしを防ぐ。基準は `ousiass-design-check` を参照（複製しない） |
| `/ui-trim` | 冗長なUI要素・文言を検出し、削除・簡潔化・ヘルプ移動の提案をIssue化（実装は `/impl`）。`design-review` とは別観点 |
| `/design-request` | デザインを見ながら対話で変更要望をまとめ、構造化されたIssueを作成 |
| `/design-fix` | デザインレビューやデザイン変更Issueの指摘を修正し、デザイン検証付きでPRを作成 |
| `/rfp` | 対話形式でヒアリングし、構造化されたRFP（提案依頼書）をMarkdownで作成 |
| `/halt` | HALT（HTMX+Atomic+Lit+Templ）フロントエンドアーキテクチャを仕様書に追加 |

### 実装

| スキル | 概要 |
|--------|------|
| `/impl` | 要件→スコープ分割→実装→レビュー→コミット→PRを小スコープで反復 |
| `/impl-wt` | git worktree で隔離した環境で実装サイクルを回し、PRを作成。`--base <branch>`（省略時は開始時のブランチ）を `git fetch origin` のあと `git worktree add --no-track -b <作業ブランチ> <パス> origin/<base>` と起点を明示して切り、残存 worktree／ブランチは最新の `origin/<base>` との差分を確認して `git merge --signoff --no-ff` で取り込んでから使う |
| `/impl-r` | `/impl` → `/refine-git` を連続実行し、実装から研磨・CI 緑マージまで一気通貫 |
| `/impl-wt-r` | `/impl-wt` → `/refine-git` を worktree 隔離で連続実行し、実装から研磨・CI 緑マージまで一気通貫 |
| `/issue-sweep` | 複数 Issue をキュー化し Stop Hook と連動して端から自律連続実装・PR マージまで進める。`--parallel N` で並列、`--abort` で中止。実行中の同一プロジェクトでの並行作業は別 worktree から行うこと。バッチの worktree は、ラウンドごとに取り直した最新の `origin/<base>` から切る（取得失敗を `|| true` で握りつぶさず、失敗したラウンドは起動を見送る。ローカルの `<base>` は進めない） |

### バグ

| スキル | 概要 |
|--------|------|
| `/bug-report` | 対話形式でバグをヒアリングし、コード調査の上で構造化されたGitHub Issueを作成 |
| `/bug-fix` | 再現確認→原因特定→修正→回帰テストを体系的に実行 |
| `/bug-fix-wt` | git worktree で隔離した環境でバグ修正・回帰テスト・PR作成。`--base <branch>` でベースを受け取り（`git branch --show-current` には頼らない）、`git fetch origin` のあと最新の `origin/<base>` から worktree を切る。残存 worktree／ブランチは最新の `origin/<base>` との差分を確認してから使う |

### レビュー・品質

| スキル | 概要 |
|--------|------|
| `/code-review` | コードベース全体の品質チェックとリファクタリングレビュー。レポート生成 |
| `/code-review-git` | gitリモートとの差分を対象にコード品質チェック＋ドキュメント乖離検出 |
| `/refine-git` | **PR の差分のみ**を対象に review→修正→再review を反復し critical/major=0 ∧ minor≤閾値 まで研磨後、CI 緑を待ってマージ + Issue close まで実行（`--no-merge` で研磨のみ）。実装 PR の研磨はこちらが既定 |
| `/refine` | **リポジトリ全体**を対象に同じループを回し、修正を 1 本の PR にまとめる。小〜中規模リポジトリの一括クリーンアップ用 |
| `/refine-sweep` | 全コードベースに対して 4 観点 review→fix→PR→merge を反復し critical/major/minor をゼロまで磨く（`--no-minor` で軽量モード）。仕様書のドメイン軸で並列 PR。spinoff も自動 `/issue-sweep` 委譲で実装まで完了 |
| `/ousiass-design-sweep` | `/ousiass-design-check` → `/design-fix` を、指摘が 0 件（2 回連続）になるまで自律で反復。対象ファイルが重ならない Issue は fix を並列、重なるものは 1 worktree で直列。最後の check のあと、溜まったスコープ外（spinoff）を起票するだけでなく実装まで行って終わる（実装後の再 check なし）。`--single-pr` / `--multi-pr`、`--abort` は `issue-sweep` と同じ |
| `/ousiass-design-sweep-split` | `/ousiass-design-sweep` の check を観点別（4 グループ）の並列 agent にした試作版。差分だけを持ち、fix・判定・spinoff 実装は `/ousiass-design-sweep` のとおり。coverage で確認漏れを検出する |
| `/doc-drift` | ドキュメントと実装コードの整合性をチェックし、乖離レポートを生成 |
| `/doc-drift-git` | gitリモートとの差分を対象にドキュメントとコードの整合性チェック |
| `/spec-audit-git` | gitリモートとの差分を対象に仕様乖離・TODO・スキップテストを検知（`--report-only` で Issue 化なし） |

### リリース・運用

| スキル | 概要 |
|--------|------|
| `/release` | Changelog生成・バージョンタグ・GitHubリリースノート作成・レジストリpublish |
| `/resolve-conflicts` | PR番号を指定してコンフリクトをgit worktreeで安全に解消 |
| `/omp-done-check` | omp の完了報告を、`gh pr view` / `gh pr checks` で head と CI を確かめてから ✅ にして悠太さんへ報告 |
| `/omp-intake-check` | ほかのボットからの omp 依頼を、送る前に 5 項目で確認。決まっていない点は依頼元へ差し戻し |
| `/omp-instruction-card` | omp のペインへ、指示の全文を見せて確認を取り、貼り付け・Enter・Working 確認まで行う |
| `/merge-closeout` | `<PR> [--close "#12 #13"] [--head <SHA>] [--yes]`。マージ確認 → マージコミットでマージ → `--close` の Issue だけ close（無ければ close しない）→ state 確認 → base の CI と自動リリースを `gh run watch` で見届け（リリースは手動で出さない） |
| `/issue-ready` | `#<番号> [--json]`。Issue が実装にそのまま進められるか（レディか）を、目的・受け入れ条件・範囲（バグは再現の手がかり・期待する動き・実際の動き）と仕様書との合致で判定する。コードや仕様書を読めば着手できる粒度なら ready に通し、再現手順は必須にしない（内部バグ・スピンオフは対象箇所と症状で足りる）。先に区分（`category`）を確かめ、具体的な証拠があるときだけ `maybe_done`（閉じ忘れ候補）・`needs_verify`（確認待ち。両方に当たれば優先）を選ぶ（どちらも `ready: false`）。`--json` では最後の 1 行に `{"issue_ready": {…, "category": "ready\|not_ready\|maybe_done\|needs_verify", …}}` を返す（`category` は省略可。旧形式も読める）。質問せず、Issue・ラベル・リポジトリには何も書かない。Nefos Base がヘッドレスで呼ぶ |
| `/pr-batch` | `#<pr>… [--review fix\|ai] [--base <base>] [--max-fix <N>]`。開いている PR を、指摘の対応 → コンフリクト解消 → `pr-batch/<日時>` に集める → CI を 1 回 → ベースへマージコミットでマージ → 各 PR がマージ済みか確認 → まとめのブランチを削除、まで無人で進める。マージできない PR（ドラフト・fork・必須レビュー不足・ベース違い）が 1 つでもあれば、どの PR もマージせず `判断待ち` で止まり、PR ごとに「組から外してよいか」を聞く（全部「外してよい」なら、外した PR を除いた同じ引数で呼び出し元が新しく 1 回走らせる）。直しの回数が上限を超える・テストを消すしか無い・利用者の操作が要るときも、どの PR もマージせず `判断待ち` で止まる。各段階で PR に進み具合のコメントを付ける。Nefos Base が呼ぶ |
| `/merge-sweep` | `#<pr>… [--base <base>] [--max-fix <N>]`。開いている複数の PR を、最新の `origin/<base>` から切った `merge-sweep/<日時>` へ 1 本ずつ（レビュー → `git merge --signoff --no-ff` → コンフリクト解消 → 直し）取り込み、ベースへ統合 PR を 1 本出して CI の全ジョブが終わるまで待つ。元の PR のブランチには書かず、コメント・返信・resolve・close もしない。統合 PR はマージしない。入れないほうがいい PR（ドラフト・レビューで危ない・両方の意図を残せないコンフリクト）は組から外して続け、報告に理由を残す。元のベースが `<base>` と違う PR も、それだけでは外さず（レビューの差分は PR 自身のベースから）、`<base>` から切ったまとめのブランチへ取り込む。マージ後に閉じる候補として、取り込んだ元の PR の番号を最終報告に並べる（元の PR は統合 PR のマージ後に呼び出し元の Base が閉じる）。最初の PR を取り込めた時点で統合 PR をドラフトで作り、`<!-- nefos-base:merge-sweep:progress -->` で始まる進み具合のコメントを 1 件だけ作って段階（`stage`: `reviewing`・`merging`・`resolving-conflict`・`fixing`・`local-checks`・`ci-waiting`・`ci-fixing`・`ready`・`needs-decision`・`failed`）が変わるたびに同じコメントを書き換え、止まるとき（`ready`・`needs-decision`・`failed`）に `<!-- nefos-base:merge-sweep:result -->` の最終報告のコメントを足す（コメントは `scripts/progress.sh`・`open-pr.sh`・`finish.sh` だけで書き、`stage`・`status` は許可の値以外を拒む。`finish.sh` はどの終わり方でも最終報告の前に必ず実行し、読み直して確かめる。PR 本文の一時ファイルは実行ごとの `mktemp`）（`ready` ならドラフトを解除。全部外れたら PR を作らず `status` が `no-pr` の JSON を最終報告にだけ載せる）。`pr-batch`（各 PR のブランチを直してベースへ直接マージ）とは別 |
| `/pr-flow` | `<PR> [--fix] [--post-comments] [--merge] [--head <SHA>]`。PR を 1 本だけ、状態の確認 → レビュー（PR の差分と既存の指摘）→ 結果を書く、まで進める。旗は選んだものだけが効き、無ければ安全側（コードを直さない・GitHub へ書かない・マージしない）。`--merge` は PR がドラフトなら、指摘が残らず CI が全部通ったところでドラフトも解除する。同じ引数で呼び直すと、head・ドラフト・チェックを取り直して終わっていない工程から続ける（自分の push で head が変わった場合はマージせず残りを進め、それ以外の更新は差分を示して止まる）。`--fix` は指摘を worktree で直してテストし `git commit -s` で PR のブランチへ push（ベースが遅れている／コンフリクトしているときは、`git fetch origin` のうえ `git merge --signoff --no-ff origin/<base>` で最新のベースを取り込んでから push する。機械的に解ける範囲だけで、仕様判断・設計判断が要るコンフリクトは止めて `判断待ち`。取り込みの push で head が変わるので、同じ実行ではマージしない）、`--post-comments` はレビュー結果を PR にコメント 1 件で投稿、`--merge` はレビュー OK・CI 通過・コンフリクトなしのときだけ通常のマージコミットでマージ。`--merge` があっても 40 桁の `--head` が無い・PR の head と違うとき（push で head が変わったときも）はマージしない（`--match-head-commit` 付き）。引数が読めなければ何もせず `失敗`。Nefos Base の単発 PR フローが呼ぶ（`.claude` / `.codex` / `omp/skills` の 3 版） |
| `/retro` | ミスの型を 1 行ずつ記録し、月 1 回見直して同じ型が 2 回以上なら dotfiles の Issue にする |
| `/desktop-qa` | Windows 実機のデスクトップアプリを puppet-remo（Nefos Remote）の MCP で、対象リポジトリの `qa/desktop-checklist.md` どおりに 1 項目ずつ OK/NG・根拠・スクショで確認。入れる前の状態を記録し、入れたものを片づけてレポート（`/tmp/swarm-console/reports/0_<pane>.md`）。MCP は `scripts/remo.py` で呼ぶ（トークンを伏せ、セッションを使い回して操作権を保つ） |

### メタ（スキル管理）

| スキル | 概要 |
|--------|------|
| `/skill-creator` | Anthropic公式ガイドに基づく高品質なスキル作成。プログレッシブディスクロージャ・トークン最適化対応 |
| `/skill-reviewer` | 既存スキルを公式ガイド基準で監査し、改善点を提示 |
| `harness-model` | サブエージェントのモデル方針（Claude Code=Opus、Cursor=親継承）。他スキルから参照 |

## エージェント (`agents/`)

Task ツールの `subagent_type` で指定して使うカスタムエージェント。

| エージェント | 概要 |
|-------------|------|
| `develop` | 最小限のコード変更を実装する。Claude Code は opus、Cursor は `.cursor/agents` で親継承 |
| `review` | 読み取り専用レビュー。モデル方針は `develop` と同じ |

エージェントの構成（`impl` の Plan → develop → review など）を変えるときは、先に `evals/`（リポジトリ直下）の e2e eval で基準値を取り、1 変更ずつ比べる。
`claude -p` と `omp -p` の両方で動き、モデルを呼ばない dry モードで配線を確かめられる。使い方は `evals/README.md`。

## ツール (`tools/`)

### swm - LLMプロバイダー切り替えCLI

複数の LLM プロバイダー（Claude, GLM, DeepSeek, ローカル等）の環境変数をワンコマンドで切り替える Go ツール。

```bash
# セットアップ
cd ~/.claude/tools/swm && make install
swm init

# ~/.bashrc or ~/.zshrc に追加
eval "$(swm env)"
```

| コマンド | 動作 |
|---------|------|
| `swm init` | `~/.claude/llm/providers.yaml` を生成 |
| `swm use <name>` | アクティブプロバイダーを切り替え |
| `swm current` | 現在のプロバイダーとモデルを表示 |
| `swm list` | 全プロバイダー一覧（アクティブに★） |
| `swm env` | 環境変数を `export` 形式で出力 |

## ディレクトリ構成

```
~/.claude/
├── CLAUDE.md              # グローバル指示（コミット規約・コーディング方針）
├── settings.json          # Claude Code 設定
├── skills/                # スラッシュコマンドで呼べるスキル定義
├── agents/                # カスタムエージェント定義
├── tools/swm/             # swm CLI ソースコード
└── llm/
    ├── providers.yaml     # LLM プロバイダー定義
    └── active             # 現在のアクティブプロバイダー
```
