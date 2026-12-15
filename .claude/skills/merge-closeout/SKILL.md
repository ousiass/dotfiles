---
name: merge-closeout
description: PR のマージ確認、マージコミットでのマージ、指定した Issue だけの close を行うとき。
argument-hint: <PR> [--close "#12 #13"] [--head <SHA>] [--yes]
user-invocable: true
---

# merge-closeout

PR を、確認 → 通常のマージコミットでマージ → `--close` で指定された Issue の close → state の確認、の順に片付ける。ほかのボットも使えるように、`omp-pane-report` §12 の流れを独立させたもの。ペインの終了は swarm-console の `pane_close`（窓口役）がやる。このスキルではしない。完了報告にも終了処理のことは書かない。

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
2. **悠太さんの確認を取る**（`--yes` があれば省く）: 確認カードを出す。PR 番号、head、CI の結果、`--close` の Issue 一覧（無ければ「close しない」）を添える。承認が出るまでマージしない
3. **通常のマージコミットでマージする**

   ```bash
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

## 最終結果の書式

```
PR #<番号> をマージしました。
- マージ方式: マージコミット（head: <SHA>）
- close した Issue: #<N>(CLOSED, completed), #<M>(CLOSED, completed) ／ すでに closed だったもの: #<K> ／ 無し（--close なし）
- close しなかった Issue: #<L>(OPEN) ／ 無し
```

## ルール

- マージは `gh pr merge <PR> --merge` だけ（`--head` があれば `--match-head-commit <SHA>` を足す）。`--squash` / `--rebase` / `--auto` は使わない
- `--yes` が無いとき、確認カードの承認なしにマージしない
- `gh issue close` は `--close` に書かれた番号にだけ、理由 `completed` で実行する。`--close` が無ければ実行しない

## 関連

- 元の流れ: `omp-pane-report` §12（かなの私用スキル。このリポジトリの外にある）
- マージ前の完了確認: `omp-done-check`
