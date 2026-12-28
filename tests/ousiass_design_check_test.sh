#!/usr/bin/env bash
# ousiass-design-guide / ousiass-design-check の回帰テスト。フレームワークは使わず bash だけで完結させる。
#
#   ./tests/ousiass_design_check_test.sh
#
# 守るもの:
#   1. .claude と .codex の「参照ファイル・テンプレート」が一致していること（SKILL.md だけは
#      frontmatter や対話ツールの記法が違うので比べない）。片方だけ更新するドリフトを防ぐ。
#   2. 基準の固定 SHA が guide（要約）と check（基準）で食い違わないこと。
#   3. check-criteria.md の「機械検出のレシピ」（C8〜C13 ダーク地・面・ガラス・補助文字・面の三段と縁 / T6〜T9 見出し・等幅 / B スクロールバー）が、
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
    ousiass-design-guide/references/border-field-swatch.svg \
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

# SHA を上げたときにソースのリンクだけ古いまま残らないようにする。
link_shas=$(grep -oE 'brand-guide/blob/[0-9a-f]+' "$DOTFILES_DIR/.claude/skills/ousiass-design-guide/references/brand-guide.md" | sort -u)
if [[ "$link_shas" == "brand-guide/blob/$guide_full" ]]; then
    ok "guide のソースのリンクは基準の 40 桁 SHA を指す"
else
    ng "guide のソースのリンクが基準 SHA ($guide_full) と違う: $link_shas"
fi

# --- 3. 検出レシピ（rg → grep -E へ機械的に読み替えて実行）---
# check-criteria.md のコードブロックから、C8〜C13 以降（T6〜T9 / B を含む）の行だけを取り出す。
recipes=$(awk '/^# C8〜C13/{f=1} /^```$/{f=0} f && /^rg /' "$CRITERIA")
if [[ -z "$recipes" ]]; then
    ng "check-criteria.md から C8〜C13 / T6〜T9 / B のレシピを取り出せない"
fi

