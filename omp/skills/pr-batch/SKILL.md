---
name: pr-batch
description: 開いている PR を、指摘の対応・コンフリクトの解消まで進め、1 つのブランチに集めて CI を 1 回だけ通し、そろってマージするとき。
argument-hint: "#<pr>… [--review fix|ai] [--base <base>] [--max-fix <N>]"
user-invocable: true
---

# pr-batch

開いている PR を、**各 PR の指摘の対応 → ベースとのコンフリクト解消 → 1 つのブランチへ集める → CI を 1 回 → ベースへマージ**まで進める。Nefos Base が swarm-console の `dispatch_task` で、順番待ちの先頭に入れて**無人**で流す。質問はしない（答える人がいない）。迷う点は「止まる」で扱い、最終報告で聞く。

## 使い方

```
/pr-batch #<pr>… [--review fix|ai] [--base <base>] [--max-fix <N>]
```

| 引数 | 内容 |
|------|------|
| `#<pr>…` | 同じリポジトリの PR 番号（1〜20 個。`#` は省略可。同じ番号は 1 つにまとめ、まとめたあとの個数で数える）。この順にまとめる |
| `--review fix` | 各 PR に付いている指摘（未解決のレビューのスレッド・変更を求めるレビュー・bot の指摘）を直す。既定 |
| `--review ai` | 各 PR を AI がレビューし、その指摘と、すでに付いている指摘を一緒に直す |
| `--base <base>` | まとめのブランチの元で、ベースへのマージ先。省略時は PR のベース。どの PR のベースも `<base>` と一致している必要がある（違う PR があれば止める） |
| `--max-fix <N>` | 直しの回数の上限（0 以上の整数。既定 3）。超えたらどの PR もマージせずに止める |

PR が 0 個・21 個以上、`--review` が `fix` / `ai` 以外、`--max-fix` が整数でない、未知の引数、のときは、何も触らず、理由を添えて状態 `失敗` で返す。

## 前提条件

- `gh` CLI（認証済み）、`jq`、`git`
- 作業フォルダがそのリポジトリの git リポジトリ（`origin` へ push できる）

## 作業の場所

作業フォルダの checkout は動かさない。PR のブランチも、まとめのブランチも、ベースへのマージも、**別の worktree** で行う。

```bash
main_repo="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
wt="${main_repo}-pr-batch-<batch の日時>-<名前>"   # 兄弟のフォルダ。名前は PR ごとに <pr>、まとめは gather、マージは merge。日時を入れるのは、止めて残した worktree と次の実行が衝突しないため
```

## 守ること

- コミットは `git commit -s`、ほかのブランチの取り込みは `git merge --signoff`（ベースへのまとめのマージは `--no-ff`）。push は `git push origin HEAD:refs/heads/<branch>`
- force push・rebase・amend・squash・reset をしない。`--no-verify` を付けない。フックが落ちたら迂回せず、原因を直す（直せなければ止める）
- push の前に、リポジトリの CI 定義（`.github/workflows` など）と同じコマンドをローカルで実行する（build・lint・test を 1 つずつ）
- **テストを消したり飛ばしたりして通さない。** テストの skip・無効化・期待値を消すこともしない。それしか手が無ければ止め、状態 `判断待ち`、理由を「テストを消す・飛ばすしか無い」にする
- **シークレット・権限・課金など、利用者の操作が要るときは止め**、状態 `判断待ち`、理由の先頭を「利用者の操作が要る：」にする
- PR に書くのは進み具合のコメントだけ。レビューへの返信・スレッドの resolve・Issue のコメントや close はしない
- 触るブランチは、渡された PR のブランチ・まとめのブランチ・ベースだけ。シークレットをコード・ログ・コメントに書かない

## 進み具合のコメント

各段階に入るたびに、その PR に 1 行のコメントを付ける。まとめの段階（`gather`・`ci`・`ci_fix`・`merge`・`done`・`stopped`）は、組の**すべての PR** に付ける。Nefos Base は GitHub からこれを読む。

```bash
scripts/progress-comment.sh <batch> <step> <attempt>   # このスキルのフォルダの scripts/。1 行を出す
gh pr comment <pr> --body "$(scripts/progress-comment.sh <batch> <step> <attempt>)"
```

