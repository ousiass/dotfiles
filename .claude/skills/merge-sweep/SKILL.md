---
name: merge-sweep
description: 開いている複数の PR を、最新のベースから切ったまとめのブランチで、レビュー・直し・コンフリクト解消をしながら取り込み、ベースへ統合 PR を 1 本出すとき。
argument-hint: "#<pr>… [--base <base>] [--max-fix <N>]"
user-invocable: true
---

# merge-sweep

開いている複数の PR を、**最新の `origin/<base>` から切ったまとめのブランチ**へ 1 本ずつ取り込み、**ベースへの統合 PR を 1 本**出すところまで進める。取り込みの途中で、各 PR のレビュー・直し・コンフリクト解消をまとめのブランチの上で行う。無人で流す想定で、質問はしない（答える人がいない）。迷う点は「止まる」で扱い、最終報告で聞く。

`pr-batch`（各 PR のブランチを直して、ベースへ直接マージする）とは別物。**元の PR のブランチには何も書かず、統合 PR もマージしない。**

## 使い方

```
/merge-sweep #<pr>… [--base <base>] [--max-fix <N>]
```

| 引数 | 内容 |
|------|------|
| `#<pr>…` | 同じリポジトリの開いている PR 番号（1〜20 個。`#` は省略可。同じ番号は 1 つにまとめ、まとめたあとの個数で数える）。この順に取り込む |
| `--base <base>` | まとめのブランチの元で、統合 PR のベース。省略時は最初の PR のベース |
| `--max-fix <N>` | CI が落ちたときの直しの回数の上限（0 以上の整数。既定 3）。超えたら止める |

PR が 0 個・21 個以上、`--max-fix` が整数でない、未知の引数、のときは、何も触らず、理由を添えて状態 `失敗` で返す。

## 前提条件

- `gh` CLI（認証済み）、`jq`、`git`
- 作業フォルダがそのリポジトリの git リポジトリ（`origin` へ push できる）

## 作業の場所

作業フォルダの checkout は動かさない。まとめのブランチは**別の worktree**で作業する。

```bash
main_repo="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
git fetch origin
branch="merge-sweep/$(date -u +%Y%m%d-%H%M)"   # git ls-remote --heads origin "$branch" に同名があれば、秒まで付ける（%Y%m%d-%H%M%S）
wt="${main_repo}-${branch//\//-}"               # 兄弟のフォルダ
git worktree add -b "$branch" "$wt" "origin/<base>"   # 最新のベースから切る
```

`branch` は**最初に決め**、1 つの実行の中では変えない。

## 守ること

- コミットは `git commit -s`（`<type>: <日本語の説明>`）、ほかのブランチの取り込みは `git merge --signoff --no-ff`。push は `git push origin HEAD:refs/heads/<branch>`
- force push・rebase・amend・squash・reset をしない。`--no-verify` を付けない。`core.hooksPath` を上書きしない。フックが落ちたら迂回せず、原因を直す（直せなければ止める）
- **元の PR のブランチには push しない・書き換えない。** 元の PR へのコメント・レビューへの返信・スレッドの resolve・close もしない（組から外した PR にも何もしない）
- **統合 PR をマージしない。** Issue も close しない。タグ・Release を作らない。ブランチは消さない（リモートは特に、止めたあとも残す）
- CI・ジョブの再実行をしない。落ちたら直すか、止めて報告する
- push の前に、リポジトリの CI 定義（`.github/workflows` など）と同じコマンドをローカルで実行する（build・lint・test を 1 つずつ）
- **テストを消したり飛ばしたりして通さない。** テストの skip・無効化・期待値を消すこともしない。それしか手が無ければ止め、状態 `判断待ち`、理由を「テストを消す・飛ばすしか無い」にする
- **シークレット・権限・課金など、利用者の操作が要るときは止め**、状態 `判断待ち`、理由の先頭を「利用者の操作が要る：」にする
- シークレットをコード・ログ・PR 本文に書かない

## 手順

### 0. 確かめる（何も変えない）

```bash
gh pr view <pr> --json number,title,body,state,isDraft,isCrossRepository,baseRefName,headRefName,headRefOid,mergeable,reviewDecision,closingIssuesReferences
```

