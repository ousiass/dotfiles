---
name: merge-sweep
description: 開いている複数の PR を、最新のベースから切ったまとめのブランチで、レビュー・直し・コンフリクト解消をしながら取り込み、ベースへ統合 PR を 1 本出すとき。
argument-hint: "#<pr>… [--base <base>] [--max-fix <N>]"
user-invocable: true
---

# merge-sweep

開いている複数の PR を、**最新の `origin/<base>` から切ったまとめのブランチ**へ 1 本ずつ取り込み、**ベースへの統合 PR を 1 本**出すところまで進める。取り込みの途中で、各 PR のレビュー・直し・コンフリクト解消をまとめのブランチの上で行う。無人で流す想定で、質問はしない（答える人がいない）。迷う点は「止まる」で扱い、最終報告で聞く。進み具合と最終報告は統合 PR のコメントにも残し、Nefos Base が読む（「統合 PR のコメント」）。

`pr-batch`（各 PR のブランチを直して、ベースへ直接マージする）とは別物。**元の PR のブランチには何も書かず、統合 PR もマージしない。**

## 使い方

```
/merge-sweep #<pr>… [--base <base>] [--max-fix <N>]
```

| 引数 | 内容 |
|------|------|
| `#<pr>…` | 同じリポジトリの開いている PR 番号（1〜20 個。`#` は省略可。同じ番号は 1 つにまとめ、まとめたあとの個数で数える）。この順に取り込む |
| `--base <base>` | まとめのブランチの元で、統合 PR のベース。省略時は最初の PR のベース。取り込む PR の元のベース（`baseRefName`）がこれと違っても、それだけでは組から外さない |
| `--max-fix <N>` | CI が落ちたときの直しの回数の上限（0 以上の整数。既定 3）。超えたら止める |

PR が 0 個・21 個以上、`--max-fix` が整数でない、未知の引数、のときは、何も触らず、理由を添えて状態 `失敗` で返す。

## 前提条件

- `gh` CLI（認証済み）、`jq`、`git`
- このスキルのフォルダの `scripts/`（`progress.sh`・`open-pr.sh`・`finish.sh`・`lib.sh`）。以降 `<scripts>` と書く。統合 PR のコメントは**必ずこのスクリプトを通して**書く（stage・status を許可の値だけに絞り、結果のコメントを書き忘れないため）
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
- **統合 PR に書くのは、進み具合のコメント 1 件と最終報告のコメント 1 件だけ**（下の「統合 PR のコメント」の 2 件）。ほかのコメント・レビューはしない
- **統合 PR のコメントは `<scripts>/progress.sh`・`open-pr.sh`・`finish.sh` でだけ書く。** `gh api`・`gh pr comment` で直接書かない。`stage` の値は 10 個（`reviewing`・`merging`・`resolving-conflict`・`fixing`・`local-checks`・`ci-waiting`・`ci-fixing`・`ready`・`needs-decision`・`failed`）だけで、`pr-batch` の `done`・`stopped` などは使えない（スクリプトが拒む）
- **どの終わり方でも（成功・失敗・判断待ち・全部外れた）、最終報告の前に必ず `<scripts>/finish.sh` を実行する。** 結果のコメントを書かないまま報告しない。`finish.sh` が非 0 で終わったら、原因を直して同じ引数でもう一度実行する（実行し直しても結果のコメントは増えない）
- PR 本文・コメント本文の一時ファイルは、実行ごとに `mktemp` で作る（`body_md="$(mktemp "${TMPDIR:-/tmp}/merge-sweep-body.XXXXXX")"`）。`/tmp/ms_body.md` のような共有の固定名にしない（同時に走る別の実行と本文が混ざる）。使い終わったら消す
- CI・ジョブの再実行をしない。落ちたら直すか、止めて報告する
- push の前に、リポジトリの CI 定義（`.github/workflows` など）と同じコマンドをローカルで実行する（build・lint・test を 1 つずつ）
- **テストを消したり飛ばしたりして通さない。** テストの skip・無効化・期待値を消すこともしない。それしか手が無ければ止め、状態 `判断待ち`、理由を「テストを消す・飛ばすしか無い」にする
- **シークレット・権限・課金など、利用者の操作が要るときは止め**、状態 `判断待ち`、理由の先頭を「利用者の操作が要る：」にする
- シークレットをコード・ログ・PR 本文に書かない