```html
<!-- nefos-base:pr-batch {"batch": "pr-batch/20261210-1002", "step": "ci", "attempt": 1} -->
```

- `batch` は**最初に決める**（`pr-batch/$(date -u +%Y%m%d-%H%M)`。`git ls-remote origin` に同じ名前があれば秒まで付ける）。1 つの実行の中では変えない
- `step`: `ai_review`・`fix`・`conflict`・`gather`・`ci`・`ci_fix`・`merge`・`done`・`stopped`
- `attempt`: `ci` は CI を通した何回目か（1 から）、`ci_fix` は直しの何回目か（1 から）、`stopped` は止まった時点で使った直しの回数。それ以外は 1（手順 4 の「ベースが進んだ」でやり直したときは 2、3…）
- 直すものが無い段階も、入ったら付ける（`ci_fix` だけは CI が落ちたときにだけ入る）
- 本文はこの 1 行だけにする

## 手順

### 0. 確かめる（何も変えない）

```bash
gh pr view <pr> --json number,state,isDraft,isCrossRepository,baseRefName,headRefName,headRefOid,mergeable,mergeStateStatus,reviewDecision
```

次のどれかに当たる PR を**マージできない PR**とする。

- `state` が `OPEN` でない、ドラフト、別のリポジトリ（fork）のブランチ（push できない）
- 必須のレビューが足りない・保護の規則で満たせない（`reviewDecision` が `REVIEW_REQUIRED`、`mergeStateStatus` が `BLOCKED` で、指摘の対応や CI では解けないもの）
- PR のベース（`baseRefName`）が `<base>`（`--base`、無ければ最初の PR のベース）と一致しない。違うベースへマージすると、GitHub が PR をマージ済みにしないため

マージできない PR が 1 つでもあれば、**どの PR もマージせず、ほかを進めずに止める**（worktree もブランチも作らず、PR にコメントも付けない）。調べるのは全部の PR で、止まるのは 1 回だけ。マージできない PR が複数あっても、全部を 1 つの最終報告にまとめる。このスキルの中で、PR を組から外してよいかを自分で決めたり、外して続けたりしない。

状態は `判断待ち`。最終報告の「聞きたいこと」に、マージできない PR ごとに「#<pr> を組から外してよいか」とその理由（当たった条件）を 1 行ずつ書く。

組から外すかどうかは、呼び出し元が利用者に聞いて決める。答えが来たあとの動きは次のとおりで、このスキルは自分で走り直さない。

- マージできない PR の**全部**に答えが出てから、1 回だけ決める
- 全部「外してよい」なら、外した PR を除いた**同じ引数**（`--review`・`--base`・`--max-fix` もそのまま）で、pr-batch を新しく 1 回走らせて残りを続ける。外した PR は開いたままにし、何もしない。残りが 0 個になるなら走らせない
- 「外さない」が 1 つでもあれば、出し直さず、止まったままにする

### 1. 各 PR（渡された順に 1 本ずつ）

PR のブランチを worktree に取り出す（`git fetch origin +refs/heads/<head>:refs/remotes/origin/<head>` → `git worktree add --detach <wt> origin/<head>`。detached にするのは、同じ名前のブランチが作業フォルダなどにあっても衝突させないため。push は `HEAD:refs/heads/<head>` で行う）。push が「他の人が先に push した」で拒否されたら、`git fetch` → `git merge --signoff origin/<head>` → もう一度 push する（force はしない）。

