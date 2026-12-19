# Worktree セットアップ手順

## ベースの確定（worktree を切る前に）

ベースは **`--base <branch>` で受け取る**。起動時の HEAD（`git branch --show-current`）から取らない（別の作業ブランチや古いブランチを、PR のマージ先・分岐元にしてしまう）。

1. `--base` があればそれを使う。無ければ、依頼に書かれたベースを使う。どちらも無ければ `AskUserQuestion` で聞く。推測しない
2. `git fetch origin` のあと、`origin/<base>` があることを確かめる。無ければ止めて報告する（別のブランチに読み替えない）

```bash
git fetch origin
git rev-parse --verify --quiet "origin/<base>^{commit}" >/dev/null || { echo "origin/<base> が無い" >&2; exit 1; }
```

## 判定（作業の最初に）

| cwd | すること |
|---|---|
| 無い（未指定・存在しない・git 管理外） | 依頼に書かれたリポジトリのローカル clone（`/mnt/nvme/<org>/<repo>`）を使い、下の手順で `git -C <clone>` から worktree を作る。clone を依頼から特定できなければ `AskUserQuestion` で聞く |
| リポジトリのルート（`git rev-parse --git-dir` と `--git-common-dir` が同じ） | 下の手順で worktree を作り、そこで作業する |
| すでに linked worktree（両者が違う） | worktree は作らない。作業ブランチだけ `git switch --no-track -c <branch> origin/<base>`（`git fetch origin` のあと）で切る |

## 作成

起点は**フェッチ直後の `origin/<base>`**。ローカルの `<base>` や HEAD から切らない（ローカルのブランチは遅れていることがある）。

```bash
# ベースブランチの最新を取得（失敗したら止める。古い起点のまま進めない）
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

## 前回の残存 worktree／ブランチを再利用するとき

同じ名前の worktree やブランチが残っているときは、そのまま続けず、**最新の `origin/<base>` との差分を確認してから**使う（古い起点のまま実装すると、ベースが進んだぶんのコンフリクトや重複修正が PR の段階で出る）。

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
| 1 以上で、コンフリクトが機械的に解けない（同じ行・同じ関数を両側が違う意味で変えている、仕様・設計の判断が要る） | `git merge --abort` して止め、競合したファイルと選べる案を報告する |

- 残っているのが、すでにマージ済み・クローズ済みの PR のブランチなら（`gh pr list --head <branch> --state all`）、再利用せず、新しい作業ブランチを `origin/<base>` から切る
- 取り込んだあとは、回帰テストと既存テストを通し直してから続ける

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