## 統合 PR のコメント（Nefos Base が読む）

Nefos Base は、統合 PR のコメントから進み具合と結果を読む。`pr-batch` の `<!-- nefos-base:pr-batch {…} -->` と同じく、行頭の HTML コメントのマーカー `<!-- nefos-base:… -->` で見分けるので、**マーカーの文字・JSON のキー・stage と status の値は変えない**。`pr-batch` は段階ごとに 1 行を足すが、`merge-sweep` は進み具合を 1 件だけ作って書き換える（結果は別の 1 件を足す）。

| マーカー（コメントの 1 行目） | 件数 | 書くとき | 中身 |
|---|---|---|---|
| `<!-- nefos-base:merge-sweep:progress -->` | 1 件だけ。段階が変わるたびに**同じコメントを書き換える** | 統合 PR を作った直後（`open-pr.sh`）から、止まるまで（`progress.sh`・`finish.sh`） | マーカー・JSON コードブロック 1 つ・その下に人向けの 1 行 |
| `<!-- nefos-base:merge-sweep:result -->` | 1 件**足す**（書き換えない） | 止まるとき（`ready`・`needs-decision`・`failed`。`finish.sh`） | マーカー・JSON コードブロック 1 つ |

統合 PR を作る前の段階（最初の PR を取り込むまで）はコメントを書けない。最初の進み具合は、統合 PR を作った時点の段階から始める。

### 進み具合のコメント

````markdown
<!-- nefos-base:merge-sweep:progress -->
```json
{
  "version": 1,
  "stage": "ci-waiting",
  "current_pr": null,
  "included": [11, 12],
  "excluded": [{"pr": 13, "reason": "ドラフトのため"}],
  "pending": [],
  "ci_fix_count": 0,
  "updated_at": "2026-12-16T01:23:45Z"
}
```
統合 PR の CI を待っています（取り込み 2 本・外し 1 本）。
````

| 項目 | 型 | 意味 |
|---|---|---|
| `version` | 数 | 形の版。今は `1` |
| `stage` | 文字列 | 今の段階（下の表の固定の英字だけ） |
| `current_pr` | 数 or `null` | `reviewing`・`merging`・`resolving-conflict`・`fixing` のとき、いま扱っている元の PR の番号。それ以外は `null` |
| `included` | 数の配列 | まとめのブランチへ取り込み済みの元の PR |
| `excluded` | `{"pr","reason"}` の配列 | 組から外した PR と理由（理由は 1 行） |
| `pending` | 数の配列 | まだ取り込んでいない（これから扱う）PR。`current_pr` は含めない |
| `ci_fix_count` | 数 | 手順 4 の CI の直しに使った回数（`--max-fix` に数えるもの） |
| `updated_at` | 文字列 | 書き換えた時刻（UTC の ISO 8601、`Z` 付き） |

| stage | 段階 |
|---|---|
| `reviewing` | PR をレビュー中（手順 1 の `review`） |
| `merging` | 取り込み中（`merge`） |
| `resolving-conflict` | コンフリクト解消中（`resolve`） |
| `fixing` | 直し中（`fix`） |
| `local-checks` | ローカルの build・lint・test（手順 2） |
| `ci-waiting` | 統合 PR の CI 待ち（手順 4） |
| `ci-fixing` | CI 落ちの直し（手順 4 の `ci_fix`） |
| `ready` | CI が全部通ってマージ待ち |
| `needs-decision` | 判断待ちで止まった |
| `failed` | 続けられず止まった |

書き換えは `progress.sh` で行う。stage が上の表の 10 個以外・`--current` の付け方が違う（`reviewing`・`merging`・`resolving-conflict`・`fixing` のときだけ必須、それ以外は付けられない）ときは、何も書かずに失敗する。JSON は `jq` で組むので、理由の引用符・日本語・改行は壊れない。コメントは、マーカーで始まる既存の 1 件を探して書き換え、無ければ作る（id を控えておく必要は無い）。標準出力にコメントの id を出す。