1. **`ai_review`**（`--review ai` のみ）: PR の差分を読んでレビューする。見るのは、バグ・仕様や Issue との食い違い・テスト不足・セキュリティ。**直すべきものだけ**を挙げる（好みや細かい書き方は挙げない）。サブエージェントが使えるときはそれにやらせてよい
2. **`fix`**: 指摘を集めて直す。

   - 未解決のレビューのスレッド（`isResolved` が false）
   - 変更を求めているレビュー（レビュアーごとの最新が `CHANGES_REQUESTED`）
   - bot の指摘（bot が付けたレビューコメント・PR のコメントのうち、コードの不具合や修正の提案として読めるもの。CI の要約・プレビューの URL・進み具合のコメントは除く）
   - `ai` のときは、上の `ai_review` の指摘

   ```bash
   gh api graphql -F owner=<owner> -F repo=<repo> -F pr=<pr> -f query='query($owner:String!,$repo:String!,$pr:Int!){repository(owner:$owner,name:$repo){pullRequest(number:$pr){
     reviewThreads(first:100){pageInfo{hasNextPage endCursor} nodes{isResolved isOutdated path line comments(first:20){nodes{author{login __typename} body url}}}}
     latestReviews(first:50){nodes{author{login __typename} state body}}
     comments(first:100){pageInfo{hasNextPage endCursor} nodes{author{login __typename} body url}}}}}'
   ```

   `hasNextPage` が true なら、`endCursor` を `after` に渡して続きを取る（`reviewThreads` と `comments` のそれぞれ。`$after` の変数を足して同じクエリをもう一度投げる）。直したら `git commit -s`（`fix: <説明>`）→ ローカルで CI 相当を実行 → `git push origin HEAD:refs/heads/<head>`。
3. **`conflict`**: `git fetch origin <base>` のあと `git merge --signoff origin/<base>`（`<base>` は上の引数の `<base>`）。コンフリクトは**両方の変更を残して**解消し（`git diff --name-only --diff-filter=U` が空で、`git diff --check` がマーカーを報告しないことを確かめる）、`git commit -s` して push する。コンフリクトが無ければ何もしない

指摘の対応は PR ごとに 1 回ずつで、「直しの回数」には**数えない**。

直しきれずに、指摘やコンフリクトが残ってマージできない理由が残った PR（手順 0 の条件に後から当たった PR も同じ）があれば、手順 0 と同じ扱いにする。**どの PR もマージせず止まり**（状態 `判断待ち`、`stopped` のコメントを組に残した PR すべてに付ける）、最終報告の「聞きたいこと」に、その PR ごとに「#<pr> を組から外してよいか」と理由を書く。答えが来たあとの動き（全部に答えが出てから 1 回だけ決める・全部「外してよい」なら外した PR を除いた同じ引数で新しく 1 回走らせる・「外さない」が 1 つでもあれば出し直さない）も手順 0 と同じ。

### 2. `gather`: まとめのブランチ

```bash
git fetch origin
git worktree add -b <batch> <wt-gather> origin/<base>
# 渡された順に、各 PR のブランチ（手順 1 の push のあとの最新）をマージコミットで集める
git merge --no-ff --signoff origin/<head>
git push origin HEAD:refs/heads/<batch>
```

PR 同士のコンフリクトも、両方の変更を残して解消する（`git commit -s`）。

### 3. `ci`: まとめのブランチで CI を 1 回

push した SHA について、CI が終わるまで待つ。1 回のコマンドは `sleep 30` を挟んで 5 分以内に収め（ツールの打ち切りを避けるため）、終わっていなければ同じコマンドをもう一度実行する。合計の上限は 60 分。

```bash
gh api "repos/<owner>/<repo>/commits/<sha>/check-runs?per_page=100" --jq '[.check_runs[]|{name,status,conclusion}]'
gh api "repos/<owner>/<repo>/commits/<sha>/status" --jq '{state,total_count}'
```

- 全部 `completed` で `success`・`neutral`・`skipped`（外部のステータスがあれば `success`）なら通った。ただし、最初のチェックを見てから 2 分は、遅れて登録されるワークフローを待ち、そのあいだに増えたチェックも含めて判定する。手順 4 へ
- push で CI が起動しない（3 分待ってもチェックも外部のステータスも 0 件）ときは、**止める**。状態 `判断待ち`、理由に「まとめのブランチで CI が動かない」と書き、案を (a) push でも CI を起動する設定にする、(b) まとめ用の PR を作って CI を通すのを許す、と添える
- 上限を過ぎても終わらないときも止める（`判断待ち`）

落ちたら **`ci_fix`**:

