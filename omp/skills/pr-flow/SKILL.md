---
name: pr-flow
description: PR を 1 本だけ、レビュー → （選んだときだけ）直し・コメント投稿・マージまで進めるとき。
argument-hint: "<PR> [--fix] [--post-comments] [--merge] [--head <SHA>]"
user-invocable: true
---

# pr-flow

PR **1 本**を、**状態の確認 → レビュー → 直し → 結果を書く → マージ**の順に進める。Nefos Base の単発 PR フロー（nefos-base の `internal/service/requests/prflow.go`）が swarm-console の `dispatch_task` で**無人**で流す。質問はしない（答える人がいない）。迷う点は「止まる」で扱い、最終報告で聞く。

選んだものだけを行う。**安全側が既定**で、旗が無ければ、コードを直さない・GitHub へ何も書かない・マージしない。複数の PR をまとめるのは `merge-sweep`・`pr-batch`、マージだけなら `merge-closeout`。

## 使い方

```
/pr-flow <PR> [--fix] [--post-comments] [--merge] [--head <SHA>]
```

| 引数 | 意味 | 旗が無いとき（既定） |
|------|------|------|
| `<PR>` | 対象の PR 番号（必須・1 つだけ。`#` は省略可） | — |
| `--fix` | 指摘があれば、コードを直し、テストを確かめて、PR のブランチへ push するところまで行う。ベースが遅れている／コンフリクトしているときは、最新の `origin/<base>` を `git merge --signoff` で取り込んでから push する（機械的に解ける範囲だけ。解けなければ止める。手順 3 の B） | レビュー結果を出すだけ。コードを直さない・ベースを取り込まない・コミットしない・push しない |
| `--post-comments` | レビュー結果を GitHub の PR にコメントとして 1 件投稿してよい | アプリの中（最終報告・報告ファイル）だけ。GitHub にコメント・レビュー・返信・resolve をしない |
| `--merge` | レビュー OK・CI 通過・コンフリクトなしのとき、通常のマージコミットでマージまで行ってよい。PR がドラフトなら、指摘が残らず CI が全部通ったところでドラフトを解除する（手順 5） | マージの手前で止める（ドラフトも解除しない） |
| `--head <SHA>` | マージしてよい head（40 桁。`--head=<SHA>` も可。`merge-closeout` の `--head` と同じ形） | — |

- 旗は値を取らない（`--head` だけが値を取る）。順序は問わない。
- **`--merge` があっても、40 桁の `--head` が無ければマージしない。** マージの手前で止め、理由（head SHA が渡されていない）を最終報告に書く。`--head` が PR の `headRefOid` と違うときもマージしない（push で head が変わったときも同じ。判定は push 後の head ではなく、渡された SHA との一致）
- `--head` は、`--merge` が無ければ使わない（読むだけ）
- 途中で止まった依頼を同じ引数で呼び直したときは、「再開」の節のとおり、終わっていない工程から続ける

例:

```
/pr-flow 83
/pr-flow #83 --fix --post-comments
/pr-flow 83 --merge --head 54e4a6d0123456789abcdef0123456789abcdef0
```

引数が読めない（PR 番号が無い・2 つ以上・番号でない、未知の引数、`--head` が 40 桁でない・値が無い・重複）ときは、**何もせず**、理由を添えて状態 `失敗` で返す（聞き返さない。答える人がいない）。

### 旗のあとの条件の行

旗のあとに、条件の行が続くことがある（対象 PR・モード・出し先・マージ範囲の説明。1 行 1 条件）。**旗が選択の正**で、条件の行はそれを確かめるために読む。

- 条件の行が、旗より**多くを許す**（旗が無いのに、直してよい・投稿してよい・マージしてよいと書いてある）ときは、旗に従う（許さない）
- 条件の行が、旗より**厳しい**（旗があるのに、直さない・投稿しない・マージしないと書いてある）ときは、条件の行に従う（その操作をしない）
- どちらも、食い違いを最終報告の「指示から外れた点」に書く
- 条件の行が書いている対象 PR の番号が `<PR>` と違うときは、何もせず状態 `失敗`（どちらの PR か決められない）
- 条件の行が無いとき（手で呼んだとき）は、旗だけで決める

条件の行の例（Nefos Base が付ける文面。文言は変わりうるので、意味で読む）:

| 軸 | 禁じている行（旗より厳しい） | 許している行 |
|----|------|------|
| `--fix` | 「レビュー結果を最終報告に書くだけ。コードを直さない・コミット・push をしない」 | 「指摘があればコードを直し、テストで確かめて、この PR のブランチへ push してよい」 |
| `--post-comments` | 「レビュー結果は最終報告にだけ書く。GitHub の PR にコメント・レビュー・返信・resolve をしない」 | 「レビュー結果と修正依頼を GitHub の PR にコメントとして投稿してよい」 |
| `--merge` | 「PR をマージしない。手前で止める」 | 「レビュー OK・CI 通過・コンフリクトなしのときだけ `gh pr merge <PR> --merge` でマージしてよい」 |