```bash
<scripts>/progress.sh <owner>/<repo> <integration_pr> <stage> \
  [--current <pr>] [--included 11,12] [--pending 14,15] \
  [--excluded '13=ドラフトのため']… [--ci-fix <N>] [--line '人向けの 1 行']
# 例: <scripts>/progress.sh o/r 120 ci-waiting --included 11,12 --excluded '13=ドラフトのため' --ci-fix 1
```

`--line` を省くと、stage に合わせた 1 行を書く。`--included`・`--excluded`・`--pending` は、書き換えるたびに**全体を**渡す（足し算ではなく、その時点の全部）。

### 最終報告のコメント

止まるとき（`ready`・`needs-decision`・`failed`）に、統合 PR へ 1 件足す。同じ JSON を、最終報告の中にも入れる。

````markdown
<!-- nefos-base:merge-sweep:result -->
```json
{
  "version": 1,
  "status": "ready",
  "base": "main",
  "branch": "merge-sweep/20261216-0100",
  "integration_pr": 120,
  "head_sha": "0123456789abcdef0123456789abcdef01234567",
  "ci": "success",
  "included": [11, 12],
  "excluded": [{"pr": 13, "reason": "ドラフトのため"}],
  "close_candidates": [11, 12],
  "untested": ["docker での動作"],
  "decision_needed": null
}
```
````

| 項目 | 型 | 意味 |
|---|---|---|
| `version` | 数 | 形の版。今は `1` |
| `status` | 文字列 | `ready`（CI が全部通った）・`needs-decision`（判断待ちで止まった）・`failed`（続けられず止まった）・`no-pr`（全部の PR が外れて統合 PR を作らなかった） |
| `base` | 文字列 | 統合 PR のベース |
| `branch` | 文字列 or `null` | まとめのブランチ。作らなかったとき（`no-pr`）は `null` |
| `integration_pr` | 数 or `null` | 統合 PR の番号。作らなかったときは `null` |
| `head_sha` | 文字列 or `null` | まとめのブランチの先頭のフル SHA（40 桁）。ブランチが無いときは `null` |
| `ci` | 文字列 | `success`（全ジョブが通った）・`failure`（落ちた）・`pending`（終わっていない）・`none`（CI が動かなかった、または統合 PR が無い） |
| `included` | 数の配列 | 取り込んだ元の PR |
| `excluded` | `{"pr","reason"}` の配列 | 組から外した PR と理由 |
| `close_candidates` | 数の配列 | 統合 PR のマージ後に閉じる元の PR（取り込んだもの。`included` と同じ。外した PR は入れない） |
| `untested` | 文字列の配列 | 確かめていないところ（無ければ `[]`） |
| `decision_needed` | 文字列 or `null` | 利用者に決めてほしいこと（`needs-decision` と `failed` で書く。それ以外は `null`） |

| status | 状態（最終報告の最初の欄） | とき |
|---|---|---|
| `ready` | `完了` | 統合 PR を出し、CI の全ジョブが通った |
| `needs-decision` | `判断待ち` | 直しの上限を超えた、テストを消すしか無い、利用者の操作が要る、CI が動かない、など |
| `failed` | `失敗` | 引数が不正、`gh` が使えない、など作業そのものができなかった |
| `no-pr` | `判断待ち` | 全部の PR が外れた |

### 止まるとき（必須）

**どの終わり方でも、最終報告の前に `<scripts>/finish.sh` を 1 回実行する。** 止まる理由は、CI が通った（`ready`）・判断待ち（`needs-decision`）・続けられない（`failed`）・全部外れた（`no-pr`）のどれか。`finish.sh` は、統合 PR があるとき次を順に行い、最後に GitHub から読み直して確かめる。

1. 進み具合のコメントを、止まる段階（`ready`・`needs-decision`・`failed`。`current_pr` は `null`）に書き換える（無ければ作る）
2. `ready` のときだけ、統合 PR のドラフトを外す（マージはしない）
3. 結果のコメントを 1 件足す（同じ内容がすでにあれば足さない）
4. 進み具合の stage・結果のコメント・（`ready` なら）ドラフトが外れていること・`head_sha` が統合 PR の head と同じことを確かめる。足りなければ非 0 で終わる