1. すでに `--max-fix` 回直しているなら、**どの PR もマージせずに止める**（状態 `判断待ち`、理由に回数と落ちたチェックを書く）
2. 失敗のログを読む（`gh run list --commit <sha> --json databaseId,name,conclusion` → `gh run view <id> --log-failed`）
3. 直す。原因が 1 本の PR のコードにあるなら、その PR の worktree で直して `git commit -s` → push（元の PR のブランチ）→ まとめのブランチへ `git merge --signoff origin/<head>` で取り込む。PR 同士の相互作用などで 1 本に決められないときは、まとめのブランチの上で直す（PR のブランチは変えない）
4. まとめのブランチを push し、直しの回数を 1 増やして、もう一度 `ci` を待つ

### 4. `merge`: ベースへマージ

```bash
git fetch origin
git worktree add --detach <wt-merge> origin/<base>
git merge --no-ff --signoff -m "Merge <batch>: #<pr1> #<pr2>…" origin/<batch>
git push origin HEAD:refs/heads/<base>
```

- push が `non-fast-forward` / `fetch first`（ベースが進んだ）で拒否されたら、`<wt-gather>` でベースをまとめのブランチへ `git merge --signoff origin/<base>` で取り込み、`gather` の push から `ci` をやり直す。2 回続けて拒否されたら止める（`判断待ち`）
- `protected branch hook declined` / `GH006`（保護の規則）で拒否されたら止める。状態 `判断待ち`、案を (a) まとめ用の PR を作って通す、(b) 各 PR を個別にマージする、と添える
- push できたら、各 PR がマージ済みになったことを確かめる（反映に少し間があるので、30 秒おきに 2 分まで）

  ```bash
  gh pr view <pr> --json state,mergedAt --jq '.state'
  ```

  `MERGED` になっていない PR は、**その PR をマージコミットでマージする**。先に、その PR の今の head（手順 1 の push で変わっている）を取り直し、まとめのブランチに入っていることを確かめる。入っていなければ CI を通していないコードなので、マージせずに止める（`判断待ち`）:

  ```bash
  head="$(gh pr view <pr> --json headRefOid --jq .headRefOid)"
  git fetch origin && git merge-base --is-ancestor "$head" origin/<batch>
  gh pr merge <pr> --merge --match-head-commit "$head"
  ```

  これも失敗したら、状態 `判断待ち` にし、最終報告の「聞きたいこと」に、その PR について「#<pr> を組から外してよいか」と理由を書く。ただしこの PR の内容はすでにベースへ入っているので、外した PR を除いた同じ引数で新しく走らせても外せない（再実行では解けない）。外してよいかの答えが来ても、呼び出し元は再実行せず、この PR を人が扱う

### 5. 片付け

すべての PR が `MERGED` になったら、`done` のコメントを付け、**まとめのブランチだけ**を消す（Issue #97 の流れ 5）。PR のブランチは消さない。worktree とローカルのまとめのブランチも消す。

```bash
git push origin --delete <batch>
git worktree remove <wt>        # PR ごと・gather・merge の分
git branch -d <batch>
```

止めたとき（`stopped` のコメントを組のすべての PR に付けたあと）は、原因を調べられるよう、まとめのブランチと worktree を**消さず**、最終報告にパスを書く。

## 最終報告

Nefos Base は最終報告の `## 要点` を読む。最初の欄を状態にする（機械で読まれる）。`判断待ち` と `失敗` のときは、「結果」の先頭に `理由: …` を書く（利用者の操作が要るときは「利用者の操作が要る：」で始める。テストを消す・飛ばすしか無いときは「テストを消す・飛ばすしか無い」）。

```
## 要点
- 状態: 完了 | 判断待ち | 失敗
- やったこと: <段階ごとに 1 行>
- 結果: batch <pr-batch/…>、ベースへのマージ <SHA と親>、PR ごとの結果、使った直しの回数 <n>/<max-fix>
- 悠太さんに聞きたいこと: <止めた理由・選べる案（おすすめ付き）。マージできない PR は PR ごとに「#<pr> を組から外してよいか」と理由／なし>
- 次の一手: <…>

## PR ごと
| PR | head | 指摘の対応 | コンフリクト | マージ |
|----|------|-----------|------------|-------|
```

| 状態 | とき |
|------|------|
| `完了` | すべての PR が `MERGED`、まとめのブランチを消した |
| `判断待ち` | 上の「止める」に当たって止まった。理由と選べる案を書く |
| `失敗` | 引数が不正、`gh` が使えない、など作業そのものができなかった |
