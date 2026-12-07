#!/usr/bin/env bash
# ousiass-design-guide / ousiass-design-check の回帰テスト。フレームワークは使わず bash だけで完結させる。
#
#   ./tests/ousiass_design_check_test.sh
#
# 守るもの:
#   1. .claude と .codex の「参照ファイル・テンプレート」が一致していること（SKILL.md だけは
#      frontmatter や対話ツールの記法が違うので比べない）。片方だけ更新するドリフトを防ぐ。
#   2. 基準の固定 SHA が guide（要約）と check（基準）で食い違わないこと。
#   3. check-criteria.md の「機械検出のレシピ」（C8〜C11 ダーク地・面・ガラス / T6〜T8 見出し / B スクロールバー）が、
#      `rg` 無しの環境（CI・macOS の既定）でも `grep -E` に読み替えて動き、
#      tests/fixtures/ousiass-design-check/ の見本から期待どおりの「候補」を拾うこと。
#      レシピは候補検出だけで、合否の判定ではない（判定は文脈・computed style・実動作で行う）。
set -uo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FX="$DOTFILES_DIR/tests/fixtures/ousiass-design-check"
CRITERIA="$DOTFILES_DIR/.claude/skills/ousiass-design-check/references/check-criteria.md"

fail=0
ok() { printf '\033[1;32mPASS\033[0m %s\n' "$1"; }
ng() { printf '\033[1;31mFAIL\033[0m %s\n' "$1"; fail=1; }

# --- 1. Claude / Codex の同期 ---
for rel in \
    ousiass-design-guide/references/brand-guide.md \
    ousiass-design-guide/templates/spec-section.md \
    ousiass-design-check/references/check-criteria.md \
    ousiass-design-check/templates/report.md; do
    if diff -q "$DOTFILES_DIR/.claude/skills/$rel" "$DOTFILES_DIR/.codex/skills/$rel" >/dev/null 2>&1; then
        ok "claude/codex 一致: $rel"
    else
        ng "claude/codex が不一致: $rel"
    fi
done

# SKILL.md は frontmatter・対話ツール・タスク管理の記法が runtime ごとに違うので全体は比べない。
# 代わりに、ガイド内容（見出し・スクロールバー・参照先）を述べる行だけを抜き出して一致を見る。
# 抜き出す行の目印は、実装でなく正本由来の語（§10 / T6〜T8 / スクロールバー / 見出しタグ / index.html#）。
for skill in ousiass-design-guide ousiass-design-check; do
    pick() { grep -E '§10|T6〜T8|スクロールバー|見出しタグ|index\.html#|forced-colors' "$DOTFILES_DIR/$1/skills/$skill/SKILL.md"; }
    claude_lines=$(pick .claude)
    codex_lines=$(pick .codex)
    if [[ -n "$claude_lines" && "$claude_lines" == "$codex_lines" ]]; then
        ok "claude/codex の SKILL.md でガイド内容の行が一致: $skill"
    else
        ng "claude/codex の SKILL.md でガイド内容の行が不一致（または 0 行）: $skill"
    fi
done

# --- 2. 固定 SHA の整合 ---
full_sha_of() { grep -oE '[0-9a-f]{40}' "$1" | head -1; }
guide_sha=$(grep -m1 '^- 要約の取り込み時点' "$DOTFILES_DIR/.claude/skills/ousiass-design-guide/references/brand-guide.md" | grep -oE '`[0-9a-f]{7}`' | head -1 | tr -d '`')
check_sha=$(grep -m1 '固定 SHA は' "$CRITERIA" | grep -oE '`[0-9a-f]{7}`' | head -1 | tr -d '`')
guide_full=$(full_sha_of "$DOTFILES_DIR/.claude/skills/ousiass-design-guide/references/brand-guide.md")
check_full=$(full_sha_of "$CRITERIA")
if [[ -n "$guide_sha" && "$guide_sha" == "$check_sha" && -n "$guide_full" && "$guide_full" == "$check_full" && "$guide_full" == "$guide_sha"* ]]; then
    ok "基準 SHA が guide と check で一致し、短縮と 40 桁が整合 ($guide_sha / $guide_full)"
else
    ng "基準 SHA が不一致または取得不可 (guide=$guide_sha/$guide_full check=$check_sha/$check_full)"
fi

# --- 3. 検出レシピ（rg → grep -E へ機械的に読み替えて実行）---
# check-criteria.md のコードブロックから、C8〜C11 以降（T6〜T8 / B を含む）の行だけを取り出す。
recipes=$(awk '/^# C8〜C11/{f=1} /^```$/{f=0} f && /^rg /' "$CRITERIA")
if [[ -z "$recipes" ]]; then
    ng "check-criteria.md から C8〜C11 / T6〜T8 / B のレシピを取り出せない"