条件の行にある「マージしてよい」は、**`--head` の一致を確かめる前提を外さない**。このスキルは、マージを `scripts/merge-pr.sh`（`--match-head-commit` 付き）でしか行わない。マージやドラフト解除を禁じる行があれば、ドラフトも解除しない。

## 再開

同じ引数で呼び直したとき（呼び出し側の再試行・中断のあとの呼び直し）は、`--head` が前回の自分の push より古いことがある。**前回の結果や、会話に残っている値は使わない**。毎回、PR の head・ドラフト・チェックを取り直し（手順 1）、終わっていない工程から続ける。

手順 1 の `scripts/resume.sh check` の結果で決める。pr-flow は push の前に記録を残すので（`scripts/resume.sh push`。リポジトリの git の共通ディレクトリ）、push の直後に中断しても、自分の push だと分かる。

| 結果 | 意味 | 続け方 |
|------|------|------|
| `RESUME=approved` | head は渡された `--head` のまま | 通常どおり |
| `RESUME=own-push` | head が動いたのは、pr-flow 自身の push だけ | push は済んでいる。いまの head の CI が未了なら手順 3 の C の 3 で待ち（失敗は `fix` のときに直す）、いまの head をレビューして、ドラフト解除と結果まで進める。`--head` と違うので**マージはしない** |
| `RESUME=none` | `--merge` か `--head` が無く、head は自分の push でない | 通常どおり |
| 終了コード 10（`STOP`） | 想定外の更新（`--head` にも自分の push にも当たらない head、または解除したドラフトが戻されている） | **レビュー・直し・push・コメント・ドラフト解除・マージのどれもしない**。`STOP` の行と差分（コミット・変更ファイル）を最終報告に書き、状態 `判断待ち`。「聞きたいこと」は、head の更新なら、差分を確かめていまの head を `--head` に渡し直すかを聞く。戻されたドラフトなら（`--head` を渡し直しても止まる）、GitHub でドラフトを解除してから呼び直してよいかを聞く |

記録が無い（別の clone で呼び直した、など）ときは、`--head` と違う head はすべて想定外になる。

## 前提条件

- `gh` CLI（認証済み）、`jq`、`git`
- 作業フォルダが、その PR のリポジトリの git リポジトリ（`origin` へ push できる）

## 守ること

- **対象は `<PR>` の 1 本だけ。** ほかの PR・Issue には何もしない。本体の checkout と、PR のブランチ以外のブランチは動かさない（作業は別の worktree）
- コミットは `git commit -s`（`<type>: <日本語の説明>`）。push は `git push origin HEAD:refs/heads/<PR のブランチ名>`（`headRefName`）
- force push・rebase・amend・squash・reset をしない。`--no-verify` を付けない。`core.hooksPath` を上書きしない。フックが落ちたら迂回せず、原因を直す（直せなければ止める）
- ベースの取り込みは、`git fetch` のあとの `git merge --signoff --no-ff origin/<baseRefName>` だけ（ブランチの履歴を書き換えない）。機械的に解ける範囲を超えるコンフリクトは、推測で解消せず止める（手順 3 の B の表）
- コミットメッセージに閉じキーワード（`close`・`fix`・`resolve` の活用＋`#N`）を書かない。Issue は `Refs #N` で参照する
- **テストを消したり飛ばしたりして通さない。** テストの skip・無効化・期待値を消すこともしない。それしか手が無ければ止め、状態 `判断待ち`、理由を「テストを消す・飛ばすしか無い」にする
- **シークレット・権限・課金など、利用者の操作が要るときは止め**、状態 `判断待ち`、理由の先頭を「利用者の操作が要る：」にする
- シークレットをコード・ログ・PR・コメント・報告に書かない
- Issue を close しない。タグ・Release を作らない。ブランチは消さない（リモートは特に。消すのは自分で作ったローカルのブランチだけ）
- CI・ジョブの再実行をしない。落ちたら直すか、止めて報告する
- マージは `scripts/merge-pr.sh` だけ（中で `gh pr merge <PR> --merge --match-head-commit <SHA>`）。`--squash`・`--rebase`・`--auto`・`--admin` は使わない

## 手順

### 0. 引数を読む（何も変えない）

このスキルのフォルダの `scripts/` を使う。

```bash
scripts/parse-args.sh <<'ARGS'
<引数の 1 行目>
ARGS
# PR=83 / FIX=1 / POST_COMMENTS=0 / MERGE=1 / HEAD=<40 桁か空> / MERGE_STOP=no-head か空
```

終了コードが 0 以外なら、何もせず状態 `失敗`（標準エラーの理由を書く）。続いて条件の行を読み、「旗のあとの条件の行」のとおり、**実効のモード**（`fix`・`post`・`merge`）を決める。`MERGE_STOP=no-head` のときは `merge` を切り、理由を控える。食い違いも控える。