`<base>` を決める（`--base`、無ければ最初の PR のベース）。最初の PR を読めなければ `失敗`。

次のどれかに当たる PR は、**組から外す**（外した PR と理由を最終報告に残す。外した PR には何もしない）。

- `state` が `OPEN` でない、ドラフト
- PR のベース（`baseRefName`）が `<base>` と一致しない
- 手順 1 のレビューで、入れると危ないと判断した（バグ・セキュリティなどで、まとめのブランチ側でも安全に直せないもの）
- 手順 1 で、両方の意図を残せないコンフリクトに当たった

組から外しても、ほかの PR は続ける。**全部の PR が外れたら、worktree もブランチも PR も作らず、状態 `判断待ち` で止める**（外した PR と理由を並べる）。

### 1. 各 PR（渡された順に 1 本ずつ）

PR ごとに、次の `review` → `merge` → `resolve` → `fix` を済ませてから、次の PR へ進む。head は手順 0 で読んだ SHA に固定する。fork の PR でも、読むだけなので `git fetch origin "refs/pull/<pr>/head"` で取れる。

1. **`review`**: PR の差分（`git diff origin/<base>...<head>`）を、PR の本文・紐付いた Issue・仕様書と照らして読む。見るのは、バグ・仕様や Issue との食い違い・テスト不足・セキュリティ。**直すべきものだけ**を挙げる（好みや細かい書き方は挙げない）。あわせて、PR にすでに付いている指摘も拾う。

   - 未解決のレビューのスレッド（`isResolved` が false）
   - 変更を求めているレビュー（レビュアーごとの最新が `CHANGES_REQUESTED`）
   - bot の指摘（bot が付けたレビューコメント・PR のコメントのうち、コードの不具合や修正の提案として読めるもの。CI の要約・プレビューの URL・進み具合のコメントは除く）

   ```bash
   gh api graphql -F owner=<owner> -F repo=<repo> -F pr=<pr> -f query='query($owner:String!,$repo:String!,$pr:Int!){repository(owner:$owner,name:$repo){pullRequest(number:$pr){
     reviewThreads(first:100){pageInfo{hasNextPage endCursor} nodes{isResolved isOutdated path line comments(first:20){nodes{author{login __typename} body url}}}}
     latestReviews(first:50){nodes{author{login __typename} state body}}
     comments(first:100){pageInfo{hasNextPage endCursor} nodes{author{login __typename} body url}}}}}'
   ```

   `hasNextPage` が true なら、`endCursor` を `after` に渡して続きを取る（`reviewThreads` と `comments` のそれぞれ）。サブエージェントが使えるときは、レビューをそれにやらせてよい。入れると危ないものは、この時点で組から外す。
2. **`merge`**: PR をまとめのブランチ（`<wt>` の中）へ取り込む。

   ```bash
   git merge --signoff --no-ff -m "Merge #<pr>: <PR のタイトル>" <head の SHA>
   ```
3. **`resolve`**: コンフリクトが出たら、**両方の変更の意図を残して**解消する（これまでに取り込んだ PR の意図も、この PR の意図も）。`git diff --name-only --diff-filter=U` が空で、`git diff --check` がマーカーを報告しないことを確かめ、`git commit -s` で完了する。両方の意図を残せないときは `git merge --abort` で取り込みをやめ、その PR を組から外す（理由に、どのファイルのどの意図がぶつかったかを書く）。
4. **`fix`**: `review` で挙げた指摘のうち、まとめのブランチの上で直せるものを直し、`git commit -s -m "fix: <説明>"`。直した内容は PR ごとに控える（最終報告と PR 本文に書く）。直さなかった指摘は、理由を添えて控える。

PR ごとのレビュー・コンフリクト・直しは「直しの回数（`--max-fix`）」には**数えない**。数えるのは手順 3 の CI の直しだけ。

### 2. ローカルで CI 相当を通す

リポジトリの CI 定義（`.github/workflows` など）を読み、build・lint・test を **1 つずつ** 実行する。落ちたら、まとめのブランチの上で直して `git commit -s`（テストを消す・飛ばす・期待値を消すのは禁止）。直せなければ止める（`判断待ち`）。

