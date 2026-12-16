# Worktree セットアップ手順

## 判定（作業の最初に）

| cwd | すること |
|---|---|
| 無い（未指定・存在しない・git 管理外） | 依頼に書かれたリポジトリのローカル clone（`/mnt/nvme/<org>/<repo>`）を使い、下の手順で `git -C <clone>` から worktree を作る。clone を依頼から特定できなければ `ask` で聞く |
| リポジトリのルート（`git rev-parse --git-dir` と `--git-common-dir` が同じ） | 下の手順で worktree を作り、そこで作業する |
| すでに linked worktree（両者が違う） | worktree は作らない。作業ブランチだけ `git switch --no-track -c <branch> origin/<base>`（`git fetch origin` のあと）で切る |

## 作成

```bash
# ベースブランチの最新を取得
git fetch origin

# worktree を作成（新しいブランチ付き。ベースを上流にしない）
git worktree add --no-track -b <branch-name> /mnt/nvme/<org>/.wt/<名前> origin/<base>
cd /mnt/nvme/<org>/.wt/<名前>
```

### worktree パスの規則

```
/mnt/nvme/<org>/.wt/<repo>-<branch-name>
```

- `<org>` はリポジトリの owner
- `<repo>-<branch-name>` は、ブランチ名の `/` を `-` に置換して先頭に repo 名を付ける（例: `fix/#42` → `dotfiles-fix-#42`）
- `--no-track` を付ける。付けないと新ブランチがベースを上流に持ち、素の `git push` がベースブランチへ向かう

### 例

```bash
# Issue #42 の場合（base は main）
git fetch origin
git worktree add --no-track -b fix/#42 /mnt/nvme/ousiassllc/.wt/dotfiles-fix-#42 origin/main

# テキスト指定の場合
git worktree add --no-track -b fix/login-500-error /mnt/nvme/ousiassllc/.wt/dotfiles-fix-login-500-error origin/main
```

作成に失敗したら、オーナーの checkout で代わりに作業しない。止めて報告する。

## push

宛先を必ず明示する（`--no-track` で上流が無いので、素の `git push` は失敗するか意図しない先へ向かう）:

```bash
git push -u origin HEAD:refs/heads/<branch-name>
```

## 確認

```bash
# worktree 一覧
git worktree list
```

## 削除（ユーザーが手動で行う）

```bash
git worktree remove <worktree-path>
```