### 1. 状態を確かめる（何も変えない）

```bash
gh pr view <PR> --json number,url,title,body,state,isDraft,isCrossRepository,baseRefName,headRefName,headRefOid,mergeable,mergeStateStatus,reviewDecision,statusCheckRollup,closingIssuesReferences
gh pr checks <PR>
gh pr checks <PR> --required   # 必須チェック（無ければ、無いと出る）
scripts/resume.sh check <PR> <--head の SHA>   # --merge か --head が無ければ、SHA を付けない
```

- `state` が `OPEN` でない（クローズ済み・マージ済み）なら、何もせず状態 `失敗`。ただし `--merge` があり、`MERGED` で `headRefOid` が `--head` と同じなら、マージは済んでいる（再開）。何もせず、`mergeCommit` の SHA を読んで状態 `完了`
- `resume.sh check` の結果は「再開」の節に従う。終了コード 10 ならここで止める（手順 6 へ）。0・10 以外なら、状態 `失敗`（標準エラーの理由を書く）
- `headRefOid` を **レビュー対象の head** として控える（この SHA を読む。途中で PR が進んでも、レビューはこの SHA）。`RESUME=own-push` で `--head` と違えば、`merge` のうちマージだけを切り、理由（渡された SHA といまの head）を控える（ドラフト解除は残る）
- ドラフト・コンフリクト（`mergeable` が `CONFLICTING`）・ベースの遅れ（`mergeStateStatus` が `BEHIND`）・CI の失敗や未了は、レビュー結果の「マージ条件」の欄に書く。`mergeable` が `UNKNOWN` のときは、`sleep` を挟んで数回読み直す
- コンフリクトまたはベースの遅れがあるときは、**取り込みが要る**と控える。実際に取り込むのは、実効のモードが `fix` のときだけ（手順 3 の B）。`fix` でなければ取り込まず、最終報告の「次の一手」に「`--fix` を付けて呼び直せば、最新のベースを取り込む」と書く。それ以外のブランチの遅れ（`mergeStateStatus` が `CLEAN`・`UNSTABLE`・`HAS_HOOKS` など）は、取り込まない（不要なマージコミットを増やさない）
- `isCrossRepository` が true（fork の PR）なら、`fix` を切る（push できない）。理由を控える

### 2. レビュー

作業フォルダの checkout は動かさず、**別の worktree**で読む。

```bash
main_repo="$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")"
# refspec は明示する（remote の既定の fetch 設定に頼らない。`+` は force-push された head も受けるため）
git fetch origin "+refs/heads/<baseRefName>:refs/remotes/origin/<baseRefName>" "+refs/pull/<PR>/head:refs/remotes/origin/pull/<PR>/head"
git cat-file -e "<レビュー対象の head>^{commit}"   # 無ければ、同じリポジトリの PR は `git fetch origin "+refs/heads/<headRefName>:refs/remotes/origin/<headRefName>"` も実行し、もう一度確かめる。それでも無ければ状態 `失敗`
wt="${main_repo}-pr-flow-<PR>-$(date -u +%Y%m%d-%H%M%S)"
# fix のとき: ローカルのブランチを作る（PR のブランチそのものは触らない）
git worktree add -b "pr-flow/<PR>-$(date -u +%Y%m%d-%H%M%S)" "$wt" <レビュー対象の head>
# fix でないとき
git worktree add --detach "$wt" <レビュー対象の head>
```

PR の差分（`git diff origin/<base>...<レビュー対象の head>`）を、PR の本文・紐付いた Issue・仕様書と照らして読む。見るのは、バグ・仕様や Issue との食い違い・テスト不足（テストを消す・skip する差分を含む）・セキュリティ。**直すべきものだけ**を挙げる（好みや細かい書き方は挙げない）。あわせて、PR にすでに付いている指摘も拾う。

- 未解決のレビューのスレッド（`isResolved` が false）
- 変更を求めているレビュー（レビュアーごとの最新が `CHANGES_REQUESTED`）
- bot の指摘（bot が付けたレビューコメント・PR のコメントのうち、コードの不具合や修正の提案として読めるもの。CI の要約・プレビューの URL・進み具合のコメントは除く）

```bash
gh api graphql -F owner=<owner> -F repo=<repo> -F pr=<PR> -f query='query($owner:String!,$repo:String!,$pr:Int!){repository(owner:$owner,name:$repo){pullRequest(number:$pr){
  reviewThreads(first:100){pageInfo{hasNextPage endCursor} nodes{isResolved isOutdated path line comments(first:20){nodes{author{login __typename} body url}}}}
  latestReviews(first:50){nodes{author{login __typename} state body}}
  comments(first:100){pageInfo{hasNextPage endCursor} nodes{author{login __typename} body url}}}}}'
```