```bash
<scripts>/finish.sh <owner>/<repo> <integration_pr> <status> --base <base> --branch <branch> --head-sha <40 桁> --ci <ci> \
  [--included 11,12] [--excluded '13=ドラフトのため']… [--untested '確かめていないところ']… [--decision '止まった理由・決めてほしいこと'] [--ci-fix <N>]
```

- `status` は `ready`・`needs-decision`・`failed`・`no-pr`（下の表）。`--ci` は `success`・`failure`・`pending`・`none`。`ready` は `--ci success` のときだけ
- `--head-sha` は、push 済みのまとめのブランチの先頭（`git rev-parse origin/<branch>`。未 push のコミットがあると統合 PR の head と合わない）。統合 PR の head と違うと、何も書かずに失敗する
- `needs-decision`・`failed` には `--decision`（理由）が要り、それ以外では付けない
- 標準出力の最後の 1 行が結果の JSON（1 行）。最終報告の「結果 JSON」にそのまま入れる（呼び出し側が報告ファイルを指定していれば、そこにも）

統合 PR が無いとき（`no-pr`、または最初の PR を取り込む前に `failed` になったとき）は、コメントを付ける先が無いので、統合 PR の番号に `none`、リポジトリに `-` を渡す。GitHub には何も書かず、結果の JSON だけを出す（`--ci none`。`integration_pr`・`branch`・`head_sha` は `null`）。

```bash
<scripts>/finish.sh - none no-pr --base <base> --ci none --excluded '11=ドラフトのため'
<scripts>/finish.sh - none failed --base <base> --ci none --decision '引数が不正: PR が 0 個'
```

## 手順

### 0. 確かめる（何も変えない）

```bash
gh pr view <pr> --json number,title,body,state,isDraft,isCrossRepository,baseRefName,headRefName,headRefOid,mergeable,reviewDecision,closingIssuesReferences
```

`<base>` を決める（`--base`、無ければ最初の PR のベース）。最初の PR を読めなければ `失敗`。

次のどれかに当たる PR は、**組から外す**（外した PR と理由を最終報告に残す。外した PR には何もしない）。

- `state` が `OPEN` でない、ドラフト
- 手順 1 のレビューで、入れると危ないと判断した（バグ・セキュリティなどで、まとめのブランチ側でも安全に直せないもの）
- 手順 1 で、両方の意図を残せないコンフリクトに当たった

PR の元のベース（`baseRefName`）が `<base>` と違っていても、それだけでは組から外さない。`<base>` から切ったまとめのブランチへ、手順 1 のとおり取り込む（積み重ねた PR の上の PR など）。`mergeable` は PR 自身のベースに対する値なので、取り込めるかの判断には使わない（コンフリクトは手順 1 の実際の `merge` で見る）。ベースが違う PR は、番号と `baseRefName` を控え、最終報告と統合 PR の本文に書く。

組から外しても、ほかの PR は続ける。**全部の PR が外れたら、worktree もブランチも PR も作らず、状態 `判断待ち` で止める**（外した PR と理由を並べる）。コメントを付ける PR が無いので、`finish.sh - none no-pr …`（「止まるとき」）で `status` が `no-pr` の結果 JSON を出し、最終報告にだけ載せる。

### 1. 各 PR（渡された順に 1 本ずつ）

PR ごとに、次の `review` → `merge` → `resolve` → `fix` を済ませてから、次の PR へ進む。head は手順 0 で読んだ SHA に固定する。fork の PR でも、読むだけなので `git fetch origin "refs/pull/<pr>/head"` で取れる。

1. **`review`**: PR の差分（`git diff origin/<baseRefName>...<head>`。PR 自身のベースとの差分なので、`baseRefName` が `<base>` と違うときも、その PR の変更だけが出る）を、PR の本文・紐付いた Issue・仕様書と照らして読む。`baseRefName` が `<base>` と違うときは、`git fetch origin "<baseRefName>"` で `origin/<baseRefName>` を最新にしてから差分を取り、あわせてまとめのブランチへ実際に入る差分（`git diff origin/<base>...<head>`）も見る。PR のベース側のブランチにある別の変更も一緒に入るためで、その分も同じ観点で読み、入れると危ないものは組から外す。一緒に入る別の変更は `git log --oneline origin/<base>..<head>` で確かめ、控える（最終報告と統合 PR の本文に書く）。見るのは、バグ・仕様や Issue との食い違い・テスト不足・セキュリティ。**直すべきものだけ**を挙げる（好みや細かい書き方は挙げない）。あわせて、PR にすでに付いている指摘も拾う。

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