ホストが高負荷（`uptime` の 1 分間の load average が `nproc` を超える）ときは、重いコマンドを同時に走らせない。

### 3. push して統合 PR を出す

```bash
git push origin HEAD:refs/heads/<branch>
gh pr create --base <base> --head <branch> --title "merge-sweep: #<pr1> #<pr2>…" --body-file <本文のファイル>
```

本文に書くのは次だけ。

- 取り込んだ PR の一覧（`Refs #<pr>` の書き方。**`Fixes` / `Closes` / `Resolves` は書かない**。元の PR が紐付けた Issue も、本文には番号を書かない）
- PR ごとの、レビューの指摘と直したところ（直さなかった指摘は理由つき）
- コンフリクトの解き方（ファイルごとに、どちらの意図をどう残したか）
- 外した PR と理由
- 確かめていないところ

### 4. CI を最後まで待つ

push した SHA について、PR の CI の**全ジョブが終わる**まで待つ。1 回のコマンドは `sleep 30` を挟んで 5 分以内に収め（ツールの打ち切りを避けるため）、終わっていなければ同じコマンドをもう一度実行する。合計の上限は 60 分。

```bash
gh api "repos/<owner>/<repo>/commits/<sha>/check-runs?per_page=100" --jq '[.check_runs[]|{name,status,conclusion}]'
gh api "repos/<owner>/<repo>/commits/<sha>/status" --jq '{state,total_count}'
```

- 全部 `completed` で `success`・`neutral`・`skipped`（外部のステータスがあれば `success`）なら通った。ただし、最初のチェックを見てから 2 分は、遅れて登録されるワークフローを待ち、そのあいだに増えたチェックも含めて判定する。通ったら止める（マージしない）
- push で CI が起動しない（3 分待ってもチェックも外部のステータスも 0 件）ときと、上限を過ぎても終わらないときは止める（`判断待ち`）。CI の再実行はしない

落ちたら **`ci_fix`**:

1. すでに `--max-fix` 回直しているなら、**止める**（状態 `判断待ち`、理由に回数と落ちたジョブを書く）
2. 失敗のログを読む（`gh run list --commit <sha> --json databaseId,name,conclusion` → `gh run view <id> --log-failed`）
3. まとめのブランチの上で直し（元の PR のブランチは変えない）、手順 2 と同じローカルの確認を通して `git commit -s` → `git push origin HEAD:refs/heads/<branch>`（通常の push。force しない）
4. 直しの回数を 1 増やして、もう一度この手順の待ちに戻る

CI の落ち方が、利用者の操作が要るもの（シークレット・権限・課金）なら、直そうとせず止める。

### 5. 片付け

CI が通ったら、まとめの worktree を `git worktree remove <wt>` で外す（ブランチは消さない）。止めたときは、原因を調べられるよう worktree を**消さず**、最終報告にパスを書く。

## 最終報告

最初の欄を状態にする（機械で読まれる）。`判断待ち` と `失敗` のときは、「結果」の先頭に `理由: …` を書く。

```
## 要点
- 状態: 完了 | 判断待ち | 失敗
- やったこと: <段階ごとに 1 行>
- 結果: 統合 PR の番号と URL、branch、head のフル SHA、CI の各ジョブの結果、使った直しの回数 <n>/<max-fix>
- 悠太さんに聞きたいこと: <止めた理由・選べる案（おすすめ付き）／なし>
- 次の一手: <…>

## PR ごと
| PR | head | レビューの指摘 | 直したところ | コンフリクト | 取り込み／外した理由 |
|----|------|---------------|------------|------------|-------------------|

## マージ後に閉じる候補
取り込んだ元の PR: #<pr1> #<pr2>…（統合 PR のマージ後に、呼び出し元が利用者の OK をもらってから close する。このスキルは close しない）
```

| 状態 | とき |
|------|------|
| `完了` | 統合 PR を出し、CI の全ジョブが通った |
| `判断待ち` | 全部の PR が外れた、直しの上限を超えた、テストを消すしか無い、利用者の操作が要る、CI が動かない、など。理由と選べる案を書く |
| `失敗` | 引数が不正、`gh` が使えない、など作業そのものができなかった |