`hasNextPage` が true なら、`endCursor` を `after` に渡して続きを取る。既存の指摘は、いまの差分でもまだ当たるものだけを拾う。

**判定**を決める（レビューした head について）:

| 判定 | とき |
|------|------|
| レビュー OK | 直すべき指摘が 0 件（自分の指摘も、既存の指摘も） |
| 指摘あり | 1 件以上ある |

指摘には、場所（`path:line`）・内容・出どころ（自分／既存のスレッドなど）を付ける。

### 3. 直す・最新のベースを取り込む（実効のモードが `fix` で、指摘あり・取り込みが要る・`RESUME=own-push` の head の CI が失敗、のどれかのときだけ）

手順 2 の worktree（ローカルのブランチ）の上で行う。A（指摘を直す）と B（最新のベースを取り込む）は、それぞれ必要なときだけ行い、**A → B → C の順で、push は C で 1 回だけ**する（取り込んだ結果にテストと CI を通すため）。

#### A. 指摘を直す（指摘ありのときだけ）

挙げた指摘を直す。直せないものは理由を添えて残す（判定は「指摘あり」のまま）。

1. 直したら、リポジトリの CI 定義（`.github/workflows` など）を読み、同じコマンド（build・lint・test）を **1 つずつ**ローカルで実行する。落ちたら直す（テストを消す・飛ばす・期待値を消すのは禁止）。直せなければ止める（`判断待ち`）。ホストが高負荷（`uptime` の 1 分間の load average が `nproc` を超える）ときは、重いコマンドを同時に走らせない
2. `git commit -s -m "fix: <説明>"`（指摘ごと、またはまとめて）。直した差分を、自分で読み直す

#### B. 最新のベースを取り込む（手順 1 で取り込みが要ると控えたときだけ）

ベースが遅れている／コンフリクトしているときは、止まらずに最新の `origin/<baseRefName>` を取り込んで続ける。機械的に解ける範囲は自動で進め、仕様判断・設計判断が要るものだけを止める。

1. ベースを取りなおす（refspec は明示する。取れなければ握りつぶさず止める：`判断待ち`、理由に標準エラー）

   ```bash
   git fetch origin "+refs/heads/<baseRefName>:refs/remotes/origin/<baseRefName>"
   ```
2. 取り込む（ブランチの履歴は書き換えない。コミットは `-s`、メッセージの形は `<type>: <日本語の説明>`）

   ```bash
   git merge --signoff --no-ff -m "update: origin/<baseRefName> を取り込む" origin/<baseRefName>
   ```
3. コンフリクトが無ければ、そのまま 5 へ。コンフリクトがあれば、下の表で**ファイルごとに**判定する。1 つでも「止まる」に当たれば、全体を止める
4. 「機械的に解ける」ものだけを、両側の意図を残して解消する。解消したら、マーカーが残っていないことを確かめ（`git grep -nE '^(<{7}|={7}|>{7})'`）、`git add` して `git commit -s -m "update: origin/<baseRefName> を取り込む"`
5. 取り込んだあとも、A の 1 と同じローカルのテストを **1 つずつ**実行する（落ちたら直す。テストを消す・飛ばす・期待値を消すのは禁止。直せなければ止める：`判断待ち`）

| 区分 | とき | 扱い |
|------|------|------|
| 機械的に解ける | 競合の無いマージ（fast-forward・ベースの変更が PR と重ならない単純なマージ）／隣り合う行や同じ一覧（CHANGELOG・README の表・import・設定の並び）への、両側の追記で、両方をそのまま残せる／空白・改行・整形だけの差／同じ変更が両側に入っている | 解消して続行する |
| 止まる（仕様判断・設計判断が要る） | 同じ行・同じ関数・同じ設定値を、両側が違う意味で変えている／片方を捨てないと成り立たない／仕様・API・スキーマ・マイグレーション・公開インターフェースの意図がぶつかり、どちらが正かを Issue・仕様書・PR 本文から決められない／解消にテストの期待値を変える・消す・飛ばすしか無い／ロックファイルや生成コードの再生成に、ツールや利用者の操作が要る／取り込んだあとのビルド・テストが落ち、原因が両側の変更の意味の衝突にある／解消した結果に自信が持てない | 推測で解消しない。取り込みを取り消し（マージが未コミットなら `git merge --abort`。コミット済みなら、そのローカルのブランチを push せず残す）、A の直しも含めて何も push せず（ローカルのコミットは worktree に残す）、状態 `判断待ち`。worktree は残し、パスを最終報告に書く。「聞きたいこと」に、競合したファイル・両側の意図（ベースのコミットと PR のコミット）・選べる案（おすすめ付き）を書く |

#### C. 確かめて push する（A か B でコミットが増え、B で止まっていないときだけ）