fi

# 目印の断片 $1 を含むレシピを、$2（ファイルまたはディレクトリ）に対して grep -E で実行し、ヒット数を返す。
run_recipe() {
    local marker="$1" target="$2" line cmd
    line=$(printf '%s\n' "$recipes" | grep -F -- "$marker" | head -1)
    [[ -n "$line" ]] || { echo "NORECIPE"; return; }
    cmd=$(printf '%s\n' "$line" | sed -e 's/^rg -n -i /grep -rniE /' -e 's/^rg -n /grep -rnE /' -e "s|<dir>|\"$target\"|")
    eval "$cmd" 2>/dev/null | wc -l | tr -d ' '
}

check_hits() { # 名前 目印 対象 期待(>0 なら hit, 0 なら no-hit)
    local name="$1" marker="$2" target="$3" want="$4" got
    got=$(run_recipe "$marker" "$target")
    if [[ "$got" == "NORECIPE" ]]; then ng "$name (レシピが見つからない: $marker)"; return; fi
    if [[ "$want" == hit && "$got" -gt 0 ]] || [[ "$want" == nohit && "$got" -eq 0 ]]; then
        ok "$name (hit=$got)"
    else
        ng "$name (期待 $want / hit=$got)"
    fi
}

# B: バーを隠す指定は、隠している見本だけに出て、正本どおりの見本には出ない
check_hits "B6 隠蔽レシピ: 隠す見本を拾う"           'scrollbar-none' "$FX/finding-scrollbar-hidden.html"    hit
check_hits "B6 隠蔽レシピ: 正本どおりの見本は拾わない" 'scrollbar-none' "$FX/pass-scrollbar-canonical.html"   nohit
# B: スクロール領域・擬似要素・forced-colors の候補は、どの見本でも拾える（候補であって合否ではない）
check_hits "B 領域レシピ: 正本どおりの見本を拾う"     'overflow(-x|-y)?' "$FX/pass-scrollbar-canonical.html"  hit
check_hits "B 擬似要素レシピ: 正本どおりの見本を拾う" '::-webkit-scrollbar|scrollbar-(width' "$FX/pass-scrollbar-canonical.html" hit
check_hits "B 擬似要素レシピ: 優先関係の見本を拾う"   '::-webkit-scrollbar|scrollbar-(width' "$FX/finding-scrollbar-chromium-precedence.html" hit
check_hits "B 擬似要素レシピ: 縦だけ指定の見本も候補に拾う（B1 の合否は幅・高さを読んで決める）" '::-webkit-scrollbar|scrollbar-(width' "$FX/finding-scrollbar-vertical-only.html" hit
check_hits "B 擬似要素レシピ: range 流用の見本も候補に拾う（B5 の合否は値を読んで決める）"   '::-webkit-scrollbar|scrollbar-(width' "$FX/finding-scrollbar-range-reuse.html"  hit
# B: range スライダーのレシピは、スクロールバーの見本を range と取り違えない
check_hits "B5 range レシピ: スクロール見本は拾わない" 'type="range"' "$FX/pass-scrollbar-canonical.html"     nohit
# T6〜T8: 見出しタグは H1 の有無・開始レベルに関係なく拾える（候補。H1 なしを理由に落とさない）
check_hits "T 見出しレシピ: 小さい h1 を拾う"          '<h[1-6]' "$FX/pass-heading-small-h1.html"           hit
check_hits "T 見出しレシピ: H1 なし・h3 始まりを拾う"  '<h[1-6]' "$FX/pass-heading-no-h1-h3-start.html"    hit
check_hits "T 見出しレシピ: 要素セレクタの指定を拾う"  '(^|[[:space:],}>])h[1-6]' "$FX/finding-heading-tag-swapped.html" hit
check_hits "T 見出しレシピ: 役割クラスのみの指定は要素セレクタとして拾わない" '(^|[[:space:],}>])h[1-6]' "$FX/pass-heading-no-h1-h3-start.html" nohit

