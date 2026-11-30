---
name: merge-closeout
description: PR のマージ確認、マージコミットでのマージ、指定した Issue だけの close、omp の終了処理を行うとき。
argument-hint: <PR> [--close "#12 #13"] [--head <SHA>] [--yes]
user-invocable: true
---

# merge-closeout

PR を、確認 → 通常のマージコミットでマージ → `--close` で指定された Issue の close → state の確認 → base の CI と自動リリースの見届け → omp の終了処理、の順に片付ける。ほかのボットも使えるように、`omp-pane-report` §12 の流れを独立させたもの。

## 使い方

```
/merge-closeout <PR> [--close "#12 #13"] [--head <SHA>] [--yes]
```

| 引数 | 意味 |
|------|------|
| `<PR>` | PR 番号（必須） |
| `--close "#12 #13"` | マージ後に close する Issue。ここに書いた番号**だけ**を close する。空白・カンマ区切り、`#` は省略可。無ければ Issue を一切 close しない（`gh issue close` を実行しない） |
| `--head <SHA>` | マージしてよい head（40 桁）。渡されたら PR の `headRefOid` と一致を確かめ、`--match-head-commit` 付きでマージする |
| `--yes` | 手順 2 の確認カードを出さずに進める（手順 1 の確認は省かない） |

例:

```
/merge-closeout 83
/merge-closeout 83 --close "#80 #81"
/merge-closeout 83 --head 54e4a6d… --close "#80" --yes
```

引数が読めない（`--close` の値が番号でない、`--head` が 40 桁でない、未知の引数）ときは、何もせず、理由を添えて失敗として返す（マージ前に止める。ほかのボットや `--yes` の無人経路では答える人がいないので、聞き返さない）。

## 前提条件

- `gh` CLI（認証済み）
- `tmux`（omp の終了処理で使う）

## 手順

1. **マージしてよい状態か確認する**

   ```bash
   gh pr view <PR> --json state,isDraft,mergeable,mergeStateStatus,headRefOid,baseRefName,statusCheckRollup
   gh pr checks <PR>
   ```

   - `state` が `OPEN`、`isDraft` が `false`、`mergeable` が `MERGEABLE`、`mergeStateStatus` が `CLEAN`
   - CI が全部成功（failure・pending があればマージしない）
   - `--head` があれば、`headRefOid` と完全一致する。違えばマージせず、両方の SHA を報告して止まる（確認の手順は `omp-done-check`）
   - `--close` のうち、すでに closed のものは `gh issue view <N> --json state --jq .state` で調べ、手順 4 で飛ばす
   - **自動 close の検出**（close 対象の選定ではなく、検出だけ）: PR 本文の `Closes #N` などの紐付けを読み取り専用で見る。`baseRefName` がデフォルトブランチ（`gh repo view --json defaultBranchRef --jq .defaultBranchRef.name`）と同じとき、紐付いた Issue のうち OPEN で `--close` に無いものがあれば、マージすると GitHub が自動で閉じてしまう。マージせず、その番号を報告して止める（`--close` に足すか、PR 本文の紐付けを外してから呼び直してもらう）

     ```bash
     gh pr view <PR> --json closingIssuesReferences --jq '[.closingIssuesReferences[].number]'
     # この項目を持たない gh（2.46.0 など）では GraphQL で同じ値を取る
     gh api graphql -F owner=<owner> -F repo=<repo> -F pr=<PR> \
       -f query='query($owner:String!,$repo:String!,$pr:Int!){repository(owner:$owner,name:$repo){pullRequest(number:$pr){closingIssuesReferences(first:50){nodes{number}}}}}' \
       --jq '[.data.repository.pullRequest.closingIssuesReferences.nodes[].number]'
     ```
2. **悠太さんの確認を取る**（`--yes` があれば省く）: 確認カードを出す。PR 番号、head、CI の結果、`--close` の Issue 一覧（無ければ「close しない」）、終了する omp のペイン（手順 7）を添える。承認が出るまでマージしない
3. **通常のマージコミットでマージする**

   マージの**前**に、いまの最新タグ・Release を控える（手順 6 で新しく出たかを比べる）。

   ```bash
   gh release list -R <repo> -L 1 --json tagName,publishedAt   # 無ければ「Release なし」
   git ls-remote --tags origin | sort -k2 -V | tail -n 3          # 参考（タグだけのリリース）
   # --head あり（<SHA> は --head の値）
   gh pr merge <PR> --merge --match-head-commit <SHA>
   # --head なし
   gh pr merge <PR> --merge
   ```

   `--squash` と `--rebase` は使わない。
4. **`--close` の Issue だけを close する**: `--close` が無ければこの手順は丸ごと飛ばす（`gh issue close` を実行しない）。

   1 件ずつ、完了として閉じる。すでに closed のものは飛ばす:

   ```bash
   gh issue close <N> --reason completed
   ```

   `--close` に無い Issue は、本文の `#N`・`Closes` の紐付け・親子関係から拾って close しない。
5. **Issue の state を確かめる**: マージ後に `gh` で読み、最終結果に書く。

   ```bash
   gh issue view <N> --json state,stateReason --jq '"\(.state) \(.stateReason)"'
   ```

   - close した Issue（`--close`）: `CLOSED` になっているか
   - close しなかった Issue: 手順 1 の検出で見えた、紐付き Issue のうち `--close` に無いもの。`OPEN` のままのはず（ベースがデフォルトブランチでないため自動 close されない）。`CLOSED` になっていれば、このスキルが閉じたものではなく、検出の漏れとして報告する