`RESUME=own-push` の head の CI が失敗していて、指摘も取り込みも無いときは、下の 3 の「落ちたら」（失敗のログを読む → 直す → A の 1 の確認と 2 のコミット → 1 の push → 3 の待ち）から入る。直しの回数の上限も 3 と同じ。

1. push は、作業の worktree を cwd にして、このスキルのフォルダの `scripts/resume.sh push` を使う（`git push` を直接打たない。再開に使う記録が残らない）。PR のブランチがレビュー対象の head のままか確かめ、記録してから、`git push origin HEAD:refs/heads/<headRefName>`（通常の push）をする

   ```bash
   scripts/resume.sh push <PR> <headRefName> <push 前の PR の head>   # 最初はレビュー対象の head、2 回目からは前回の push 後の head
   ```

   `STOP`（ブランチが動いている・push が拒否された）なら、force せず止める（`判断待ち`）。ブランチが動いていたときは、`scripts/resume.sh check <PR> <push 前の PR の head>` の出力（差分）も最終報告に書く
2. push したら、**push 後の head**（出力の `PUSHED: head=`）を控える。ここから、PR の head は渡された `--head` と変わる（マージの判定には使わない。下の手順 5）
3. push した SHA について、PR の CI の**全ジョブが終わる**まで待つ。1 回のコマンドは `sleep 30` を挟んで 5 分以内に収め、終わっていなければもう一度実行する。合計の上限は 60 分。最初のチェックを見てから 2 分は、遅れて登録されるワークフローを待つ

   ```bash
   gh api "repos/<owner>/<repo>/commits/<sha>/check-runs?per_page=100" --jq '[.check_runs[]|{name,status,conclusion}]'
   gh api "repos/<owner>/<repo>/commits/<sha>/status" --jq '{state,total_count}'
   ```

   全部 `completed` で `success`・`neutral`・`skipped`（外部のステータスがあれば `success`）なら通った。落ちたら、失敗のログ（`gh run list --commit <sha> --json databaseId,name,conclusion` → `gh run view <id> --log-failed`）を読み、直して、同じ確認を通してから通常の push をする。直しは**最大 3 回**で、超えたら止める（`判断待ち`）。3 分待ってもチェックが 0 件のとき（手順 1 で、そのリポジトリに CI のワークフローが無いと分かっているなら待たず、通ったものとして進める）、上限を過ぎても終わらないときも止める。CI の再実行はしない。利用者の操作が要る落ち方（シークレット・権限・課金）は直さず止める

`fix` でないとき、または指摘も取り込みも `RESUME=own-push` の head の CI の失敗も無いときは、この手順を飛ばす（コミットも push もしない）。

### 4. 結果を書く

出し先は実効のモードに従う。

- **`post` が切れている（既定）**: GitHub に何も書かない。`gh pr comment`・`gh pr review`・スレッドへの返信・resolve・書き込みの `gh api`（POST・PATCH・PUT・DELETE。`gh api graphql` の読み取りの問い合わせは除く）をしない。結果は最終報告（と、呼び出し側が報告ファイルを指定していればそこ）にだけ書く
- **`post` が入っている**: PR にコメントを **1 件だけ**投稿する。レビュー・スレッドへの返信・resolve はしない

  ```bash
  gh pr comment <PR> --body-file <コメントのファイル>
  ```

  本文の 1 行目は `<!-- pr-flow head=<投稿する時点の PR の head> -->`（push した回は `PUSHED:` の head、していなければレビューした head）にする。手順 2 で読んだコメントに、同じ 1 行目のものがあれば、投稿済みなので投稿しない（再開で 2 件にしない）。

  本文は、判定・レビューした head（フル SHA）・指摘の一覧（場所と内容）・直したもの・取り込んだもの（`fix` のとき。push 後の head）・CI の結果。マージの結果（した・しない）は、投稿の時点では決まっていないので書かず、最終報告にだけ書く。マージの手前で止まる見込みかを書くときは、`scripts/merge-pr.sh --check <PR> <SHA>`（読むだけ）の結果を使う（`--check` は 40 桁の head SHA が無いと使えない。`--head` が無いときは `--check` を呼ばず、「head SHA が渡されていない」と書く）。シークレットが入っていないか読み直してから投稿する。投稿は、手順 3 のあと（直したものが決まってから）に 1 回だけ

### 5. ドラフト解除とマージ（実効のモードが `merge` のときだけ）

#### ドラフト解除（PR がドラフトのときだけ）

**解除する head** は、レビューした head（この回で push したときは、最後の `PUSHED:` の head）。`gh pr view` で読み直した `headRefOid` は渡さない（実行中にほかの人が push した head を解除しないため）。

指摘が残っていない（0 件、または全部直して push した）・コンフリクトが無い・解除する head の CI が全部通った、の 3 つがそろったら解除する。直しを push した回や `RESUME=own-push` でも解除する（マージはしない）。そろわなければ解除しない（理由を控える）。CI が未了なら、解除する head について、手順 3 の C の 3 と同じ見方で最大 30 分待つ。