# --- 4. ダークの地・面・ガラス ---
# C8〜C11: ダークの地はベタ #0e0e0e だけ。#000・#050505・グラデは地の違反、#141414 などは面の旧値、ガラスは浮いている部品だけ。
# 純黒・グラデ・旧値・平らな面のガラスは候補として拾い、正しい見本（ベタの地・不透明の面）は拾わない。
check_hits "C8 純黒レシピ: ダークの地が #000 の見本を拾う"           'bg-black' "$FX/finding-dark-black.html"     hit
check_hits "C8 純黒レシピ: ベタ #0e0e0e・不透明の面の見本は拾わない" 'bg-black' "$FX/pass-dark-solid.html"        nohit
check_hits "C9 地レシピ: グラデの地と旧値 #141414 の面を拾う"         'linear-gradient' "$FX/finding-dark-gradient.html" hit
check_hits "C9 地レシピ: ベタ #0e0e0e・#1c1c1a・#262624・#2a2a2a は拾わない" 'linear-gradient' "$FX/pass-dark-solid.html" nohit
check_hits "C10 ガラスレシピ: 平らなカードのガラスを拾う"             'backdrop-filter' "$FX/finding-glass-flat.html" hit
check_hits "C10 ガラスレシピ: ガラスの無い見本は拾わない"             'backdrop-filter' "$FX/pass-dark-solid.html"    nohit

guide_md="$DOTFILES_DIR/.claude/skills/ousiass-design-guide/references/brand-guide.md"
# 斜めグラデを正とする記述（旧: 165deg のグラデ）が guide / criteria に残っていないこと。
if grep -qE 'linear-gradient\(165deg|ほぼ無彩色のグラデにする|グラデ（上の C8）にする' "$guide_md" "$CRITERIA"; then
    ng "guide / criteria に、ダークの地を斜めグラデにする記述が残っている"
else
    ok "guide / criteria に、ダークの地を斜めグラデにする記述が無い"
fi
# C9 はベタの #0e0e0e を正とし、#000・#050505・グラデを違反にする。
c9_row=$(grep -m1 '^| C9 |' "$CRITERIA")
if [[ "$c9_row" == *'ベタの `#0e0e0e`'* && "$c9_row" == *'`#000`'* && "$c9_row" == *'`#050505`'* && "$c9_row" == *グラデーション* ]]; then
    ok "C9: ダークの地はベタ #0e0e0e、#000・#050505・グラデを違反にしている"
else
    ng "C9: ベタ #0e0e0e を正とし #000 / #050505 / グラデを違反とする行を読めない"
fi
# C8: サイドバーも不透明の --surface。面の旧値（#141414 など）は違反。
c8_row=$(grep -m1 '^| C8 |' "$CRITERIA")
if [[ "$c8_row" == *サイドバー*'`--surface`'*'`#1c1c1a`'* && "$c8_row" == *'`#262624`'* && "$c8_row" == *'`#2a2a2a`'* && "$c8_row" == *'`#141414`'* ]]; then
    ok "C8: 面は #1c1c1a・行ホバー #262624・選択中 #2a2a2a、旧値 #141414 は違反"
else
    ng "C8: 不透明の面の値（#1c1c1a / #262624 / #2a2a2a）と旧値の違反を読めない"
fi
# C10: ガラスは浮いている部品だけ。平らな面は不透明、非対応環境は #1c1c1a。
c10_row=$(grep -m1 '^| C10 |' "$CRITERIA")
if [[ "$c10_row" == *モーダル・ポップオーバー・ドロップダウン・トースト* && "$c10_row" == *平らな面* && "$c10_row" == *'`#1c1c1a` に落とす'* ]]; then
    ok "C10: ガラスは浮いている部品だけ、平らな面は不透明、非対応環境は #1c1c1a"
else
    ng "C10: 浮いている部品だけ・平らな面は不透明・非対応環境は #1c1c1a の記述を読めない"
fi
# guide: --bone Dark はベタ #0e0e0e、面と選択の値、補助文字の指定。
if grep -qF '| `--bone` | `#f5f5f4` | `#0e0e0e` |' "$guide_md" \
    && grep -qF '| `--surface` | `#ffffff` | `#1c1c1a` |' "$guide_md" \
    && grep -qF '| `--row-hover` | （変更なし） | `#262624` |' "$guide_md" \
    && grep -qF '`--accent-soft` ダーク `#2a2a2a`' "$guide_md"; then
    ok "guide: --bone Dark #0e0e0e・--surface #1c1c1a・--row-hover #262624・選択中 #2a2a2a"
else
    ng "guide: ダークの地・面・行ホバー・選択中の値が表と一致しない"
fi
if grep -qF 'Dark の `--row-hover` `#262624` の上の補助文字は `--mute-on-soft` にする' "$guide_md"; then
    ok "guide: --row-hover の上の補助文字は --mute-on-soft"
else
    ng "guide: --row-hover の上の補助文字の指定が無い"
fi

if [[ $fail -ne 0 ]]; then
    echo "ousiass design check のテストに失敗した" >&2
    exit 1
fi
echo "OK: ousiass design check tests"