5. **最初に取り込めた 1 本だけ: 統合 PR をドラフトで作る。** `merge`（コンフリクトがあれば `resolve`）が終わった時点で、push して、`open-pr.sh` で統合 PR をドラフトで作る。`open-pr.sh` は、PR を作るのと同じ手順の中で進み具合のコメントを 1 件作る（PR が 1 本だけのときも、必ず作る）。`reviewing`・`fixing` を渡すときは `--current` が要る（`open-pr.sh` は PR を作る前に引数を検証し、足りなければ PR を作らずに失敗する）。最初の段階は、作った時点の段階から（続く PR があれば `reviewing`、この PR の直しが残っていれば `fixing`、最後の PR で直しも無ければ `local-checks`）。本文は手順 3 の項目のうち、分かっている分だけ書き、最後に完成させる。

   ```bash
   git push origin HEAD:refs/heads/<branch>
   body_md="$(mktemp "${TMPDIR:-/tmp}/merge-sweep-body.XXXXXX")"   # 実行ごとの一時ファイル。共有の固定名にしない
   printf '%s\n' "<本文>" > "$body_md"
   integration_pr="$(<scripts>/open-pr.sh <owner>/<repo> <base> <branch> "merge-sweep: #<pr1>…" "$body_md" <stage> \
     --included <pr1> [--current <pr>] [--pending …] [--excluded …])"
   rm -f "$body_md"
   ```

   `open-pr.sh` が非 0 で終わったときは、出たメッセージのとおり直す（PR を作れていてコメントだけ書けなかったときは、`progress.sh` を同じ引数で実行し直す。PR をもう一度作らない）。最初の PR が組から外れたときは、まだ作らない（次に取り込めた PR で作る）。以降の PR は、1 本済むごとに通常の push だけ行う。

**進み具合の書き換え。** 統合 PR ができたあとは、各 PR の `review`・`merge`・`resolve`・`fix` に入るたびに、`progress.sh` で段階（`reviewing`・`merging`・`resolving-conflict`・`fixing`。コンフリクトも直しも無いときは飛ばす）と `current_pr`・`included`・`excluded`・`pending` を書き換える（`progress.sh`。抜けても `finish.sh` が最後に止まる段階へ書き換えるが、途中の段階も書く）。

PR ごとのレビュー・コンフリクト・直しは「直しの回数（`--max-fix`）」には**数えない**。数えるのは手順 4 の CI の直しだけ。

### 2. ローカルで CI 相当を通す

段階は `local-checks`（`progress.sh` で進み具合を書き換える）。リポジトリの CI 定義（`.github/workflows` など）を読み、build・lint・test を **1 つずつ** 実行する。落ちたら、まとめのブランチの上で直して `git commit -s`（テストを消す・飛ばす・期待値を消すのは禁止）。直せなければ止める（`判断待ち`）。

ホストが高負荷（`uptime` の 1 分間の load average が `nproc` を超える）ときは、重いコマンドを同時に走らせない。

### 3. push して統合 PR の本文を完成させる

```bash
git push origin HEAD:refs/heads/<branch>
body_md="$(mktemp "${TMPDIR:-/tmp}/merge-sweep-body.XXXXXX")"   # 実行ごとの一時ファイル。共有の固定名にしない
printf '%s\n' "<本文>" > "$body_md"
gh pr edit <integration_pr> -R <owner>/<repo> --title "merge-sweep: #<pr1> #<pr2>…" --body-file "$body_md"
rm -f "$body_md"
```

統合 PR はドラフトのまま（外すのは CI が通って `ready` になったときだけ）。本文に書くのは次だけ。