```bash
scripts/merge-pr.sh --ready <PR> <解除する head>   # 条件を確かめて gh pr ready。READY: なら解除できた
```

`STOP` なら解除もマージもせず、理由を最終報告に書く（`判断待ち`）。理由が head の不一致（実行中に PR が動いた）なら、`scripts/resume.sh check <PR> <解除する head>` の出力（差分）も書く。

このとき解除した（`READY:` の末尾が `already` でない）なら、解除で起動するワークフローがある。`sleep 120` のあと、解除した head の全ジョブが終わるまで、手順 3 の C の 3 と同じ見方で最大 30 分待つ（ここではマージしない）。失敗したら、または終わらなければ、マージせず `判断待ち`。通ったら、下の「マージ」へ進む。

#### マージ

次を**全部**満たすときだけ、マージする。1 つでも満たさなければ、マージしない（理由を控えて手順 6 へ）。

- 判定が「レビュー OK」で、直しやベースの取り込みの push をしていない（push していれば、head が `--head` と変わるのでマージしない。直したもの・取り込んだ結果は、人が見直してから、push 後の head を `--head` に渡して別に頼む。最終報告の「次の一手」にその head を書く）
- `--head` の 40 桁の SHA が渡され、PR の `headRefOid` と一致する（手順 3 の push 後の head ではなく、**渡された SHA との一致**）
- CI の全チェックが成功し、コンフリクトが無く、ドラフトでない（`merge-pr.sh` が確かめる。CI が未了だけが理由なら、下の「CI の完了を待つ」）
- マージで GitHub に自動で閉じられる Issue が無い：`baseRefName` がデフォルトブランチ（`gh repo view --json defaultBranchRef --jq .defaultBranchRef.name`）と同じなら、`closingIssuesReferences`（手順 1）の Issue は、マージするとその Issue が閉じてしまう。`closingIssuesReferences` には状態が無いので、紐付いた Issue を **1 件ずつ** `gh issue view <number> --json state --jq .state` で確かめる（別のリポジトリの Issue は `-R <owner>/<repo>` を付ける）。`OPEN` のものが 1 件でもあれば、マージせず、その番号を報告して止める（このスキルは Issue を close しない。マージは `merge-closeout` で `--close` を決めて行う）。状態が読めない Issue があるときも、マージしない（`判断待ち`。読めなかった番号と理由を報告）。すべて `CLOSED` なら、この条件は満たす

#### CI の完了を待つ（直しの push をしておらず、上のほかの条件を満たし、CI の未了だけが理由で止まるときだけ）

入るかどうかは、`merge-pr.sh` を呼ぶ**前**に、手順 1 の `gh pr view`（`statusCheckRollup`）で決める。未了のチェックが 1 件以上あり（CheckRun が `COMPLETED` でない、または外部のステータスが `PENDING`・`EXPECTED`）、失敗が 0 件なら待つ。`merge-pr.sh` の `STOP` の文面では決めない（CI が実行中のとき `mergeStateStatus` は `BLOCKED`・`UNSTABLE` になりうるので、`merge-pr.sh` は CI の文面でなく「マージできる状態でない」と止めるため）。

`--head` の SHA について、CI の全ジョブが終わるまで**最大 30 分**待つ。1 回のコマンドは `sleep 30` を挟んで 5 分以内に収め、終わっていなければもう一度実行する。見るもの・「通った」の基準は手順 3 の C の 3 と同じ（CI の再実行はしない）。

```bash
gh api "repos/<owner>/<repo>/commits/<--head の SHA>/check-runs?per_page=100" --jq '[.check_runs[]|{name,status,conclusion}]'
gh api "repos/<owner>/<repo>/commits/<--head の SHA>/status" --jq '{state,total_count}'
```

- 待ちの途中でチェックが 1 件でも失敗したら、待たずに止める（マージしない）
- 30 分たっても終わらないときは、マージしない。`判断待ち`、理由は「CI が 30 分待っても終わらない」
- 終わったら、手順 1 の `gh pr view` をもう一度行い、**待つ前と同じ条件を全部確かめ直す**：`state` が `OPEN`・ドラフトでない・`headRefOid` が `--head` と一致・コンフリクト（`mergeable` が `CONFLICTING`）が無い・CI の全チェックが成功。1 つでも違えばマージしない。待ってもマージ条件はゆるめない（最後は `merge-pr.sh` が同じ条件をもう一度確かめる）

```bash
scripts/merge-pr.sh <PR> <--head の SHA>
```

終了コードと出力は次のとおり。`merge-pr.sh --check <PR> <SHA>` は、マージせず条件だけ確かめる（**40 桁の head SHA が無いと使えない**。SHA が無いと終了コード 2 で、条件の確認もできない）。

