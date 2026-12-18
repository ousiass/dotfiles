#!/usr/bin/env bash
# 統合 PR をドラフトで作り、同じ手順の中で最初の進み具合のコメントを作る（コメントの付け忘れを防ぐ）。
# 最初に取り込めた PR の merge（コンフリクトがあれば resolve）が終わって push したあとに 1 回だけ呼ぶ。PR が 1 本だけのときも同じ。
#
#   open-pr.sh <owner/repo> <base> <branch> <title> <本文のファイル> <stage> [progress.sh と同じ旗]
#
# 標準出力に統合 PR の番号を 1 行で出す。PR は作れたがコメントが書けなかったときは、番号を添えて失敗する
# （progress.sh を同じ引数で実行し直す）。
set -euo pipefail
SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "${SELF_DIR}/lib.sh"

[[ $# -ge 6 ]] || ms_die "使い方: open-pr.sh <owner/repo> <base> <branch> <title> <本文のファイル> <stage> [旗…]"
repo="$1"
base="$2"
branch="$3"
title="$4"
body_file="$5"
stage="$6"
shift 6
ms_check_repo "$repo"
ms_in_list "$stage" "$MS_STAGES" || ms_die "stage が不正（許されるのは ${MS_STAGES} だけ）: ${stage}"
[[ -f "$body_file" ]] || ms_die "本文のファイルが無い: ${body_file}"

# PR を作ってから進み具合の引数の誤りで落ちて、PR だけ残るのを防ぐ（progress.sh と同じ検証を先に行う）
MS_VALIDATE_ONLY=1 "${SELF_DIR}/progress.sh" "$repo" 1 "$stage" "$@" >/dev/null

url="$(gh pr create -R "$repo" --draft --base "$base" --head "$branch" --title "$title" --body-file "$body_file" | tail -n 1)"
pr="${url##*/}"
[[ "$pr" =~ ^[1-9][0-9]*$ ]] || ms_die "gh pr create の出力から PR 番号を読めない: ${url}"

if ! "${SELF_DIR}/progress.sh" "$repo" "$pr" "$stage" "$@" >/dev/null; then
    echo "merge-sweep: 統合 PR #${pr} は作ったが、進み具合のコメントが書けなかった。progress.sh を同じ引数で実行し直すこと" >&2
    exit 1
fi
echo "$pr"