- 取り込んだ PR の一覧（`Refs #<pr>` の書き方。**`Fixes` / `Closes` / `Resolves` は書かない**。元の PR が紐付けた Issue も、本文には番号を書かない）
- PR ごとの、レビューの指摘と直したところ（直さなかった指摘は理由つき）
- 元のベース（`baseRefName`）が `<base>` と違う PR の番号と元のベース、一緒に入った別の変更
- コンフリクトの解き方（ファイルごとに、どちらの意図をどう残したか）
- 外した PR と理由
- 確かめていないところ

### 4. CI を最後まで待つ

段階は `ci-waiting`（`progress.sh` で進み具合を書き換える）。push した SHA について、PR の CI の**全ジョブが終わる**まで待つ。1 回のコマンドは `sleep 30` を挟んで 5 分以内に収め（ツールの打ち切りを避けるため）、終わっていなければ同じコマンドをもう一度実行する。合計の上限は 60 分。

```bash
gh api "repos/<owner>/<repo>/commits/<sha>/check-runs?per_page=100" --jq '[.check_runs[]|{name,status,conclusion}]'
gh api "repos/<owner>/<repo>/commits/<sha>/status" --jq '{state,total_count}'
```

- 全部 `completed` で `success`・`neutral`・`skipped`（外部のステータスがあれば `success`）なら通った。ただし、最初のチェックを見てから 2 分は、遅れて登録されるワークフローを待ち、そのあいだに増えたチェックも含めて判定する。通ったら `finish.sh <owner>/<repo> <integration_pr> ready --ci success …`（「止まるとき」。段階 `ready`・ドラフト解除・結果のコメントを行う）へ進む（マージしない）
- push で CI が起動しない（3 分待ってもチェックも外部のステータスも 0 件）ときと、上限を過ぎても終わらないときは止める（`判断待ち`）。CI の再実行はしない

落ちたら **`ci_fix`**:

1. すでに `--max-fix` 回直しているなら、**止める**（状態 `判断待ち`、`finish.sh … needs-decision --ci failure --decision '<回数と落ちたジョブ>'`）
2. `progress.sh` で段階を `ci-fixing` にして、失敗のログを読む（`gh run list --commit <sha> --json databaseId,name,conclusion` → `gh run view <id> --log-failed`）
3. まとめのブランチの上で直し（元の PR のブランチは変えない）、手順 2 と同じローカルの確認を通して `git commit -s` → `git push origin HEAD:refs/heads/<branch>`（通常の push。force しない）
4. 直しの回数（`ci_fix_count`）を 1 増やし、`progress.sh` で段階を `ci-waiting` に戻して、もう一度この手順の待ちに戻る

CI の落ち方が、利用者の操作が要るもの（シークレット・権限・課金）なら、直そうとせず止める。

### 5. 片付け

CI が通って「止まるとき」を終えたら、まとめの worktree を `git worktree remove <wt>` で外す（ブランチは消さない）。止めた（`needs-decision`・`failed`）ときは、原因を調べられるよう worktree を**消さず**、最終報告にパスを書く。

## 最終報告

最初の欄を状態にする（機械で読まれる）。`判断待ち` と `失敗` のときは、「結果」の先頭に `理由: …` を書く。

```
## 要点
- 状態: 完了 | 判断待ち | 失敗
- やったこと: <段階ごとに 1 行>
- 結果: 統合 PR の番号と URL（無ければ「なし」）、branch、head のフル SHA、CI の各ジョブの結果、使った直しの回数 <n>/<max-fix>
- 悠太さんに聞きたいこと: <止めた理由・選べる案（おすすめ付き）／なし>
- 次の一手: <…>

## PR ごと
| PR | head | 元のベース | レビューの指摘 | 直したところ | コンフリクト | 取り込み／外した理由 |
|----|------|-----------|---------------|------------|------------|-------------------|

## マージ後に閉じる候補
取り込んだ元の PR: #<pr1> #<pr2>…（統合 PR のマージ後に、呼び出し元（Base）が元の PR を閉じる。このスキルは close しない）

## 結果 JSON
（`finish.sh` の標準出力の最後の 1 行を、コードブロック 1 つで入れる。最終報告のコメントと同じ JSON。統合 PR が無いときも `status` を `no-pr` か `failed` にして入れる）
```

状態は「統合 PR のコメント」の `status` の表のとおり（`ready` → `完了`、`needs-decision` と `no-pr` → `判断待ち`、`failed` → `失敗`）。