| 終了コード | 出力 | マージ | 扱い |
|------|------|------|------|
| 0 | `MERGED: PR #<n> merge=<マージコミット> parents=<親 1>,<親 2>`（読めないときは `merge=unknown parents=unknown`） | した | マージ SHA と親を最終報告に書く |
| 10 | `STOP: <理由>` | していない（条件を満たさない） | 理由を最終報告に書く。`判断待ち`（CI の未了だけが理由なら、`merge-pr.sh` の前に上の「CI の完了を待つ」を済ませているはずなので、待ちのあとの状態を確かめ直して報告する） |
| 11 | `STOP: <理由>` | していない（`gh pr merge` が失敗した、またはマージ後も OPEN のまま。読み直して確かめた） | 理由を最終報告に書く。`判断待ち` |
| 12 | `STOP: マージされたか確認できない（…）` | **不明** | 下の読み直しをする。`MERGED` ならマージした（`完了`）、`OPEN`・`CLOSED` ならマージしていない、それでも読めなければ `判断待ち`（「マージされたか確認できない」と書き、「マージしていない」とは書かない） |
| 1 | （標準エラーのみ） | していない（マージの前に `gh pr view` が読めなかった） | 標準エラーの理由を最終報告に書く。`判断待ち` |
| 2 | （標準エラーのみ） | していない（引数が不正：PR 番号が数字でない、SHA が 40 桁の小文字の 16 進でない、など） | 標準エラーの理由を最終報告に書く。`判断待ち`（`--head` は手順 0 で 40 桁と確かめているので、起きるのはこのスキルの呼び方の誤り） |

**マージ操作のあとに状態が読めなかったとき**（終了コード 12、または終了コードが上の表に無い・スクリプトが途中で終わったとき）は、「マージしていない」と決めつけない。`gh pr view <PR> --json state,mergeCommit` で `state` と `mergeCommit` を読み直す（数回、`sleep` を挟む）。

- `MERGED` → マージした。`mergeCommit` の SHA を控える（親は `gh api repos/<owner>/<repo>/commits/<sha> --jq '[.parents[].sha]|join(",")'`）。読めなければ SHA は「不明」と書く
- `OPEN`・`CLOSED` → マージしていない
- それでも読めない → `判断待ち`。「マージされたか確認できない」と報告する（`マージしていない` とは書かない）。次の一手に、人が `gh pr view <PR> --json state,mergeCommit` で確かめることを書く

`STOP` の理由は最終報告にそのまま書く。理由が head の不一致（実行中に PR が動いた）なら、`scripts/resume.sh check <PR> <--head の SHA>` の出力（差分）も書く。マージしても、このスキルは Issue の close・base の CI の見届け・リリースをしない（PR 本文の `Closes #N` などの紐付き Issue が、マージで GitHub に自動で閉じられるときは、その番号を最終報告に書く。必要なら `merge-closeout`）。

### 6. 片付け

手順 2 の worktree を `git worktree remove <wt>` で外す（自分で作ったローカルのブランチは残してよい。リモートは消さない）。止めたとき（`判断待ち`・`失敗`）で原因を調べたいときは、worktree を消さず、最終報告にパスを書く。自分で始めたバックグラウンドのジョブがあれば、すべて終わらせてから報告する。

## 最終報告

Nefos Base は最終報告の `## 要点` を読む。最初の欄を状態にする（機械で読まれる）。`判断待ち` と `失敗` のときは、「結果」の先頭に `理由: …` を書く（利用者の操作が要るときは「利用者の操作が要る：」で始める。テストを消す・飛ばすしか無いときは「テストを消す・飛ばすしか無い」）。呼び出し側が報告ファイルを指定していれば、同じ内容をそこにも書く。