# 目印の断片 $1 を含むレシピを、$2（ファイルまたはディレクトリ）に対して grep -E で実行し、ヒット数を返す。
run_recipe() {
    local marker="$1" target="$2" line cmd
    line=$(printf '%s\n' "$recipes" | grep -F -- "$marker" | head -1)
    [[ -n "$line" ]] || { echo "NORECIPE"; return; }
    cmd=$(printf '%s\n' "$line" | sed -e 's/^rg -n -i /grep -rniE /' -e 's/^rg -n /grep -rnE /' -e 's/ | rg -v / | grep -vE /' -e "s|<dir>|\"$target\"|")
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

# --- 4. ダークの地・面・ガラス・補助文字・等幅・ページ全体のバー ---
# C8〜C13: ダークの地は #0e0e0e のインクの上に光・フェード・粒の 5 枚。ベタ 1 色・斜めグラデ 1 枚・#000 / #050505 は地の違反、
# #141414 などは面の旧値、ガラスはナビ・上のバー・ポップオーバー・モーダル・トースト（一覧・カードはソフトガラス、不透明は文字が詰まった面だけ）。
check_hits "C8 純黒レシピ: ダークの地が #000 の見本を拾う"           'bg-black' "$FX/finding-dark-black.html"     hit
check_hits "C8 純黒レシピ: 光とガラスの正しい見本は拾わない"         'bg-black' "$FX/pass-dark-glow.html"         nohit
check_hits "C9 地レシピ: 斜めグラデの地と旧値 #141414 の面を拾う"     'linear-gradient' "$FX/finding-dark-gradient.html" hit
check_hits "C9 地レシピ: 光とフェードのグラデも候補に拾う（合否は地の 5 枚かを読んで決める）" 'linear-gradient' "$FX/pass-dark-glow.html" hit
check_hits "C9 光レシピ: 5 枚の地（blur 64px・粒）を拾う"             'feTurbulence' "$FX/pass-dark-glow.html"     hit
check_hits "C9 光レシピ: ベタ 1 色だけの地は拾わない（0 件なら光なし）" 'feTurbulence' "$FX/finding-dark-flat.html"   nohit
check_hits "C9 光レシピ: 斜めグラデ 1 枚の地は拾わない"               'feTurbulence' "$FX/finding-dark-gradient.html" nohit
check_hits "C9 光レシピ: z-index:-1 に隠れた光を候補に拾う"           'feTurbulence' "$FX/finding-dark-glow-behind.html" hit
check_hits "C10 ガラスレシピ: 平らなカードのガラスを拾う"             'backdrop-filter' "$FX/finding-glass-flat.html" hit
check_hits "C10 ガラスレシピ: ナビ・上のバーのガラスを拾う"           'backdrop-filter' "$FX/pass-dark-glow.html"     hit
check_hits "C10 ガラスレシピ: ナビが不透明のままの見本は拾わない（0 件ならガラス無し）" 'backdrop-filter' "$FX/finding-dark-flat.html" nohit
# C11（白い下地・写真・映像の上の浮かぶガラスは不透明の --surface）: 白い下地・写真・映像を候補に拾い、同じ画面のガラス（backdrop-filter）の有無で判定する
check_hits "C11 下地レシピ: 白い資料の上の見本を拾う（候補）"                       '<video' "$FX/finding-glass-over-white.html"  hit
check_hits "C11 ガラスレシピ: 白い資料の上のガラスのトーストを拾う"               'backdrop-filter' "$FX/finding-glass-over-white.html" hit
check_hits "C11 下地レシピ: 白い資料の上を不透明にした見本も下地は拾う（候補）"   '<video' "$FX/pass-opaque-over-white.html"    hit
check_hits "C11 ガラスレシピ: 白い資料の上を不透明の --surface にした見本はガラスを拾わない" 'backdrop-filter' "$FX/pass-opaque-over-white.html" nohit
check_hits "C11 ガラスレシピ: 不透明の見本は縁とハイライトを持つ"                 'surface-border|surface-highlight' "$FX/pass-opaque-over-white.html" hit
# C4（中立のステータスピルは 地 --surface-sel・文字 --mute-on-soft・--r-full・縁なし）
check_hits "C4 中立ピルレシピ: 中立ピルの候補を拾う"                               'neu(tral)?' "$FX/pass-opaque-over-white.html" hit
check_hits "C4 --mute ピルレシピ: 文字・縁に --mute を使う中立ピルを拾う"         '(pill|badge|chip|status)[^{]*\{' "$FX/finding-neutral-pill-mute.html" hit
check_hits "C4 --mute ピルレシピ: --mute-on-soft・縁なしの中立ピルは拾わない"     '(pill|badge|chip|status)[^{]*\{' "$FX/pass-opaque-over-white.html" nohit
# C13: Dark の不透明の面は枠なしの一色にしない。縁なしの一色の面（--surface-border が無い行）を候補に拾い、縁とハイライトを付けた見本は拾わない
check_hits "C13 面レシピ: 枠なしの一色の面（カード・表・不透明モーダル・縁が --border だけの面）を拾う" 'bg-surface([^-a-z]|$)' "$FX/finding-surface-flat.html" hit
check_hits "C13 面レシピ: 縁 --surface-border とハイライトを付けた面（ガラスのフォールバック・白い内容の上のモーダル・カード）は拾わない" 'bg-surface([^-a-z]|$)' "$FX/pass-dark-glow.html" nohit
check_hits "C13 面レシピ: 地だけで面の無い見本は拾わない" 'bg-surface([^-a-z]|$)' "$FX/finding-dark-black.html" nohit
check_hits "C13 トークンレシピ: 縁とハイライトの見本を拾う" 'surface-border|surface-highlight' "$FX/pass-dark-glow.html" hit
check_hits "C13 トークンレシピ: 縁もハイライトも無い見本は拾わない（0 件なら縁なし）" 'surface-border|surface-highlight' "$FX/finding-surface-flat.html" nohit
# C13（三段）: ソフトガラスのトークンの定義（値を読んで判定）。浮かぶガラスの値の取り違え。一覧・カードが不透明になっていないか
check_hits "C13 ソフトガラスのトークンレシピ: --surface-soft の定義を拾う" 'surface-soft[a-z-]*[[:space:]]*:' "$FX/pass-dark-glow.html" hit
check_hits "C13 ソフトガラスのトークンレシピ: 浮かぶガラスと同じ値のソフトガラスの定義も候補に拾う（合否は値を読んで決める）" 'surface-soft[a-z-]*[[:space:]]*:' "$FX/finding-surface-tier.html" hit
check_hits "C13 ソフトガラスのトークンレシピ: ソフトガラスの無い見本は拾わない（0 件ならソフトガラスなし）" 'surface-soft[a-z-]*[[:space:]]*:' "$FX/finding-surface-flat.html" nohit
check_hits "C13 浮かぶガラスの値レシピ: 一覧・パネルに使った .42・blur(28px) を拾う" 'blur\([[:space:]]*28px' "$FX/finding-surface-tier.html" hit
check_hits "C13 浮かぶガラスの値レシピ: 面の無い見本は拾わない" 'blur\([[:space:]]*28px' "$FX/finding-surface-flat.html" nohit
check_hits "C13 不透明の一覧レシピ: 不透明の --surface のままの一覧・カード・パネルを拾う" '(card|list|panel|settings?)[^{]*' "$FX/finding-surface-tier.html" hit
check_hits "C13 不透明の一覧レシピ: ソフトガラスの一覧と不透明のログ・不透明モーダル・ガラスは拾わない" '(card|list|panel|settings?)[^{]*' "$FX/pass-dark-glow.html" nohit
check_hits "C12 候補レシピ: 選択面の上の --mute の見本を拾う"         '--mute-on-soft|accent-soft' "$FX/finding-mute-on-soft.html" hit
check_hits "C12 候補レシピ: --mute-on-soft の見本も候補に拾う（合否は文字色を読んで決める）" '--mute-on-soft|accent-soft' "$FX/pass-dark-glow.html" hit
check_hits "T9 等幅レシピ: 12px の等幅（CSS・text-xs）を拾う"          'text-xs[^"]*font-mono' "$FX/finding-mono-12.html" hit
check_hits "T9 等幅レシピ: 14px の等幅と 12px の注記は拾わない"        'text-xs[^"]*font-mono' "$FX/pass-mono-14.html"    nohit
check_hits "B7 ページ全体レシピ: :root にも書いた見本を拾う"           '(:root|html)[^{}]*(::-webkit-scrollbar' "$FX/pass-scrollbar-canonical.html" hit
check_hits "B7 ページ全体レシピ: 子孫だけに書いた見本は拾わない（0 件なら :root に無い）" '(:root|html)[^{}]*(::-webkit-scrollbar' "$FX/finding-scrollbar-no-root.html" nohit

# 見本の中身: 光あり・ガラスのナビ・不透明の面・選択面の上の --mute-on-soft
if grep -qF 'filter:blur(64px)' "$FX/pass-dark-glow.html" && grep -qF 'pointer-events:none' "$FX/pass-dark-glow.html" \
    && ! grep -qE 'z-index:[[:space:]]*-1' "$FX/pass-dark-glow.html" \
    && grep -qF '.row[aria-selected=true] small{color:var(--mute-on-soft)}' "$FX/pass-dark-glow.html"; then
    ok "見本 pass-dark-glow: 光（blur 64px）・pointer-events:none・z-index:-1 なし・選択面の上は --mute-on-soft"
else
    ng "見本 pass-dark-glow が地の 5 枚・選択面の補助文字の指定を満たしていない"
fi
# 見本の中身: 一覧カードは中身の高さに縮め（stretch・bottom・固定高さなし）、通常行の補助文字は --mute、トーストはカードの外
if grep -qF 'align-self:start;height:auto' "$FX/pass-dark-glow.html" \
    && grep -qF '.row small{color:var(--mute)}' "$FX/pass-dark-glow.html" \
    && grep -qF '.toast{position:fixed;left:50%;bottom:28px' "$FX/pass-dark-glow.html" \
    && grep -qF '</div><pre class="log">' "$FX/pass-dark-glow.html" \
    && grep -qE '^<div class="toast glass"' "$FX/pass-dark-glow.html"; then
    ok "見本 pass-dark-glow: 一覧カードは中身の高さ・通常行の補助文字は --mute・トーストはカードの外（画面の下中央の地の上）"
else
    ng "見本 pass-dark-glow の一覧カード（height:auto）・補助文字・トーストの置き場所が指定どおりでない"
fi
if ! grep -qF -- '--mute-on-soft' "$FX/finding-mute-on-soft.html"; then
    ok "見本 finding-mute-on-soft: 選択面の上が --mute のままで --mute-on-soft を使っていない"
else
    ng "見本 finding-mute-on-soft が --mute-on-soft を使っている"
fi

guide_md="$DOTFILES_DIR/.claude/skills/ousiass-design-guide/references/brand-guide.md"
# ベタ 1 色の地・斜めグラデ 1 枚の地を正とする記述（旧: 地はベタ #0e0e0e・グラデなし）が guide に残っていないこと。
if grep -qE 'ページ背景はベタの|Dark はベタ。グラデーションにしない|面はすべて\*\*不透明\*\*' "$guide_md" "$CRITERIA"; then
    ng "guide / criteria に、ダークの地をベタ 1 色・面をすべて不透明とする旧記述が残っている"
else
    ok "guide / criteria に、ダークの地をベタ 1 色・面をすべて不透明とする旧記述が無い"
fi
# C9: 光の 5 枚を正とし、地がベタ 1 色・斜めグラデ 1 枚・#000 / #050505 を違反にする。
c9_row=$(grep -m1 '^| C9 |' "$CRITERIA")
if [[ "$c9_row" == *'`#0e0e0e`'* && "$c9_row" == *'5 枚'* && "$c9_row" == *'ベタ 1 色だけ（光がない）'* && "$c9_row" == *斜めグラデ* \
    && "$c9_row" == *'`#000`'* && "$c9_row" == *'`#050505`'* && "$c9_row" == *'`z-index: -1`'* ]]; then
    ok "C9: 光 5 枚を正とし、ベタ 1 色・斜めグラデ 1 枚・#000 / #050505・z-index:-1 を違反にしている"
else
    ng "C9: 光 5 枚を正とし、ベタ 1 色・斜めグラデ 1 枚・#000 / #050505 を違反とする行を読めない"
fi
# C8: 面は不透明の --surface、ホバー #262624・選択 #2a2a2a、旧値 #141414 は違反。光が見える余白も見る。
c8_row=$(grep -m1 '^| C8 |' "$CRITERIA")
if [[ "$c8_row" == *'`--surface`'*'`#1c1c1a`'* && "$c8_row" == *'`#262624`'* && "$c8_row" == *'`#2a2a2a`'* && "$c8_row" == *'`#141414`'* \
    && "$c8_row" == *光が見える* ]]; then
    ok "C8: 面は #1c1c1a・行ホバー #262624・選択中 #2a2a2a、旧値 #141414 は違反、光が見える余白を要求"
else
    ng "C8: 不透明の面の値（#1c1c1a / #262624 / #2a2a2a）・旧値の違反・光が見える余白を読めない"
fi
# C10: ナビ・上のバー・ポップオーバー・モーダル・トーストはガラス。一覧・カード・パネルはソフトガラス（C13）。非対応と白い内容の上は #1c1c1a。
c10_row=$(grep -m1 '^| C10 |' "$CRITERIA")
if [[ "$c10_row" == *サイドバー（ナビ）*上のバー*ポップオーバー*モーダル*トースト* && "$c10_row" == *ガラスが無い* \
    && "$c10_row" == *'一覧・カード・設定のパネルなど普通の内容の面は、この浮かぶガラスの値にせずソフトガラス'* && "$c10_row" == *白い内容* && "$c10_row" == *'`backdrop-filter` が無い環境'* ]]; then
    ok "C10: ナビ・上のバー・ポップオーバー・モーダル・トーストは浮かぶガラス、一覧・カード・パネルはソフトガラス（C13）、非対応と白い内容の上は #1c1c1a"
else
    ng "C10: ガラスの対象・ガラス無しの指摘・不透明の面・非対応と白い内容の上の記述を読めない"
fi
# C4: 中立のステータスピルは 地 --surface-sel・文字 --mute-on-soft・--r-full・縁なし（旧「下書きだけは --mute」は無い）。guide 要約も同じ文
c4_row=$(grep -m1 '^| C4 |' "$CRITERIA")
neu_sentence='中立（下書き・未導入など状態色を持たない）のステータスピルは、地 `--surface-sel`・文字 `--mute-on-soft`・`--r-full`・縁なし（見本 `.pill.neu`）。状態色のピル（文字 `var(--状態)`・枠 40%・地 10%）とは別の形'
GUIDE_MD="$DOTFILES_DIR/.claude/skills/ousiass-design-guide/references/brand-guide.md"
if [[ "$c4_row" == *"$neu_sentence"* && "$c4_row" != *'中立の「下書き」だけは `--mute`'* ]] \
    && grep -qF -- "$neu_sentence" "$GUIDE_MD" && ! grep -qF -- '中立の「下書き」だけは `--mute`' "$GUIDE_MD"; then
    ok "C4・guide 要約: 中立のステータスピルは --surface-sel・--mute-on-soft・--r-full・縁なし（旧「下書きだけは --mute」は無い）"
else
    ng "C4・guide 要約: 中立のステータスピルの文を読めない、または旧「下書きだけは --mute」が残っている"
fi
# C11: 下が写真・映像・白い資料になりうる浮かぶガラスは不透明の --surface。濃さを上げる・縁取り・スクリムは不可。白い下地の上のガラスは --ink 2.74:1
c11_row=$(grep -m1 '^| C11 |' "$CRITERIA")
white_sentence='浮かぶガラス（ポップオーバー・トースト・上のバー・ナビ・フローティングツールバー）の下が写真・映像・白い資料になりうる画面では、その部品を不透明の `--surface` `#1c1c1a`（縁 `--surface-border`・ハイライト `--surface-highlight`）にする。白い内容の上のモーダルと同じ扱い。ガラスの濃さを上げる・縁取りを足す・スクリムを敷く、はしない'
if [[ "$c11_row" == *'**浮かぶガラス（ポップオーバー・トースト・上のバー・ナビ・フローティングツールバー）の下が写真・映像・白い資料になりうる画面では、その部品を不透明の `--surface` `#1c1c1a`（縁 `--surface-border`・ハイライト `--surface-highlight`）にする**'* \
    && "$c11_row" == *'ガラスの濃さを上げる・縁取りを足す・スクリムを敷く、で逃げるのは指摘'* && "$c11_row" == *'2.74:1'* ]] \
    && grep -qF -- "$white_sentence" "$GUIDE_MD" && grep -qF -- '`--ink` は `#1c1c1a` の上で 17.07:1' "$GUIDE_MD"; then
    ok "C11・guide 要約: 下が写真・映像・白い資料になりうる浮かぶガラスは不透明の --surface（濃さを上げる・縁取り・スクリムは不可）・白い下地の上は --ink 2.74:1"
else
    ng "C11・guide 要約: 白い下地・写真・映像の上の浮かぶガラスは不透明の --surface、の記述を読めない"
fi
# C13: Dark の面は三段（浮かぶガラス・ソフトガラス・不透明）。枠なしの一色にしない。ソフトガラスは浮かぶガラスより濃く縁も弱い。不透明は文字がびっしり詰まった面だけ。行には縁を付けない・Light は変えない。
c13_row=$(grep -m1 '^| C13 |' "$CRITERIA")
if [[ "$c13_row" == *三段*枠なしの一色にしない* && "$c13_row" == *'`--surface-soft` = `rgba(20, 20, 18, .55)`'* && "$c13_row" == *'`backdrop-filter: blur(20px) saturate(1.4)`'* \
    && "$c13_row" == *'`--surface-soft-border` = `rgba(255, 255, 255, .10)`'* && "$c13_row" == *'`--surface-soft-highlight` = `rgba(255, 255, 255, .05)`'* \
    && "$c13_row" == *'`@supports not (backdrop-filter: …)` で `#1c1c1a` に `--surface-border` と `--surface-highlight`'* \
    && "$c13_row" == *'浮かぶガラスより濃く、縁も弱くする'* && "$c13_row" == *'不透明を使うのは文字がびっしり詰まった面だけ'* \
    && "$c13_row" == *'`--surface-border` = `rgba(255, 255, 255, .08)`'* && "$c13_row" == *'`--surface-highlight` = `rgba(255, 255, 255, .04)`'* \
    && "$c13_row" == *'inset 0 1px 0 var(--surface-highlight)'* && "$c13_row" == *白い中身の上のモーダル* \
    && "$c13_row" == *行*'`#262624`'*'`#2a2a2a`'*縁を付けず* && "$c13_row" != *'`rgba(255, 255, 255, .07)`'* && "$c13_row" == *'ソフトガラスは地と同じか少し暗い色味にし'* && "$c13_row" == *'落ち影は浮かぶガラスだけ'* \
    && "$c13_row" == *'`--ink` 7:1 以上・`--mute` 4.5:1 以上'* && "$c13_row" == *'Light は変えない'* ]]; then
    ok "C13: Dark の面は三段（ソフトガラス .55・縁 .10・ハイライト .05／不透明 .08・.04）・ソフトガラスは浮かぶガラスより濃く縁も弱い・不透明は文字が詰まった面だけ・行には付けない・Light は変えない"
else
    ng "C13: Dark の面の三段（ソフトガラス・不透明・縁とハイライト・コントラスト）の行を読めない"
fi
# 見本: 通る例は一覧がソフトガラス（浮かぶガラスより濃く縁も弱い）・フォールバックは #1c1c1a に縁とハイライト・ログと不透明モーダルは不透明で縁 .08・行に border が無い。
# 捕まる例は --surface-border を持たない（flat）／ソフトガラスが浮かぶガラスと同じ値で一覧が不透明（tier）
if grep -qF -- '--surface-border:rgba(255,255,255,.08);--surface-highlight:rgba(255,255,255,.04);--surface-soft:rgba(20,20,18,.55);--surface-soft-border:rgba(255,255,255,.10);--surface-soft-highlight:rgba(255,255,255,.05)' "$FX/pass-dark-glow.html" \
    && grep -qE '^\.soft\{background:#1c1c1a;border:1px solid var\(--surface-border\);box-shadow:inset 0 1px 0 var\(--surface-highlight\)\}' "$FX/pass-dark-glow.html" \
    && grep -qE '^\.soft\{background:var\(--surface-soft\);backdrop-filter:blur\(20px\) saturate\(1\.4\);-webkit-backdrop-filter:blur\(20px\) saturate\(1\.4\);border:1px solid var\(--surface-soft-border\);box-shadow:inset 0 1px 0 var\(--surface-soft-highlight\)\}' "$FX/pass-dark-glow.html" \
    && grep -qE '^\.log\{[^}]*background:var\(--surface\);border:1px solid var\(--surface-border\);box-shadow:inset 0 1px 0 var\(--surface-highlight\)' "$FX/pass-dark-glow.html" \
    && grep -qE '^\.modal-on-white\{background:#1c1c1a;border:1px solid var\(--surface-border\);box-shadow:inset 0 1px 0 var\(--surface-highlight\)\}' "$FX/pass-dark-glow.html" \
    && grep -qF '<div class="card soft">' "$FX/pass-dark-glow.html" \
    && ! grep -qE '^\.row[^{]*\{[^}]*[;{ ]border(-(top|right|bottom|left|width|style|color))?:' "$FX/pass-dark-glow.html" \
    && ! grep -qF -- '--surface-border' "$FX/finding-surface-flat.html" \
    && grep -qF -- '--surface-soft:rgba(20,20,18,.42);--surface-soft-border:rgba(255,255,255,.18)' "$FX/finding-surface-tier.html" \
    && grep -qE '^\.card\{[^}]*background:var\(--surface\);border:1px solid var\(--surface-border\)' "$FX/finding-surface-tier.html"; then
    ok "見本 pass-dark-glow: 一覧はソフトガラス・ログと不透明モーダルは不透明（縁 .08・ハイライト .04）・行には縁なし／finding-surface-flat: 縁のトークンなし／finding-surface-tier: ソフトガラスが浮かぶガラスと同じ値・一覧が不透明"
else
    ng "見本 pass-dark-glow のソフトガラス・不透明の縁、または finding-surface-flat・finding-surface-tier の捕まえる例が指定どおりでない"
fi
# C12 / T9 / B7 / S3 の行
c12_row=$(grep -m1 '^| C12 |' "$CRITERIA")
if [[ "$c12_row" == *'`--mute-on-soft`'* && "$c12_row" == *'color-mix(in srgb, var(--mute) 85%, var(--ink))'* && "$c12_row" == *'`#5c5c5e`'* && "$c12_row" == *'`#9c9c9f`'* ]]; then
    ok "C12: --accent-soft・行ホバー上の補助文字は --mute-on-soft（85% の color-mix、Light #5c5c5e / Dark #9c9c9f）"
else
    ng "C12: --mute-on-soft の定義と値を読めない"
fi
t9_row=$(grep -m1 '^| T9 |' "$CRITERIA")
if [[ "$t9_row" == *等幅* && "$t9_row" == *'`sm` 14px'* && "$t9_row" == *'`xs` 12px は注記・バッジ・補助'* ]]; then
    ok "T9: 等幅の主コンテンツは 14px 以上、12px は注記・バッジ・補助だけ"
else
    ng "T9: 等幅の主コンテンツの最小 14px を読めない"
fi
b7_row=$(grep -m1 '^| B7 |' "$CRITERIA")
if [[ "$b7_row" == *'`:root`'* && "$b7_row" == *両方に同じ指定* && "$b7_row" == *継承されない* ]]; then
    ok "B7: ページ全体のバーは :root と子孫の両方に同じ指定（scrollbar-width は継承されない）"
else
    ng "B7: :root と子孫の両方に同じ指定を求める行を読めない"
fi
s3_row=$(grep -m1 '^| S3 |' "$CRITERIA")
if [[ "$s3_row" == *'Light `0 1px 2px rgb(0 0 0 / 6%)`'* && "$s3_row" == *'Dark `0 1px 2px rgb(0 0 0 / 40%)`'* && "$s3_row" == *ガラスの*box-shadow* ]]; then
    ok "S3: --shadow-modal は Light 6%・Dark 40%、ガラスの面はガラスの影"
else
    ng "S3: --shadow-modal の Light / Dark の値とガラスの影の扱いを読めない"
fi
# guide: --page / --bone / --surface / 行ホバー / 選択中の値、補助文字、行の選択肢、等幅、ページ全体のバー、影。
if grep -qF '| `--page` | （なし。Light は `--bone`） | `#0e0e0e` |' "$guide_md" \
    && grep -qF '| `--bone` | `#f5f5f4` | `#141413` |' "$guide_md" \
    && grep -qF '| `--surface` | `#ffffff` | `#1c1c1a` |' "$guide_md" \
    && grep -qF '| `--row-hover` | `#f5f5f4` | `#262624` |' "$guide_md" \
    && grep -qF '`--accent-soft` ダーク `#2a2a2a`' "$guide_md"; then
    ok "guide: --page #0e0e0e・--bone Dark #141413・--surface #1c1c1a・--row-hover #262624・選択中 #2a2a2a"
else
    ng "guide: ダークの地・面・行ホバー・選択中の値が表と一致しない"
fi
if grep -qF 'opacity: .18;' "$guide_md" && grep -qF 'opacity: .10;' "$guide_md" && grep -qF 'filter: blur(64px)' "$guide_md" \
    && grep -qF 'opacity: .13; background-size: 160px 160px;' "$guide_md" \
    && grep -qF '`z-index: -1` にして body / html の背景の裏に隠れる形にしない' "$guide_md" \
    && grep -qF '光が見える端の余白かすき間を残す' "$guide_md"; then
    ok "guide: 地の 5 枚（光 .18 / .10・blur 64px・粒 .13）・z-index:-1 にしない・光が見える余白"
else
    ng "guide: 地の 5 枚の値・z-index・光が見える余白の記述が無い"
fi
if grep -qF '白い内容（PDF・ドキュメント・淡いプレビュー）の上に開くモーダルは、ガラスにせず不透明の `#1c1c1a`' "$guide_md" \
    && grep -qF 'ナビと上のバーにはガラスを使う' "$guide_md"; then
    ok "guide: ナビ・上のバーはガラス、白い内容の上のモーダルは不透明 #1c1c1a"
else
    ng "guide: ナビ・上のバーのガラスと白い内容の上のモーダルの記述が無い"
fi
if grep -qF '`--accent-soft`（ホバー・選択）の上、Dark の `--row-hover` `#262624` の上の補助文字は `--ink` か `--mute-on-soft` にする' "$guide_md" \
    && grep -qF 'color-mix(in srgb, var(--mute) 85%, var(--ink))' "$guide_md"; then
    ok "guide: --accent-soft・--row-hover の上の補助文字は --mute-on-soft"
else
    ng "guide: --accent-soft・--row-hover の上の補助文字の指定が無い"
fi
if grep -qF 'ホバーは `--row-hover`、選択中は `--accent-soft`' "$guide_md" \
    && grep -qF '二次ボタン・ドロップダウン項目など単体コントロールのホバーは、今までどおり `--accent-soft`' "$guide_md" \
    && grep -qF 'Light の `--row-hover` の値は変えない' "$guide_md"; then
    ok "guide: 行の選択肢はホバー --row-hover・選択 --accent-soft、単体コントロールは --accent-soft、Light の --row-hover は不変"
else
    ng "guide: 行の選択肢のホバー / 選択の使い分けの記述が無い"
fi
if grep -qF '等幅（JetBrains Mono）の主コンテンツ' "$guide_md" && grep -qF '最小サイズは `sm` 14px' "$guide_md"; then
    ok "guide: 等幅の主コンテンツの最小は 14px"
else
    ng "guide: 等幅の主コンテンツの最小 14px の記述が無い"
fi
if grep -qF '`:root` と子孫（`.scroll` や `*`）の**両方に同じ指定**を書く' "$guide_md" && grep -qF ':root, .scroll { scrollbar-width: thin;' "$guide_md"; then
    ok "guide: §10 はページ全体のバーも対象で、:root と子孫の両方に同じ指定"
else
    ng "guide: §10 のページ全体のバー（:root と子孫の両方）の記述が無い"
fi
if grep -qF 'Light `0 1px 2px rgb(0 0 0 / 6%)`、Dark `0 1px 2px rgb(0 0 0 / 40%)`' "$guide_md"; then
    ok "guide: --shadow-modal は Light 6%・Dark 40%"
else
    ng "guide: --shadow-modal の Light / Dark の値が無い"
fi

if grep -qF '| `--surface-border` | （なし。Light は枠なし） | `rgba(255, 255, 255, .08)` |' "$guide_md" \
    && grep -qF '| `--surface-highlight` | （なし。Light は変更なし） | `rgba(255, 255, 255, .04)` |' "$guide_md" \
    && grep -qF '| `--surface-soft` | （なし。Light は変更なし） | `rgba(20, 20, 18, .55)` |' "$guide_md" \
    && grep -qF '| `--surface-soft-border` | （なし） | `rgba(255, 255, 255, .10)` |' "$guide_md" \
    && grep -qF '| `--surface-soft-highlight` | （なし） | `rgba(255, 255, 255, .05)` |' "$guide_md" \
    && grep -qF -- '- Dark の面は**三段**: (1) 浮かぶガラス' "$guide_md" \
    && grep -qF '**Dark は、枠なしの一色の面を使わない。**' "$guide_md" \
    && grep -qF '`border: 1px solid var(--surface-border)`' "$guide_md" \
    && grep -qF '`box-shadow: inset 0 1px 0 var(--surface-highlight)`' "$guide_md" \
    && grep -qF 'ガラスの縁（`rgba(255, 255, 255, 0.18)`）より弱く、ガラスのほうが手前に見える差を残す' "$guide_md" \
    && grep -qF '行には縁を付けない。行のホバー `#262624`・選択 `#2a2a2a` は値も変えない' "$guide_md" \
    && grep -qF 'この不透明のモーダルにも縁 `--surface-border` とハイライト `--surface-highlight` を付ける' "$guide_md" \
    && grep -qF '### ソフトガラスと不透明（Dark の普通の内容の面）' "$guide_md" \
    && grep -qF 'backdrop-filter: blur(20px) saturate(1.4);' "$guide_md" \
    && grep -qF '浮かぶガラスより濃く、縁も弱い（塗り `.55` は `.42` より濃く、縁 `.10` は `.18` より、ハイライト `.05` は `.28` より弱い）。影（`box-shadow` の落ち影）は浮かぶガラスだけで、ソフトガラスには付けない' "$guide_md" \
    && grep -qF '一覧・カード・パネルを不透明にしない' "$guide_md" \
    && grep -qF '`@supports not (backdrop-filter: blur(1px))` で `#1c1c1a` に `--surface-border` と `--surface-highlight` を付けた形に落とす' "$guide_md"; then
    ok "guide: Dark の面は三段（ソフトガラス .55・縁 .10・ハイライト .05・影なし／不透明 .08・.04）、枠なしの一色にしない・行には付けない・不透明は文字が詰まった面だけ"
else
    ng "guide: Dark の面の三段（ソフトガラス・不透明・縁とハイライト）の記述が表・本文に無い"
fi

# ソフトガラス上の文字のコントラスト: 地の光のいちばん明るいところ（右上の光の中心 #212121）に rgba(20, 20, 18, .55) を重ねた合成後の背景色で測る。選択行は #2a2a2a の上の --mute-on-soft（--mute 85% + --ink 15% = #9c9c9f）。
# 書いてある合成色・比が計算と一致し、--ink 7:1 以上・--mute 4.5:1 以上を満たすこと（足りなければ濃さを上げる）
soft_contrast=$(awk 'function lin(v){v/=255; return v<=0.03928 ? v/12.92 : ((v+0.055)/1.055)^2.4}
    function lum(r,g,b){return 0.2126*lin(r)+0.7152*lin(g)+0.0722*lin(b)}
    function cr(a,b){if(a<b){t=a;a=b;b=t} return (a+0.05)/(b+0.05)}
    function comp(fg,bg,al){return int(al*fg+(1-al)*bg+0.5)}
    BEGIN{al=0.55; r=comp(20,33,al); g=comp(20,33,al); b=comp(18,33,al); l=lum(r,g,b)
      printf "#%02x%02x%02x %.2f %.2f %.2f\n", r,g,b, cr(lum(255,255,255),l), cr(lum(139,139,142),l), cr(lum(156,156,159),lum(42,42,42))}')
if [[ "$soft_contrast" == "#1a1a19 17.42 5.13 5.24" ]] \
    && grep -qF '`#1a1a19` で、`--ink` 17.42:1・`--mute` 5.13:1' "$guide_md" \
    && grep -qF '`--mute-on-soft` `#9c9c9f` は 5.24:1' "$guide_md" \
    && grep -qF '`--ink` 7:1 以上・`--mute` 4.5:1 以上' "$guide_md" \
    && awk -v c="$soft_contrast" 'BEGIN{split(c,a," "); exit !(a[2]>=7 && a[3]>=4.5 && a[4]>=4.5)}'; then
    ok "guide: ソフトガラス .55 の上のコントラスト（光の中心 #212121 の合成後 #1a1a19 で --ink 17.42:1 ≥ 7・--mute 5.13:1 ≥ 4.5・選択行 #2a2a2a の上の --mute-on-soft 5.24:1 ≥ 4.5）が計算と一致"
else
    ng "guide: ソフトガラス上のコントラスト（計算: ${soft_contrast}）が guide の記述と一致しない、または --ink 7:1・--mute 4.5:1 に届かない"
fi

# --- 5. アプリ画面（文字 5 段・形・枠・フォーカス・無効）---
# 候補レシピは、ガイドどおりのアプリ画面では 0 件、旧値の画面では拾う
for spec in '1[0127-9]|アプリ画面の 5 段の外の px・700 以上' '(button|\.btn)|ピルでないボタン角' '(card|table|subnav|banner)|カード・表の 1px 枠' 'var\(--ring\)|--ring だけのフォーカス指定' 'disabled[^{}]*|disabled の opacity .5'; do
    marker=${spec%|*} label=${spec##*|}
    check_hits "アプリ画面レシピ: ガイドどおりの画面は拾わない（${label}）" "$marker" "$FX/pass-app-type-steps.html"   nohit
    check_hits "アプリ画面レシピ: 旧値の画面を拾う（${label}）"             "$marker" "$FX/finding-app-legacy.html"     hit
done

# 基準の行: 名前の行 $1 に、残りの断片がすべて含まれること
row_has() {
    local id="$1" row part
    shift
    row=$(grep -m1 "^| $id |" "$CRITERIA")
    for part in "$@"; do
        if [[ "$row" != *"$part"* ]]; then ng "$id の行に $part が無い"; return; fi
    done
    ok "$id の行に指定の値がある"
}
row_has T3 '22px / 600' '16px / 600' '15px / 600' '14px / 400' '13px / 400'
if grep -m1 '^| T3 |' "$CRITERIA" | grep -qF '13px、15px'; then
    ng "T3: アプリ画面で準拠の 13px、15px を違反例にしている"
else
    ok "T3: 13px、15px を違反例にしていない"
fi
row_has C3 '`2px solid`' '`3px solid`' '`outline-offset: -1px`'
row_has S1 '16px' 'ピル' '`999px`'
row_has S3 '枠なし' '`--line-soft`'
row_has O7 '`--surface-sel`' 'opacity .4' '`aria-busy="true"`' '2.5:1'
row_has O10 '36×20' '`3px solid var(--focus)`' 'base 16'
row_has I3 '`#1c1c1a`' '23.5%' '`rgba(255, 255, 255, 0.18)`'
row_has T4 '35〜45 字'
if grep -qF '| ページタイトル | 22px / 600 |' "$guide_md" && grep -qF '| 節・カードの題 | 16px / 600 |' "$guide_md" \
    && grep -qF '| 項目名・ナビ・ボタン | 15px / 600 |' "$guide_md" && grep -qF '| 本文 | 14px / 400 |' "$guide_md" \
    && grep -qF '| 説明・チップ・表の見出し | 13px / 400 |' "$guide_md"; then
    ok "guide: アプリ画面の文字 5 段の表がある"
else
    ng "guide: アプリ画面の文字 5 段の表が無い"
fi

# 白い資料・写真・映像の上で不透明にする浮かぶガラスの一覧には、フローティングツールバーも入る（brand-guide PR #106）。
# guide の「ガラス」と「ソフトガラスと不透明」の 2 か所・C10 の違反例・C11 の検出レシピの注記。
# 浮かぶガラスそのものの列挙（三段の説明・検出レシピ・SKILL.md の要約）にも入る。抜けるとツールバーのガラスを C13 の違反にする。
missing_toolbar=$(grep -HnE 'モーダル・トースト($|[^・])|モーダルとトーストは' "$guide_md" "$CRITERIA" \
    "$DOTFILES_DIR"/.claude/skills/ousiass-design-{guide,check}/SKILL.md \
    "$DOTFILES_DIR"/.codex/skills/ousiass-design-{guide,check}/SKILL.md | grep -vF -e '要約の取り込み時点' | cut -d: -f1,2)
if [[ -z "$missing_toolbar" ]]; then
    ok "浮かぶガラスの列挙はどれもフローティングツールバーまで挙げる"
else
    ng "浮かぶガラスの列挙にフローティングツールバーが無い: $missing_toolbar"
fi
opaque_list='浮かぶガラス（ポップオーバー・トースト・上のバー・ナビ・フローティングツールバー）'
recipe_note=$(grep -m1 '^# ↑ C11 の候補' "$CRITERIA")
c10_row=$(grep -m1 '^| C10 |' "$CRITERIA")
if [[ "$(grep -cF -- "$opaque_list" "$guide_md")" == 2 && "$recipe_note" == *"$opaque_list"* \
    && "$c10_row" == *'写真・映像・白い資料の上のポップオーバー・トースト・上のバー・ナビ・フローティングツールバーがガラスのまま'* ]]; then
    ok "guide・C10・C11 レシピ: 不透明にする浮かぶガラスの一覧にフローティングツールバーがある"
else
    ng "guide・C10・C11 レシピ: 不透明にする浮かぶガラスの一覧にフローティングツールバーが無い"
fi
# 「不透明は文字が詰まった面だけ」には、白い資料などの上に浮かぶものは例外、が併記される。
opaque_exception='下が写真・映像・白い資料になりうる画面で浮かぶものは例外で、不透明'
for id in C10 C13; do row_has "$id" "$opaque_exception"; done
for runtime in .claude .codex; do
    if grep -qF "不透明は文字がびっしり詰まった面だけ（${opaque_exception}）" "$DOTFILES_DIR/$runtime/skills/ousiass-design-check/SKILL.md"; then
        ok "$runtime の check SKILL.md: 不透明の要約に浮かぶものの例外がある"
    else
        ng "$runtime の check SKILL.md: 不透明の要約に浮かぶものの例外が無い"
    fi
done
# 見出し: サイズはアプリ画面なら 5 段。仕様テンプレの見出し例に 5 段のトークンがある。行間・行長は「行間と行長」の節にまとめる。
# macOS の awk は UTF-8 ロケールだと == を照合順で比べ、別の日本語見出しが一致しうるので、LC_ALL=C でバイト比較にする。
section() { LC_ALL=C awk -v h="### $1" '$0 == h {f=1; next} /^##/ {f=0} f' "$guide_md"; }
# pipefail 下で grep -q へ直接つなぐと、早期終了の SIGPIPE で偽 FAIL になりうるので、いったん変数に取る。
size_section=$(section '見出しタグと表示サイズ（独立して指定する）')
if [[ "$size_section" == *'アプリ画面は 5 段（22/16/15/14/13）'* ]]; then
    ok "guide: 見出しのサイズの説明にアプリ画面の 5 段がある"
else
    ng "guide: 見出しのサイズの説明にアプリ画面の 5 段が無い"
fi
spec_md="$DOTFILES_DIR/.claude/skills/ousiass-design-guide/templates/spec-section.md"
if grep -qE '^\| <例: [^|]+> \|[^|]+\| <例: `--app-title`' "$spec_md" \
    && grep -qE '^\| <例: [^|]+> \|[^|]+\| <例: `--app-section`' "$spec_md"; then
    ok "仕様テンプレ: 見出しの例に --app-title・--app-section がある"
else
    ng "仕様テンプレ: 見出しの例に --app-title・--app-section が無い"
fi
leading=$(section '行間と行長')
weight=$(section 'ウェイト')
if [[ "$leading" == *'行間 1.8 前後'* && "$leading" == *'全角 35〜45 字'* \
    && -n "$weight" && "$weight" != *'行間 1.8'* && "$weight" != *'行長'* ]]; then
    ok "guide: 行間・行長は「行間と行長」の節にあり、ウェイトの節には無い"
else
    ng "guide: 行間・行長が「行間と行長」の節にまとまっていない"
fi

# --- 6. 入力欄の枠 --border-field ---
check_hits "C14 CSS レシピ: --border / --stroke の入力欄を拾う"          '(input|textarea|select|fld)' "$FX/finding-input-border.html"      hit
check_hits "C14 CSS レシピ: --border-field の入力欄とページの区切りは拾わない" '(input|textarea|select|fld)' "$FX/pass-input-border-field.html" nohit
got=$(run_recipe '(input|textarea|select|fld)' "$FX/finding-input-border.html")
if [[ "$got" == 11 ]]; then
    ok "C14 CSS レシピ: 要素・.fld・検索欄・-input/-select クラス・type 属性・論理プロパティ・--color-border・タグ欄の 11 行を拾う"
else
    ng "C14 CSS レシピ: 期待 11 行 / hit=$got"
fi
check_hits "C14 Tailwind レシピ: border-border の input を拾う"          '<(input|select|textarea)' "$FX/finding-input-border.html"      hit
check_hits "C14 Tailwind レシピ: border-border-field の input は拾わない" '<(input|select|textarea)' "$FX/pass-input-border-field.html" nohit
check_hits "C14 定義値レシピ: 指定外の --border-field を拾う"            '--border-field[[:space:]]*:' "$FX/finding-input-border.html"      hit
check_hits "C14 定義値レシピ: #86868a / #6b6b6e の定義は拾わない"        '--border-field[[:space:]]*:' "$FX/pass-input-border-field.html" nohit

row_has C2 '`--border-field`'
row_has C14 '検索・テキスト・テキストエリア・select' '`--border-field`' '`#86868a`' '`#6b6b6e`' '`--stroke`' '🟠'
row_has O7 '`--border-field`' 'hover で `--mute`' 'focus-visible は `--focus` リング' 'エラーは枠 `--danger`' 'disabled は .4' 'C14'

field_desc='入力欄（検索・テキスト・テキストエリア・select）の枠。Light 白3.63/bone3.32/選択地3.04、Dark surface3.21/地3.63'
if grep -qF '| `--border` | `#e7e7e5` | `#2a2a2a` | ページの区切り（入力欄・カード・表・サブナビ・バナーには使わない） |' "$guide_md" \
    && grep -qF "| \`--border-field\` | \`#86868a\` | \`#6b6b6e\` | ${field_desc} ![" "$guide_md" \
    && grep -qF '](border-field-swatch.svg) |' "$guide_md"; then
    ok "guide: 色の表の --border（ページの区切り）と --border-field（色見本つき）の 2 行"
else
    ng "guide: 色の表の --border / --border-field の行が指定どおりでない"
fi
if grep -qxF ':root{--border-field:#86868a}' "$guide_md" && grep -qxF '[data-theme=dark]{--border-field:#6b6b6e}' "$guide_md"; then
    ok "guide: --border-field の Light / Dark の定義"
else
    ng "guide: --border-field の :root / dark の定義が無い"
fi
if grep -qF -- '- **入力欄の状態**: 枠 `--border-field`、hover で `--mute`、focus-visible は `--focus` リング、エラーは枠 `--danger`、disabled は .4' "$guide_md"; then
    ok "guide: 入力欄の状態の文"
else
    ng "guide: 入力欄の状態の文が無い"
fi

# 行の中で編集させる入力欄だけは枠が --mute（C14 の指摘にしない）。ふつうの入力欄の --border は指摘のまま
row_sentence='入力欄は選択中・ホバー中の行の上に置かない。行の中で編集させるときだけ、枠を --mute にする（#2a2a2a 上で 4.22:1）'
if grep -qF -- "disabled は .4。${row_sentence}" "$guide_md" \
    && grep -qF -- "$row_sentence" "$DOTFILES_DIR/.claude/skills/ousiass-design-guide/SKILL.md" \
    && grep -qF -- "$row_sentence" "$DOTFILES_DIR/.codex/skills/ousiass-design-guide/SKILL.md"; then
    ok "guide: 行の中で編集させる入力欄の文"
else
    ng "guide: 行の中で編集させる入力欄の文が無い"
fi
row_has C14 '行の中で編集させる入力欄の枠が `--mute` のときは指摘しない' '`#2a2a2a` 上で 4.22:1' '行の外の入力欄の通常時の枠には、この例外を当てない' 'hover の `--mute`・focus の `--focus`・エラーの `--danger` は入力欄の状態の色で、指摘しない'
# 行内編集の入力欄は --border-field のままでも指摘（Dark の #2a2a2a 上で 3:1 に届かない）
row_has C14 '行の中で編集させる入力欄の枠が `--mute` でなければ指摘する' '2.70:1' '`--border-field` なら準拠（行の中で編集させる入力欄を除く）'
# 固定 SHA の正本はタグ欄の外枠も --border-field
row_has C14 'タグ欄（chips input）の外枠も同じ'
if grep -qF 'タグ入力（chips: `--accent-soft` + border + `--r-full`・欄の外枠は `--border-field`・hover で `--mute`・中の入力は枠なし' "$guide_md"; then
    ok "guide: タグ欄の外枠は --border-field"
else
    ng "guide: タグ欄の外枠が --border-field であることの記述が無い"
fi
check_hits "C14 CSS レシピ: 行の中で編集させる入力欄の --mute は拾わない" '(input|textarea|select|fld)' "$FX/pass-input-row-edit-mute.html" nohit
got=$(run_recipe '(input|textarea|select|fld)' "$FX/finding-input-row-edit.html")
if [[ "$got" == 1 ]]; then
    ok "C14 CSS レシピ: 行の編集欄と並ぶ、ふつうの入力欄の --border の 1 行だけを拾う"
else
    ng "C14 CSS レシピ: 期待 1 行 / hit=$got"
fi
# 表の HEX からコントラストを計算し、説明の数値と一致すること
field_row=$(grep -m1 '^| `--border-field` |' "$guide_md")
field_hex=$(printf '%s\n' "$field_row" | grep -oE '#[0-9a-f]{6}' | head -2 | tr '\n' ' ')
field_contrast=$(awk -v hex="$field_hex" 'function lin(v){v/=255; return v<=0.03928 ? v/12.92 : ((v+0.055)/1.055)^2.4}
    function h(s){return (index("0123456789abcdef",substr(s,1,1))-1)*16+index("0123456789abcdef",substr(s,2,1))-1}
    function lum(c){return 0.2126*lin(h(substr(c,2,2)))+0.7152*lin(h(substr(c,4,2)))+0.0722*lin(h(substr(c,6,2)))}
    function cr(x,y,a,b){a=lum(x); b=lum(y); if(a<b){t=a;a=b;b=t} return (a+0.05)/(b+0.05)}
    BEGIN{split(hex,c," "); if(c[1]=="" || c[2]=="") exit
      printf "%.2f %.2f %.2f %.2f %.2f\n", cr(c[1],"#ffffff"), cr(c[1],"#f5f5f4"), cr(c[1],"#ebebea"), cr(c[2],"#1c1c1a"), cr(c[2],"#0e0e0e")}')
if [[ "$field_contrast" == "3.63 3.32 3.04 3.21 3.63" && "$field_row" == *"$field_desc"* ]]; then
    ok "guide: --border-field のコントラスト（白・bone・選択地 / surface・地）が HEX の計算と一致"
else
    ng "guide: --border-field のコントラスト（計算: ${field_contrast}）が記述と一致しない"
fi

# split 版の A グループは C 節の全 ID を含む
c_max=$(grep -oE '^\| C[0-9]+ \|' "$CRITERIA" | grep -oE '[0-9]+' | sort -n | tail -1)
if grep -qF "| A | 色 | C1〜C${c_max}、" "$DOTFILES_DIR/.claude/skills/ousiass-design-check-split/SKILL.md"; then
    ok "check-split: A グループが C1〜C${c_max}"
else
    ng "check-split: A グループが C1〜C${c_max} になっていない"
fi

# --border を入力欄の枠とする旧記述が残っていないこと
if stale=$(grep -rnE '`--border` は入力欄の枠|入力欄の枠・ページの区切り|入力欄の枠は `--border`' "$DOTFILES_DIR"/.{claude,codex}/skills/ousiass-design-*); then
    ng "--border を入力欄の枠とする旧記述がある: $(printf '%s' "$stale" | cut -d: -f1,2 | tr '\n' ' ')"
else
    ok "--border を入力欄の枠とする旧記述が無い"
fi

# 固定 SHA は入力欄の枠 --border-field を持つ版（brand-guide PR #108 のマージコミット）。
# 古い版に戻ると、下の「例外なしでガイドが正」が C14・O7 と食い違う。
border_field_pin=151d5158e6e385cd3de35bbcadfc1eb865937a86
if [[ "$guide_full" == "$border_field_pin" && "$check_full" == "$border_field_pin" ]]; then
    ok "基準の固定 SHA は --border-field を持つ brand-guide PR #108 のマージコミット"
else
    ng "基準の固定 SHA が brand-guide PR #108 のマージコミットでない (guide=$guide_full check=$check_full)"
fi

# 固定 SHA と公開ページに --border-field があるので、要約をガイドより優先する例外は残さない
if stale=$(grep -rnE '追いつくまで|より先に反映|例外の 3 点' "$DOTFILES_DIR"/.{claude,codex}/skills/ousiass-design-*); then
    ng "公開ページより要約を正とする例外の注記が残っている: $(printf '%s' "$stale" | cut -d: -f1,2 | tr '\n' ' ')"
else
    ok "公開ページより要約を正とする例外の注記が無い"
fi

if [[ $fail -ne 0 ]]; then
    echo "ousiass design check のテストに失敗した" >&2
    exit 1
fi
echo "OK: ousiass design check tests"
