# Worktree セットアップ手順

## 作成

起点は**フェッチ直後の `origin/<base>`** で、コマンドに明示する。ローカルの `<base>` や HEAD から切らない（ローカルのブランチは遅れていることがあり、古い起点の上で実装すると PR の段階でコンフリクトや重複修正が出る）。

```bash
# ベースブランチの最新を取得（失敗したら止める。古い起点のまま進めない）
git fetch origin

# origin/<base> があることを確かめる（無ければ止めて報告する。別のブランチに読み替えない）
git rev-parse --verify --quiet "origin/<base>^{commit}" >/dev/null || { echo "origin/<base> が無い" >&2; exit 1; }

# worktree を作成（新しいブランチ付き。起点は origin/<base>、ベースを上流にしない）
git worktree add --no-track -b <branch-name> <worktree-path> origin/<base>
```

- `<base>` はフェーズ1 で確定したベースブランチ（`--base`、無ければスキル開始時のブランチ）
- `--no-track` を付ける。付けないと新ブランチがベースを上流に持つ

### worktree パスの規則

```
.claude/worktrees/<branch-name>/
```

- リポジトリルートからの相対パス
- ブランチ名の `/` は `-` に置換する（例: `feat/#123` → `feat-#123`）

### 例

```bash
# Issue #123 の場合（base は main）
git fetch origin
git worktree add --no-track -b feat/#123 .claude/worktrees/feat-#123 origin/main

# テキスト指定の場合
git worktree add --no-track -b feat/add-auth .claude/worktrees/feat-add-auth origin/main
```

作成に失敗したら、メインの作業ツリーで代わりに作業しない。止めて報告する。

## 前回の残存 worktree／ブランチを再利用するとき

同じ名前の worktree やブランチが残っているときは、そのまま続けず、**最新の `origin/<base>` との差分を確認してから**使う。

```bash
git fetch origin
git status --porcelain                                      # 未コミットの変更（あれば内容を確認してから進む）
git rev-list --left-right --count "origin/<base>...HEAD"    # 左: ベースだけにある（遅れ）、右: 作業ブランチだけにある
git log --oneline "HEAD..origin/<base>"                     # 遅れの中身
```

| 左（遅れ） | すること |
|---|---|
| 0 | そのまま続ける |
| 1 以上 | `git merge --signoff --no-ff origin/<base>` で取り込んでから続ける（rebase・force push はしない） |
| 1 以上で、コンフリクトが機械的に解けない（同じ行・同じ関数を両側が違う意味で変えている、仕様・設計の判断が要る） | `git merge --abort` して止め、競合したファイルと選べる案をユーザーに報告する |

- 残っているのが、すでにマージ済み・クローズ済みの PR のブランチなら（`gh pr list --head <branch> --state all`）、再利用せず、新しい作業ブランチを `origin/<base>` から切る
- 取り込んだあとは、テストを通し直してから続ける

## 確認

```bash
# worktree 一覧
git worktree list
```

## 削除（ユーザーが手動で行う）

```bash
git worktree remove <worktree-path>
```