```
## 要点
- 状態: 完了 | 判断待ち | 失敗
- やったこと: <手順ごとに 1 行（レビュー・直し・ベースの取り込み・コメント投稿・マージのうち、行ったもの）>
- 結果: PR #<番号>（<URL>）、判定、head（レビューした SHA。直したときは push 後の head も。フル SHA）、CI の各ジョブの結果、ドラフトを解除したか、マージしたときはマージ SHA と親、マージしなかったときはその理由（想定外の更新は、`STOP` の行と差分）
- 悠太さんに聞きたいこと: <止めた理由・選べる案（おすすめ付き）／なし>
- 次の一手: <…>

## 対象とモード
| 項目 | 値 |
|------|----|
| 対象 PR | #<番号> <タイトル>（ベース <base>、ブランチ <headRefName>） |
| 渡された旗 | <--fix・--post-comments・--merge のうち渡されたもの／なし> と `--head <SHA>`／なし |
| 選ばれたモード | 直し: する／しない、出し先: GitHub に投稿／アプリ内のみ、マージ: マージまで／手前で止める |

## 判定
レビュー OK | 指摘あり（レビューした head: <40 桁>）

## レビュー結果
| # | 場所 | 内容 | 出どころ | 扱い |
|---|------|------|---------|------|
（指摘が無ければ「指摘なし」。扱いは「直した」「残した（理由）」。マージ条件（ドラフト・コンフリクト・ベースの遅れ・CI）もここに書く）

<指摘データ（下の「指摘データ」の節の形。指摘が 0 件でも必ず書く）>

## 直したもの・取り込んだもの
<コミットと内容、ローカルのテストの結果、push 後の head（フル SHA）、push 後の CI の各ジョブの結果。最新のベースを取り込んだときは、取り込んだ `origin/<base>` の SHA・競合の有無・競合を解消したときは、ファイルごとに「機械的に解ける」と判断した理由。止めたときは、競合したファイルと両側の意図。直さず取り込まなかったときは「なし（理由: …）」>

## コメント投稿
投稿した（<コメントの URL>）／ しなかった（`--post-comments` なし、または条件の行が禁じた）

## マージ
マージした（マージ SHA <…>、親 <…>,<…>、渡された head と一致）／ しなかった（理由: `--merge` なし／head SHA が渡されていない／head が一致しない／レビューが指摘あり／CI（未了のまま 30 分待ち切れなかった、を含む）／コンフリクト／push で head が変わった／自動で閉じられる OPEN の Issue がある、など）／ マージされたか確認できない（マージ操作のあとに state が読めなかった。「しなかった」とは書かない）

## 指示から外れた点・未確認の点
<旗と条件の行の食い違い、条件の行にあった対象 PR の違い、安全側に倒した操作／ローカルで再現できず確かめていないところ。無ければ「なし」>
```

### 指摘データ

Nefos Base は、レビューの指摘を 1 件ずつ振り分けるために、最終報告の中の指摘データを読む。レビュー（手順 2）をした回の最終報告には、指摘が 0 件でも必ず 1 つ書く。形は次のとおりで、マーカーの文字・JSON のキーと値は変えない。

````markdown
<!-- nefos-base:review-findings -->
```json
{"version": 1, "pr": 83, "head": "<レビューした head の 40 桁の SHA>", "findings": [{"path": "internal/x.go", "line": 12, "title": "<指摘の 1 行の要約>", "detail": "<指摘の内容と根拠>", "source": "self", "preexisting": false, "blocks_pr": false, "fixed": false}]}
```
````

- `findings` は配列（指摘が無ければ `[]`）。「レビュー結果」の表と同じ指摘を 1 件ずつ書く。表に載せない指摘（直すほどでないもの）は書かない
- ドラフト・ベースの遅れ・CI の未了は `findings` に入れない。CI の失敗とコンフリクトは、コードの直しが要るものだけを入れる
- `path` はリポジトリからの相対パス（場所が無い指摘は `""`）、`line` は行番号（無ければ `0`）
- `source` は `self`（自分のレビュー）・`thread`（未解決のレビューのスレッド）・`review`（変更を求めるレビュー）・`bot`
- `preexisting` は、ベースのブランチにもともとあった問題なら `true`。`blocks_pr` は、CI の失敗・コンフリクトなど、この PR を止めている問題なら `true`。`fixed` は、この回で直して push したなら `true`
- `title` は必須（空にしない）。シークレットを書かない
- マーカーの文字は、指摘データの直前の 1 回だけ書く。`title`・`detail`・報告のほかの欄には書かない
- `detail` は 300 字までを目安にする（長いと報告が途中で切れて読めなくなる）
- マージした・しなかったに関わらず書く。レビューをせずに終える回（引数が読めない・`STOP` で止まった、など）は書かない

状態は次のとおり。

| 状態 | とき |
|------|------|
| `完了` | 渡された旗の範囲の作業が終わった（レビューを出した。`--fix` なら直して・最新のベースを取り込んで push し、push 後の CI が全部通った。`--merge` なら、マージした）。`--merge` が無くてマージの手前で止まったこと、判定が「指摘あり」でコメントだけで終えたことは、完了 |
| `判断待ち` | 想定外の更新があった／`--merge` が渡されたのにマージしていない（head SHA が無い・一致しない・指摘あり・CI・コンフリクト・条件の行が禁じた、など）／マージされたか確認できない／`--fix` で直し切れなかった／最新のベースを取り込めなかった（仕様判断・設計判断が要るコンフリクト）／push 後の CI が赤のまま／テストを消すしか無い／利用者の操作が要る。理由と選べる案を「聞きたいこと」に書く |
| `失敗` | 引数が読めない、PR が開いていない・読めない、条件の行の対象 PR が違う、`gh` が使えない、など作業そのものができなかった |

## 関連

- 呼び出し側: nefos-base の単発 PR フロー（Issue #50・`internal/service/requests/prflow.go`）
- 複数の PR を 1 本にまとめる: `merge-sweep`、まとめて直接マージする: `pr-batch`、マージとその後の確認: `merge-closeout`