6. **base の CI と自動リリースを見届ける**（マージした後、`gh run watch` で終わるまで待つ）: マージで base（`baseRefName`）に push が入り、そこで動く CI と自動リリースのワークフローの結果を確かめる。**途中経過は報告せず、最終結果に書く**

   1. マージコミットの SHA を取り、それに対する push の run を探す。run は数秒〜数十秒遅れて現れるので、見つかるまで 15 秒おきに 8 回まで取り直す

      ```bash
      sha=$(gh pr view <PR> --json mergeCommit --jq .mergeCommit.oid)
      gh run list -R <repo> --branch <base> --commit "$sha" --event push --json databaseId,workflowName,status,conclusion
      ```
   2. 見つかった run を 1 本ずつ `gh run watch` で終わるまで待つ。上限は 1 本 30 分（超えたら pending として報告）

      ```bash
      timeout 1800 gh run watch <run-id> -R <repo> --exit-status
      gh run view <run-id> -R <repo> --json workflowName,conclusion --jq '"\(.workflowName) \(.conclusion)"'
      ```
   3. 自動リリースのワークフローがあるかを、base の `.github/workflows/` で確かめる（`gh api repos/<repo>/contents/.github/workflows?ref=<base> --jq '.[].name'` で一覧し、名前や中身に `release`（`gh release` / `tags:` / `release-please` / `semantic-release` など）を持つものを読む）
      - あって、手順 6.1 の push の run に含まれない（`workflow_run` で CI の後に動く・タグの push で動く）ものがあれば、それも `gh run list -R <repo> --event workflow_run --commit "$sha"`（タグ起因なら `--branch <新しいタグ>`）で探して同じように待つ
      - 無ければ「リリースのワークフローなし」と書き、手順 6.4 は飛ばす
   4. 手順 3 で控えた最新タグ・Release と比べ、新しいタグ・Release が出たかを確かめる

      ```bash
      gh release list -R <repo> -L 3 --json tagName,publishedAt,isDraft
      ```

   - 失敗・cancelled の run があれば、run id と失敗したジョブを報告し（`gh run view <run-id> --log-failed` の原因を添える）、**omp の終了（手順 7）をせずに止まる**。再実行・修正は依頼が無ければしない
   - **リリースを手動で出さない**: `gh release create`、`git tag` / タグの push、リリースの workflow の `gh workflow run` は実行しない。ワークフローが出さなかったときは「出なかった」と書く
7. **omp を終了する**: omp が動いていたペイン（fish のペイン）へ、貼り付けで送る。**途中経過は報告せず、最終結果だけ伝える**

   1. 作業が終わっているか、15 秒間隔で 2 回確認する

      ```bash
      tmux capture-pane -p -t <PANE> | tail -n 20
      sleep 15
      tmux capture-pane -p -t <PANE> | tail -n 20
      ```

      2 回とも出力が変わらず、`Working` が出ていなければ完了。動いていれば、手順 7.1 をやり直す
   2. `/exit` を **omp のペインへ**送る（貼り付けと Enter は `omp-instruction-card` の手順 4 と同じ）

      ```bash
      printf '/exit' | tmux load-buffer -b omp-closeout -
      tmux paste-buffer -p -d -b omp-closeout -t <PANE>
      sleep 3; tmux send-keys -t <PANE> Enter
      ```
   3. omp が終了して fish のプロンプトに戻ったことを確かめてから、**fish に戻ったそのペインへ** `cd ~` を同じ要領で送る
   4. 続けて `clear` を fish へ同じ要領で送る

   `<PANE>` は tmux のペイン指定（`omp-instruction-card` の「ペインの指定」を参照）。

## 最終結果の書式

```
PR #<番号> をマージしました。
- マージ方式: マージコミット（head: <SHA>）
- close した Issue: #<N>(CLOSED, completed), #<M>(CLOSED, completed) ／ すでに closed だったもの: #<K> ／ 無し（--close なし）
- close しなかった Issue: #<L>(OPEN) ／ 無し
- base の CI（push）: <ワークフロー名> run <id>: <success|failure|cancelled|pending> ／ run なし
- 自動リリース: <ワークフロー名> run <id>: <結果> ／ リリースのワークフローなし
- 新しいタグ・Release: <タグ>（<Release の URL>） ／ 出なかった（理由: <...>） ／ リリースのワークフローなし
- omp 終了: <ペイン> を /exit → cd ~ → clear 済み ／ 未実施（手順 6 で失敗）
```

## ルール

- マージは `gh pr merge <PR> --merge` だけ（`--head` があれば `--match-head-commit <SHA>` を足す）。`--squash` / `--rebase` / `--auto` は使わない
- `--yes` が無いとき、確認カードの承認なしにマージしない
- `gh issue close` は `--close` に書かれた番号にだけ、理由 `completed` で実行する。`--close` が無ければ実行しない
- マージ後は、base の push で動く CI と自動リリースのワークフローが終わるまで `gh run watch` で待ってから終える。リリースは手動で出さない（`gh release create`・タグの push をしない）
- omp の終了処理と、base の CI・リリースを待つ途中経過は報告しない

## 関連

- 元の流れ: `omp-pane-report` §12（かなの私用スキル。このリポジトリの外にある）
- マージ前の完了確認: `omp-done-check`
- ペインへの貼り付け手順: `omp-instruction-card`
