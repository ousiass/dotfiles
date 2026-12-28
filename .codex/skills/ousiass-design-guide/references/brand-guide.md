# Ousiass UI デザインガイド 要約

正は brand-guide。本ファイルはその要約であり、食い違ったらガイドが正。

- 公開ページ: https://ousiassllc.github.io/brand-guide/ （トークン可視化: `tokens-preview.html`）
- リポジトリ: `ousiassllc/brand-guide`
- 要約の取り込み時点: `151d515`（フル SHA `151d5158e6e385cd3de35bbcadfc1eb865937a86`。brand-guide main、PR #108 のマージコミット）。反映範囲は、既存要約の `622ea73` 時点に加え、見出しタグと表示サイズの分離（§2）、`--mute` の Light/Dark 分離（§1）、スクロールバー（§10）。ダーク背景（純黒 #000 を使わない）・スイッチ・スライダーも反映済み。ダークのページ背景（インク `--page` `#0e0e0e` の上に光・フェード・粒を重ねる）とガラス（ナビ・上のバー・ポップオーバー・モーダル・トースト）は brand-guide `ff36156` の「4. ダークのページ背景とガラス」の公開値に合わせた。`--mute-on-soft`（`#soft-ripple`）と Dark の `--shadow-modal`（`#layers`）も同 `ff36156` の公開値で、ページ全体のスクロールバー（§10）と等幅の主コンテンツの最小 14px（§2）は公開ページ（`#scrollbar` `#typography`）の記載。不透明面（`--surface` `--row-hover` `--accent-soft`）は `ff36156` の公開値。Dark の面の三段のうち、ソフトガラス `--surface-soft` / `--surface-soft-border` / `--surface-soft-highlight` と不透明の面の縁 `--surface-border` / `--surface-highlight` は `ff36156` の公開値。PR #106 の反映: Dark のトースト（静止見本を含む）はガラス・下が写真・映像・白い資料になりうる浮かぶガラスは不透明の `--surface`・中立のステータスピル（`.pill.neu`）・状態色ピルの枠 40%・Nefos 製品の枠つきアイコン共通枠・日本語の行長・無効状態の補助テキスト。アプリ UI の文字 5 段・角丸と余白・枠なしのカード・フォーカスリング・部品の状態は `a62ffb8` の `#app-ui` `#typography` `#focus` `#states` の公開値。PR #108 の反映: 入力欄専用の枠トークン `--border-field`・`--border` はページの区切りだけ・入力欄の状態（選択中・ホバー中の行の上に置かない決まりを含む）
- 固定 SHA の正本（食い違ったら正本が優先）:
  - 文字・見出し: `index.html#typography` / `tokens-preview.html#heading-compact`
  - スクロールバー: `index.html#scrollbar` / `tokens-preview.html#scrollbar`
  - アプリ画面・フォーカス・部品の状態: `index.html#app-ui` / `#typography` / `#focus` / `#states`（tokens-preview の表説明「本文 15・行ホバー `--surface-sel`」とソート見出し「SemiBold 12」は `#app-ui` と食い違う。`#app-ui` が正）
  - ソース: https://github.com/ousiassllc/brand-guide/blob/151d5158e6e385cd3de35bbcadfc1eb865937a86/index.html ・ `.../tokens-preview.html`（同じ SHA）
- ガイドの README は「確定（2026-11-05）」と表記している（一部は推奨案）。値の確定状況はページ上の表記が正

全プロダクト共通。ライト / ダークの両方が必須。UI はほぼ無彩色で、静かで余白の多い画面を基本にする。
**ガイドにない部品・値・モーションは使わない。** 必要なら先にガイドへ追加する。プロダクト専用ウィジェットは案件ガイドで定義し、共通ガイドに発明しない。

## 1. 色

### コアトークン

| トークン | Light | Dark | 用途 |
|---|---|---|---|
| `--ink` | `#050505` | `#ffffff` | 文字・ロゴ・主要アイコン |
| `--page` | （なし。Light は `--bone`） | `#0e0e0e` | Dark のページ地のインク。この上に光・フェード・粒を重ねる（下記「ダーク背景」） |
| `--bone` | `#f5f5f4` | `#141413` | Light のページ背景。Dark ではソリッドが要るところ（コントラスト計算など）だけ。Dark のページ地・面の塗りには使わない |
| `--mute` | `#6b6b6e` | `#8b8b8e` | 補助テキスト・キャプション（`--bone` / `--surface` 上で AA 4.5:1 以上。本文の長文には使わない）。スクロールバー thumb の基準色でもある（§10） |
| `--surface` | `#ffffff` | `#1c1c1a` | カード・パネル（不透明） |
| `--row-hover` | `#f5f5f4` | `#262624` | 行の形の選択肢（一覧・表の行・フォルダ選択・スキル選択）のホバー |
| `--surface-sel` | `#ebebea` | `#2a2a2a` | 選択中の項目・静かなボタン・入れ子パネル・インラインアラートの面 |
| `--border` | `#e7e7e5` | `#2a2a2a` | ページの区切り（入力欄・カード・表・サブナビ・バナーには使わない） |
| `--border-field` | `#86868a` | `#6b6b6e` | 入力欄（検索・テキスト・テキストエリア・select）の枠。Light 白3.63/bone3.32/選択地3.04、Dark surface3.21/地3.63 ![--border-field の色見本](border-field-swatch.svg) |
| `--line-soft` | `color-mix(in srgb, var(--accent) 6%, transparent)` | 同左 | 表・一覧の行区切り、浮かぶ面（モーダル・ドロップダウン・ポップオーバー・スナックバー）の 1px 枠 |
| `--surface-border` | （なし。Light は枠なし） | `rgba(255, 255, 255, .08)` | Dark の不透明の面（ターミナル・ログ・コード・長い表・メール本文など文字がびっしり詰まった面と、白い中身の上のモーダル。塗りは `--surface` `#1c1c1a` のまま）の縁。ガラスの縁（`rgba(255, 255, 255, 0.18)`）・ソフトガラスの縁（`.10`）より弱い。行には付けない |
| `--surface-highlight` | （なし。Light は変更なし） | `rgba(255, 255, 255, .04)` | 同じ面の上辺のハイライト（`box-shadow: inset 0 1px 0 var(--surface-highlight)`） |
| `--surface-soft` | （なし。Light は変更なし） | `rgba(20, 20, 18, .55)` | Dark のソフトガラス（一覧・カード・設定のパネルなど普通の内容の面）の塗り。`backdrop-filter: blur(20px) saturate(1.4)`。浮かぶガラス（`.42`）より濃い |
| `--surface-soft-border` | （なし） | `rgba(255, 255, 255, .10)` | ソフトガラスの縁（`1px solid`）。浮かぶガラスの縁（`.18`）より弱い |
| `--surface-soft-highlight` | （なし） | `rgba(255, 255, 255, .05)` | ソフトガラスの上辺のハイライト（`box-shadow: inset 0 1px 0 var(--surface-soft-highlight)`） |
| `--accent` | `#050505` | `#f5f5f4` | 主ボタン・リンク・選択状態（インク色そのもの） |
| `--accent-soft` | `#e7e7e5` | `#2a2a2a` | 行の選択中（Dark は `#2a2a2a`）。二次ボタン・ドロップダウン項目など単体コントロールのホバーも `--accent-soft` |
| `--focus` | `#4a72d0` | `#60a5fa` | フォーカスリング（プリズム blue を薄く借用） |

```css
:root{--border-field:#86868a}
[data-theme=dark]{--border-field:#6b6b6e}
```

`--mute` は Light / Dark で値が異なる。キャプション・補助用。通常テキストとして AA 4.5:1（`--bone` / `--surface` 上）を満たす。`--accent-soft`（ホバー・選択）の上、Dark の `--row-hover` `#262624` の上の補助文字は `--ink` か `--mute-on-soft` にする。Light の `--surface-sel` の上の 13px の補助文字も `--mute-on-soft`（`--mute` は 4.45:1）。`--mute` のまま置かない（`--accent-soft` 上は Light 4.29:1 / Dark 4.22:1、Dark の `--row-hover` 上は 4.46:1 で AA に届かない）。`--mute-on-soft` の定義は `color-mix(in srgb, var(--mute) 85%, var(--ink))`（新しい HEX は作らない。目安は Light `#5c5c5e` / Dark `#9c9c9f`。公開ページ `index.html#soft-ripple`）。`--bone` / `--surface` 上の通常の `--mute` は変えない。

### 行・選択肢のホバーと選択

- 行の形で並ぶ選択肢（一覧・表の行、フォルダ選択、スキル選択、選択肢ボタンの一覧）: ホバーは `--row-hover`、選択中は `--accent-soft`。Dark は不透明面 `#1c1c1a` → ホバー `#262624` → 選択 `#2a2a2a` の 3 段を保ち、ホバーと選択を同じ色にしない
- 二次ボタン・ドロップダウン項目など単体コントロールのホバーは、今までどおり `--accent-soft`
- Light の `--row-hover` の値は変えない（`#f5f5f4`）。もともと Light のホバーが `--accent-soft` だった既存アプリは、Light の `--row-hover` を `var(--accent-soft)` に合わせてよい（Light の見た目は今のままで Dark だけホバーが `#262624` になる）

フォーカスリング（`index.html#focus`。色は `--focus`、`outline` で描く）:

- 入力系（input / textarea / select / タグ欄）: `outline: 2px solid var(--focus); outline-offset: -1px`（`border-color` も `--focus`）
- ボタン・アイコンボタン・スイッチ・チェック・ラジオ・スライダー: `outline: 3px solid var(--focus); outline-offset: 2px`
- テキストリンク等の既定の `:focus-visible`: 2px・offset 2px
- ドロップダウンの項目（ボタンで作っても）: `:focus-visible` のときだけ 2px・offset 2px（`#proposals`）
- `--ring`（`--focus` の 40%）を単独の目印にしない（Light 約 1.6:1 で非テキスト 3:1 に届かない）

### 状態色（くすませた無彩色寄り）

| トークン | Light | Dark | 用途 |
|---|---|---|---|
| `--success` | `#3d5c4a` | `#8fafa0` | 完了・成功 |
| `--warning` | `#7a6a3a` | `#c4b87a` | 注意 |
| `--danger` | `#7a4545` | `#c49a9a` | エラー・破壊的操作 |
| `--info` | `#4a5a6a` | `#9aabbc` | お知らせ |

ステータスのピル・バッジ: 文字 `var(--状態)`・枠 `color-mix(in srgb, var(--状態) 40%, transparent)`・地 `color-mix(in srgb, var(--状態) 10%, transparent)`・`--r-full`。使える色相は上記 4 トークンだけ（ピンク・ローズ等は禁止）。中立（下書き・未導入など状態色を持たない）のステータスピルは、地 `--surface-sel`・文字 `--mute-on-soft`・`--r-full`・縁なし（見本 `.pill.neu`）。状態色のピル（文字 `var(--状態)`・枠 40%・地 10%）とは別の形。

状態はアイコン＋文言＋状態色で伝える。色だけで意味を伝えない。鮮やかな原色は使わない。

### プリズム（キービジュアル専用）

`--prism-violet` `#8b6ad4`/`#a78bfa` → `--prism-blue` `#4a72d0`/`#60a5fa` → `--prism-cyan` `#3aaaba`/`#22d3ee` → `--prism-green` `#3d9a7a`/`#34d399` → `--prism-yellow` `#b8a24a`/`#fbbf24`（Light/Dark）。

- 使ってよいのはロゴ・ヒーロー・キービジュアルだけ
- ボタン・リンク・入力欄・バッジ・チャート・モーションには使わない
- 唯一の例外: フォーカスリングで blue を薄く借りる（`--focus`）

### ダーク背景（ページの地）

- 地は `--page` = `#0e0e0e` のインクの上に **5 枚**を重ねる。動きなし・`pointer-events: none`・内容より下
  ```css
  /* 右上の光 */
  top: -33%; right: -25%; width: 120vh; height: 120vh;
  border-radius: 50%; filter: blur(64px); opacity: .18;
  background: radial-gradient(circle at center, rgba(245, 245, 244, .45), transparent 60%);
  /* 左下の光 */
  bottom: -33%; left: -25%; width: 100vh; height: 100vh;
  border-radius: 50%; filter: blur(64px); opacity: .10;
  background: radial-gradient(circle at center, rgba(245, 245, 244, .4), transparent 65%);
  /* 上のフェード */
  left: 0; right: 0; top: 0; height: 40px;
  background: linear-gradient(to bottom, rgba(14, 14, 14, .85), transparent);
  /* 下のフェード */
  left: 0; right: 0; bottom: 0; height: 48px;
  background: linear-gradient(to top, rgba(14, 14, 14, .9), transparent);
  /* 粒: SVG feTurbulence fractalNoise baseFrequency 0.9 numOctaves 2 stitchTiles stitch
     + feColorMatrix 0 0 0 0 1 / 0 0 0 0 1 / 0 0 0 0 1 / 0 0 0 0.7 0 */
  inset: 0; mix-blend-mode: overlay; opacity: .13; background-size: 160px 160px;
  ```
- 5 枚は 1 つのコンテナ（`position: fixed; inset: 0; overflow: hidden; pointer-events: none`）にまとめ、内容はその上に重ねる。`z-index: -1` にして body / html の背景の裏に隠れる形にしない
- 地は斜めグラデ 1 枚にしない。ベタの 1 色（光なし）にもしない。`#000` / `#000000` / `#050505` の 1 色も使わない。動き・格子・点・しまは入れない。ほぼ無彩色のまま。色のたまりや写真をアプリ全体の背景にしない
- **光を隠さない**: 画面全体を不透明の面で埋めない。光が見える端の余白かすき間を残す（ページの端・カード同士の間・ナビとの間など）
- Dark の面は**三段**: (1) 浮かぶガラス（ナビ・上のバー・ポップオーバー・モーダル・トースト・フローティングツールバー。下の「ガラス」）、(2) ソフトガラス（一覧・カード・設定のパネルなど普通の内容の面。下の「ソフトガラスと不透明」）、(3) 不透明（`--surface` ダーク `#1c1c1a`。ターミナル・ログ・コード・長い表・メール本文など文字がびっしり詰まった面と、白い中身の上のモーダル）。行ホバーは `--row-hover` ダーク `#262624`、選択中は `--accent-soft` ダーク `#2a2a2a` のまま
- **Dark は、枠なしの一色の面を使わない。** ソフトガラスは縁 `--surface-soft-border` とハイライト `--surface-soft-highlight`、不透明（ターミナル・ログ・コード・長い表・メール本文など文字がびっしり詰まった面と、白い中身の上のモーダル）は縁 `border: 1px solid var(--surface-border)`（`--surface-border` = `rgba(255, 255, 255, .08)`）と上辺のハイライト `box-shadow: inset 0 1px 0 var(--surface-highlight)`（`--surface-highlight` = `rgba(255, 255, 255, .04)`）を付ける。ガラスの縁（`rgba(255, 255, 255, 0.18)`）より弱く、ガラスのほうが手前に見える差を残す。Light は変えない（枠なしのまま）
- 行には縁を付けない。行のホバー `#262624`・選択 `#2a2a2a` は値も変えない（ソフトガラスの上でも同じ。ソフトガラスは地と同じか少し暗いので、行は不透明の面の上より沈まない（実測: ソフトガラスの上の面との比 ホバー 1.19・選択 1.26。不透明の上は 1.13・1.19））
- 禁止: 面に `#141414` など旧値を使うこと、屈折で奥が歪む表現、緑がかった暗さ、写真を全体の背景にすること。ライトは変えない

### ガラス（ダークの浮かぶ面だけ）

- 対象は浮かぶ面: サイドバー（ナビ）・上のバー・ポップオーバー（ドロップダウン含む）・モーダル・トースト・フローティングツールバー。ナビと上のバーにはガラスを使う。一覧・カード・設定のパネルの面にはこの値を使わない（ソフトガラスにする。下の「ソフトガラスと不透明」）
  ```css
  background: rgba(20, 20, 18, 0.42);
  backdrop-filter: blur(28px) saturate(1.7);
  -webkit-backdrop-filter: blur(28px) saturate(1.7);
  border: 1px solid rgba(255, 255, 255, 0.18);
  box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.28), 0 12px 32px rgba(0, 0, 0, 0.35);
  ```
- ガラスは Dark だけの規定。Light は変えない。角丸は今のまま（部品ごとの `--r-*`）
- 浮かぶガラス（ポップオーバー・トースト・上のバー・ナビ・フローティングツールバー）の下が写真・映像・白い資料になりうる画面では、その部品を不透明の `--surface` `#1c1c1a`（縁 `--surface-border`・ハイライト `--surface-highlight`）にする。白い内容の上のモーダルと同じ扱い。ガラスの濃さを上げる・縁取りを足す・スクリムを敷く、はしない
- `backdrop-filter` が使えない環境では、不透明の `#1c1c1a`（`--surface`）にし、縁 `--surface-border` とハイライト `--surface-highlight` を付ける
- 白い内容（PDF・ドキュメント・淡いプレビュー）の上に開くモーダルは、ガラスにせず不透明の `#1c1c1a` にする（白が透けると面が中間グレーになり、`--mute` が AA を割る）。この不透明のモーダルにも縁 `--surface-border` とハイライト `--surface-highlight` を付ける
- ガラスの下でも文字が読めること（`--mute` を含め通常テキスト AA 4.5:1 以上）。白い下地の上の浮かぶガラス（`rgba(20, 20, 18, .42)` を `#ffffff` に重ねた色）では `--ink` が 2.74:1 しか出ず 7:1 に届かない。だから上の規定で不透明の `--surface` にする（`--ink` は `#1c1c1a` の上で 17.07:1）

### ソフトガラスと不透明（Dark の普通の内容の面）

- **ソフトガラス**: 一覧・カード・設定のパネルなど普通の内容の面。地と同じか少し暗い色味で、光が透けて縁が光る見え方にする（地より明るいグレーの板にしない）。浮かぶガラスより濃く、縁も弱い（塗り `.55` は `.42` より濃く、縁 `.10` は `.18` より、ハイライト `.05` は `.28` より弱い）。影（`box-shadow` の落ち影）は浮かぶガラスだけで、ソフトガラスには付けない
  ```css
  --surface-soft: rgba(20, 20, 18, .55);
  --surface-soft-border: rgba(255, 255, 255, .10);
  --surface-soft-highlight: rgba(255, 255, 255, .05);

  background: var(--surface-soft);
  backdrop-filter: blur(20px) saturate(1.4);
  -webkit-backdrop-filter: blur(20px) saturate(1.4);
  border: 1px solid var(--surface-soft-border);
  box-shadow: inset 0 1px 0 var(--surface-soft-highlight);
  ```
- `backdrop-filter` が使えない環境では、`@supports not (backdrop-filter: blur(1px))` で `#1c1c1a` に `--surface-border` と `--surface-highlight` を付けた形に落とす
- **不透明**（`--surface` `#1c1c1a`・縁 `--surface-border`・ハイライト `--surface-highlight`）を使うのは、ターミナル・ログ・コード・長い表・メール本文など文字がびっしり詰まった面と、白い中身の上のモーダル、下が写真・映像・白い資料になりうる浮かぶガラス（ポップオーバー・トースト・上のバー・ナビ・フローティングツールバー）だけ。一覧・カード・パネルを不透明にしない
- ソフトガラスの上の文字は、地の光のいちばん明るいところの上（合成後の背景色）で `--ink` 7:1 以上・`--mute` 4.5:1 以上。右上の光の中心 `#212121` に `rgba(20, 20, 18, .55)` を重ねると `#1a1a19` で、`--ink` 17.42:1・`--mute` 5.13:1（インクの上 `#0e0e0e` に重ねた `#111110` では 18.89:1・5.56:1）。選択行 `#2a2a2a` の上の `--mute-on-soft` `#9c9c9f` は 5.24:1（4.5:1 以上）

## 2. タイポグラフィ

| 用途 | フォント | CSS |
|---|---|---|
| 英字・UI 英語・日本語 | Sora + Noto Sans JP | `font-family: Sora, "Noto Sans JP", sans-serif` |
| コード・桁を揃える数値 | JetBrains Mono | `font-family: "JetBrains Mono", ui-monospace, monospace` |

フォントはすべて SIL OFL。OFL 以外は持ち込まない。

### サイズスケール（本文 16px 基準）

| トークン | px | 行間 | 用途（例） |
|---|---|---|---|
| `xs` | 12 | 1.6 | 注記・バッジ・補助（等幅の主コンテンツには使わない） |
| `sm` | 14 | 1.7 | 補足・表・ボタン小 |
| `base` | 16 | 1.8 | 本文・ボタン |
| `lg` | 18 | 1.7 | リード文・h4 |
| `xl` | 24 | 1.5 | h3 |
| `2xl` | 32 | 1.4 | h2 |
| `3xl` | 40 | 1.3 | h1・ヒーロー |

「用途（例）」は例示であり、タグとサイズの必須対応ではない（`h1` = 40 / `h2` = 32 / `h3` = 24 を強制しない）。サイズは上のスケールから、画面の役割に合わせて選ぶ。

**等幅（JetBrains Mono）の主コンテンツ**（ターミナル出力・ログ・コードビュー）の最小サイズは `sm` 14px（行間 1.7）。`xs` 12px は注記・バッジ・補助情報だけに使う。密度を理由に主面を 12px にしない（Light / Dark とも。`index.html#typography`）。

### アプリ画面の文字 5 段（`index.html#app-ui`）

管理画面・ダッシュボードなど操作が中心のアプリ画面は、上のスケールから自由に選ばず次の 5 段に寄せる。記事・ドキュメント・LP・ダイアログの長文は base 16 とサイズスケールのまま。

| 段 | サイズ / ウェイト | 行高 | 字間 | トークン | 色 |
|---|---|---|---|---|---|
| ページタイトル | 22px / 600 | 1.35 | .01em | `--app-title` | `--ink` |
| 節・カードの題 | 16px / 600 | 1.5 | .01em | `--app-section` | `--ink` |
| 項目名・ナビ・ボタン | 15px / 600 | 1.5 | .01em（ナビ・ボタンは 0） | `--app-item` | `--ink` |
| 本文 | 14px / 400 | 1.7 | .02em | `--app-body` | `--ink` |
| 説明・チップ・表の見出し | 13px / 400 | 1.6 | .02em | `--app-desc` | `--mute` |

- 小ボタンは 14 / 600。表のセルは 14 / 400（行高 1.5）、行の先頭のクリックできる名前は 15 / 600
- 14px は本文の段で、注記・ダイアログの補足・狭い設定の入力・legend・パンくず・題なしアラートにも使ってよい。サイドバー・パネルの小見出しは 13 / 400 `--mute`
- 12px などの中間サイズを主な段に使わない（12px は注記・バッジ・補助の等幅、11px Mono は通知バッジの数字、24px Mono はペアリングコードの例外）
- 5 段の外で定めのあるもの: ダイアログ・モーダルの題と設定画面の見出し付きカードの題は lg 18 / 600（`#dialog` `#settings-parts`）、ツールチップは 12px、入力欄の文字は base 16（狭い設定は 14 可・640px 以下は必ず 16。`#proposals`）、スイッチのラベルは 16 / 400、インラインアラートの題は sm 14 / 600
- 見出しタグとは独立（どのタグにどの段を当ててもよい）

### 見出しタグと表示サイズ（独立して指定する）

- HTML の見出しレベル（h1〜h6）は**文書の意味構造**、文字サイズは**視覚的な役割**。2 つは独立して指定でき、一対一の必須対応ではない
- **H1 は必須ではない**。H1 を置くためだけに大見出しを足さない。既存シェルに埋め込む画面など、H1 なしで h3 / h4 から始まるケースも許容する
- 小さく見せたいだけならタグは変えず、CSS でサイズを調整する。タグは読み上げ（見出しナビ）で自然な文書階層になるよう選ぶ
- 見出しレベルを飛ばす（例: h2 の次が h4）場合は、文脈上の理由があるか確認する。理由なく飛ばさない
- 全見出しを一律に縮小しない。サイズは既存スケール（12 / 14 / 16 / 18 / 24 / 32 / 40）から役割に合わせて選ぶ。アプリ画面は 5 段（22/16/15/14/13）
- スタイルは役割クラスで指定する（正本見本の `.pg-t`（ページ）/ `.sec-t`（セクション）/ `.cd-t`（カード））。ウェイト 600・字間・margin のリセットも役割クラス側に置き、`h3` などの要素セレクタには置かない。そうするとタグを差し替えても見た目が変わらない
- 正本のコンパクト見本（`tokens-preview.html#heading-compact`）の h3 24 → h4 18 → h5 16 は**見本であり規範ではない**。全画面の必須値にしない。見本でも説明文は本文 16・注記は 12・小ボタンは 14（14 は補足・表・小ボタンの既存用途のみ）で、カードタイトル（`.cd-t` 16・600）と説明文（16・400）は別物

### ウェイト

- Regular (400): 本文・リンク・ナビ・フォーム
- SemiBold (600): アプリ画面以外は**見出しとボタンのみ**（ボタン以外のナビ・リンクには使わない）。アプリ画面は 5 段に従い、項目名・ナビも 600
- ウェイトは最大 600。アプリ画面は 700 を使わない（ほかの画面の見出しにも使わない）。14px 未満を本文に使わない
- 英語の見出しの字間は 0〜0.02em

### 行間と行長

- 日本語の長文は行間 1.8 前後
- 日本語の長文（続けて読む本文）の行長は全角 35〜45 字（`max-width: 35em〜45em`）。狭い画面で字数が自然に少なくなるのはかまわない

## 3. 形・余白・線

### 角丸

`--r-none` 0 / `--r-sm` 4（サムネイル・タグ・チェック・ツールチップ・ドロップダウンの項目）/ `--r-md` 8（入力欄・ドロップダウンとスナックバーの面・選択可能なリスト行。項目間 0）/ `--r-lg` 12（ポップオーバー・ドロップ領域など）/ `--r-card`＝`--r-xl` 16（カード・表・バナー・モーダル）/ `--r-pill` 999px（ボタン・チップ・選んでいるナビ・アバター）/ `--r-full` 9999px。ボタンの角を 8px・10px にしない。

### 余白（4px 基準）

`--s-1` 4 / `--s-2` 8 / `--s-3` 12 / `--s-4` 16 / `--s-6` 24 / `--s-8` 32 / `--s-12` 48 / `--s-16` 64。
目安: 部品内 8–12 / 部品間 16–24 / セクション間 48–72（標準 `--gap-section` 72）。アプリ画面はカードの内側 20〜24（標準 22 = `--pad-card`）、カード同士 16。

### 線と影

- 既定: `--stroke` = `1px solid var(--border)`（ページの区切り。入力欄の枠は `--border-field`）
- Light のカード・表・サブナビ・バナーに 1px の枠線を使わない（面の明るさ差で分ける）。表の行区切りは `--line-soft` か余白。カードの題の下・フォームのグループの上に線を引かない（項目のあいだ 16、まとまりのあいだ 24）。例外は入力欄の枠・focus の輪・danger の枠 40%。浮かぶ面（モーダル・ドロップダウン・ポップオーバー・スナックバー）は 1px `--line-soft`（Dark のアプリ UI はガラスの値）
- 強調: `1px var(--mute)`（チェックボックス外枠など）
- 空状態・ドロップ領域: `1px dashed`
- Dark の面（ソフトガラス: `1px solid var(--surface-soft-border)` と `inset 0 1px 0 var(--surface-soft-highlight)`。不透明＝文字がびっしり詰まった面・白い中身の上のモーダル: `1px solid var(--surface-border)` と `inset 0 1px 0 var(--surface-highlight)`。「ダーク背景（ページの地）」「ソフトガラスと不透明」）。Light のカード・表は枠なし。行には付けない
- 影: `--shadow-modal` は Light `0 1px 2px rgb(0 0 0 / 6%)`、Dark `0 1px 2px rgb(0 0 0 / 40%)`。**不透明のモーダル・ダイアログのみ**に使い、カードは影なし。ガラスの面（上記「ガラス」）は `--shadow-modal` ではなくガラスの `box-shadow` だけを使う

### 間隔レシピ（名前付きトークン）

| UI | 値 |
|---|---|
| メニュー / ナビ項目 | 項目間 8（`--gap-menu`）・高さ 40（`--menu-item-h`）・左右 12（`--menu-pad-x`、余裕があれば 16）。選択肢リストは項目間 4（`--gap-option`） |
| グリッド | 標準 16（`--gap-grid`）・広い画面/大きいカード 24（`--gap-grid-lg`）・密 12（`--gap-grid-dense`） |
| フォーム | ラベル→入力 6〜8（`--gap-label`）・入力→補足 4（`--gap-help`）・項目→項目 16（`--gap-field`） |
| 見出し | 大見出し（例: h1 / h2）の下 24（`--gap-h1`/`--gap-h2`）・小見出し（例: h3）の下 12（`--gap-h3`）・見出し→本文 8〜12（`--gap-heading-body`）・段落間 16（`--gap-para`）。間隔はタグ番号ではなく見た目の大・小で決める。トークン名・値は変わらない |
| カード | padding 20〜24（`--pad-card` 標準 22）・小さいカード 16（`--pad-card-sm`）・カード同士 16・カード内のまとまり同士 24（`--gap-card-section`） |
| ボタン列・インライン | 8（`--gap-inline`） |
| セクション | 標準 72（`--gap-section`）・スマホ/密な画面 48（`--gap-section-sm`） |

## 4. UI 部品（基本）

- **フォーム**: 入力 高さ 40 / padding 12 / `--r-md` / 1px `--border-field` / `--surface` 地。textarea・select（ネイティブを同じ見た目に）・チェックボックス（18px・`--r-sm`・外枠 `--mute`）・ラジオ・スイッチ（下記「スイッチ」）・スライダー（下記「スライダー」）。エラーは入力下に文言。無効は opacity .4（`.5` は使わない）
- **ボタン**: ピル（`--r-pill`）。主（`--accent` の塗り・`--bone` 字）/ それ以外（`--surface-sel` の静かなピル・枠なし）/ ゴースト（透明・文字 `--ink`・hover `--surface-sel`）/ 危険（`--danger` の文字と枠 45%・hover 10%）。SemiBold。小は高さ 32。disabled は opacity .4（メニュー項目も同じ）。loading は寸法維持・薄くしない・ラベル透明＋中央スピナー・`aria-busy="true"`・クリック無効。テキストリンクは Regular・下線 `--mute`
- **無効状態の補助テキスト**（説明・理由・ヒント）: 地に対して 2.5:1 以上。opacity を重ねず `--mute` のまま出す
- **入力欄の状態**: 枠 `--border-field`、hover で `--mute`、focus-visible は `--focus` リング、エラーは枠 `--danger`、disabled は .4。入力欄は選択中・ホバー中の行の上に置かない。行の中で編集させるときだけ、枠を --mute にする（#2a2a2a 上で 4.22:1）
- **進捗**: track `--accent-soft` / fill `--accent` / 6px / `--r-full`。スピナーは 20px・2px（track `--accent-soft`・先端 `--accent`）
- **ステータスピル**: 完了・保留・エラー・情報は状態色の細枠＋薄い地。下書きなど状態色を持たないものは中立ピル（§1）。文言必須
- **インラインアラート**: お知らせ / 成功 / 注意 / エラーの 4 種。アイコン＋見出し＋本文（題なしも可）。地 `--surface-sel`・角 16（`--r-card`）・padding 12×16。状態色は先頭のアイコンか丸だけで、左の帯は使わない。danger だけ枠 40%。出現はフェードイン 320ms、消去はフェードアウト 240ms
- **トースト**: 画面下中央（端から 24）・高さ 40・ピル・Light は `--ink` 地に `--bone` 字、Dark はガラス面（§1「ガラス」。`backdrop-filter` がなければ不透明の `--surface` `#1c1c1a` に `--ink` 字。下が写真・映像・白い資料になりうる画面では不透明の `--surface`）。3 秒（アクション付き 5 秒）で自動消去。同時 1 つ（新しいものが前を置き換え）。1 行の短文。アクションは 1 つまで（SemiBold「元に戻す」）。エラー詳細・フォーム検証・確認・破壊的操作には使わない（モーダル / インラインアラート）。トークン案: `--toast-h` 40 / `--toast-duration` 3s / `--toast-duration-action` 5s / `--toast-offset` 24px
- **スナックバー**: 画面下（端寄せ可）・`--surface` + 1px `--line-soft`・やや長め・戻せる操作の結果（アーカイブしました＋元に戻す）。迷ったら「戻せる作業結果 → スナック、一瞬の確認 → トースト」
- **空状態**: 破線 border・`--r-lg`・padding 48/24・アイコン（`--icon-xl` 32 可）＋文言＋主ボタン
- **テーブル**: 枠なしのカード（角 16）に載せる。見出し行 13 / 400 `--mute`。本文 14 / 400（行の先頭のクリックできる名前は 15 / 600）。区切りは `--line-soft`。数値列は JetBrains Mono 右寄せ。行ホバー `--row-hover`（もともと `--accent-soft` だった既存アプリは Light だけ合わせてよい）。padding 上下 10 / 左右 12（compact は 6 / 8）。トークン: `--table-pad-y` `--table-pad-x` `--table-pad-y-compact` `--table-pad-x-compact` `--table-head-size` `--table-body-size` `--table-row-hover` `--table-divider`
- **リスト**: テキストリスト項目間 8（`--list-gap`）/ 記号→文字 10（`--list-marker-gap`）。番号は Mono `--mute`。設定行は最小高さ 48（`--list-row-h`）・左右 16（`--list-row-pad-x`）・区切り 1px。2 行リストはタイトル Regular＋`--mute` キャプション（間 2 `--list-title-caption-gap`・行間 12 `--list-two-line-gap`）
- **カード**: `--surface`・`--r-card`（16）・枠線なし（Dark はソフトガラス）・影なし。入れ子パネルは `--surface-sel` + `--r-card`
- **タブ**: 下線 2px `--accent`。**セグメント**: `--accent-soft` 地＋`--surface` の選択面
- **オーバーレイ**: 基本は**中央モーダル**（`--r-xl`・`--shadow-modal`、確認・破壊的操作）。共有・短い選択肢はボトムシート可。**モーダル・シートとも外側（スクラム）クリックで閉じる**。スクラムはオーバーレイと一緒にフェード

### スイッチ

- サイズ: トラック 36×20、つまみ 14、角丸 full
- OFF: `accent-soft` + `border` / ON: `accent`（つまみは `bone`）
- フォーカス: `3px solid var(--focus)`・offset 2px（`--ring` を単独で使わない）
- ラベル: Regular base 16（SemiBold にしない。15 は使わない）
- disabled: opacity .4
- OS／ブラウザ標準トグル禁止

### スライダー

- トラック高 4、角丸 full。充填 `--accent`／未充填 `--accent-soft`
- つまみ 16 円、`surface` + 1px `border`
- フォーカス: `3px solid var(--focus)`・offset 2px
- `accent-color` だけに頼らない。track／thumb を明示スタイル
- OS／ブラウザ標準の range 禁止
- 値表示は Mono `--mute` 可

## 5. モーション

基本は「静かだけど動きがある」。静か・短く・目的があるときだけ動かす。

| トークン | 値 | 用途 |
|---|---|---|
| `--motion-fast` | 120ms | フォーカス等 |
| `--motion-base` | 180ms | ホバー（色/背景のみ） |
| `--motion-slow` | 280ms | モーダル出現・シート（下から）・リップル |
| `--motion-fade-in` | 320ms | 出現（`--ease-out`） |
| `--motion-fade-out` | 240ms | 退出（`--ease-in`） |
| `--ease-out` | `cubic-bezier(0.2,0.8,0.2,1)` | |
| `--ease-in` | `cubic-bezier(0.4,0,1,1)` | |
| `--ease-in-out` | `cubic-bezier(0.4,0,0.2,1)` | |

Do: 状態変化・出現/退出を伝えるときだけ / opacity＋小さな移動（4–8px）/ ホバーは色・背景のみ ≤180ms・フォーカスは即時〜120ms / ボタンとクローズ（アイコンボタン）の押下は小さくリップル（クリック点から円がファン・280ms ease-out）/ スクラムはオーバーレイと一緒にフェード。

Don't: 装飾だけのループ・視差・大きな移動 / バウンス・スプリング・scale ポップ（使うなら最大 1.02）/ UI 上のプリズム（虹色）モーション / 300ms を超える UI トランジション / reduced-motion を無視する。

`prefers-reduced-motion: reduce`: 装飾的な動き（移動・スライド）は無効化。必要な opacity フェードは ≤100ms またはなし。スピナーなど処理中表示は維持。

## 6. P0 骨格

- **トップナビ**: 高さ 56 / border-bottom 1px / 左右 16–24 / ロゴ左・操作右 / リンクは Regular `--mute`、現在は `--ink`
- **サイドナビ**: 幅 240 / 項目高さ 40 / gap `--gap-menu` 8 / active = `--surface-sel` + `--ink`（角はピル）
- **モバイルナビ**: リンクを畳んでハンバーガー → 左ドロワー。スクラム/外側タップで閉じる。トップバー高さ 52–56・ドロワー幅 約 78%・ナビリンクは Regular
- **パンくず**: `--mute` リンク + 現在は `--ink`・区切り `›`・gap 8・sm 14
- **ドロップダウン**: panel `--surface` + 1px `--line-soft` + `--r-md`・padding 4・min-width 180・項目 高さ 36–40 / padding 10–12 / ホバー `--accent-soft`・danger は `--danger` 文字のみ
- **ツールチップ**: 12px / padding 6×10 / `--r-sm` / fade-in 320ms・ホバー/フォーカス・非対話（ボタン・リンク禁止）。**ポップオーバー**: タイトル＋アクション・外側クリックで閉じる・dropdown より情報多く modal より軽い
- **右ドロワー**: 幅 min 320 / 85%・スクラム付き・外側クリックで閉じる・reduced-motion はフェードのみ。ドロワー＝持続するサイド文脈（詳細・フィルタ）、ボトムシート＝短い選択肢（共有など）。混同しない
- **ブレークポイント**: `--bp-sm` 640 / `--bp-md` 768 / `--bp-lg` 1024 / `--bp-xl` 1280。カラムはモバイル 4 / タブレット 8 / デスクトップ 12。ガターはモバイル `--s-4`、デスクトップ `--s-6`
- **z-index**: `--z-base` 0 / `--z-dropdown` 100（dropdown・tooltip・popover）/ `--z-sticky` 200 / `--z-drawer` 300 / `--z-modal` 400 / `--z-toast` 500
- **アイコン**: [Iconoir](https://iconoir.com)（MIT）。サイズ `--icon-sm` 16 / `--icon-md` 20 / `--icon-lg` 24（`--icon-xl` 32 は empty state のみ）。ストローク ≈1.5・`currentColor`。ブランドロゴは別（Iconoir ではない）。実装は Iconoir の SVG / パッケージから取得する
- **Nefos 製品の枠つきアプリアイコン**（共通の枠。`index.html#logos`、PR #106）: 地 `#1c1c1a`、角丸は一辺の 23.5%、縁 `rgba(255, 255, 255, 0.18)`

## 7. P1 部品

日付・時刻ピッカー（native-styled の `.fld`、カレンダーは popover・セル 32・今日 = `--accent`）/ ファイルアップロード・ドロップゾーン（破線 border・`--r-lg`・padding 24–28・ドラッグ中 `--accent-soft` + `--accent` 破線）/ 検索（左アイコン md・右クリア・候補は dropdown 相当 `--z-dropdown`）/ ページネーション（高さ 36・ピル `--r-pill`・現在 `--accent`）と「もっと見る」（無限スクロールの代わりに明示ボタン）/ ステップ・ウィザード（円 28・線 1px・完了 = `--accent` + ✓・現在ステップ名だけ SemiBold）/ アコーディオン（native `<details>`・summary SemiBold・body Regular `--mute`）/ 通知バッジ数（`--accent` 地 + `--bone` 字・11px Mono・min 18・99+ 可・ドットのみの未読も可）/ スライダー（§4「スライダー」。キーボード操作可）/ タグ入力（chips: `--accent-soft` + border + `--r-full`・欄の外枠は `--border-field`・hover で `--mute`・中の入力は枠なし・Enter またはカンマで追加）。

## 8. P2 部品

- **コマンドパレット**: 中央オーバーレイ・外側スクラムクリックで閉じる・結果行はメニュー行高・`--accent-soft` 選択・キーボードヒントはフッターに静かに
- **データテーブル上級**: ソート見出し 13 / 400 `--mute`（ソート中は `--ink`）/ フィルタはチップ行 / 行チェック → 一括バー（選択数＋アクション）
- **ツリー・ネストリスト**: ネストは左ボーダー＋インデント・開閉は `details/summary`・行高はメニュー行に合わせる
- **カレンダー（月表示）**: 今日 = `--accent-soft` + SemiBold・イベントは小さな `--info` ドット
- **チャート**: 系列色はほぼ無彩色の状態色（`--success` `--warning` `--info` `--mute` `--ink`）。プリズム禁止。余白 `--pad-card-sm`・凡例と図の間 8–12・軸とグリッドは `--border` のみ・塗りつぶしグラデ禁止・系列は最大 4〜5（超えたらグルーピングかテーブルへ）
- **スケルトン**: プレースホルダは `--accent-soft` の角丸バー・パルスは任意（reduced-motion では静止）・実コンテンツの骨格に合わせる
- **オンボーディング / コーチマーク**: スポットライトは対象ラッパーに **`--ink` グレーのベースリング（約 50%）＋広がって薄れるパルス（box-shadow）＋外側ディム（約 40%）**。リップルはボタン側。**focus 青は使わない**（reduced-motion では見える静止の ink リングのみ）。チップは `--surface` カード（ツールチップより情報多め）・同時に 1 つ・「ステップ n / m」「スキップ」「次へ」
- **印刷・PDF**: ink on bone（ダークテーマのまま出さない）/ ナビ・ドロワー・FAB・テーマ切替・トーストは `@media print` で非表示 / ページ余白 12–16mm・カード影なし・枠は 1px `--border` / 状態色は文言を併記・プリズム装飾は印刷しない / 見出し直後の孤立行を避ける（`break-after: avoid`）

## 9. P3 メディア・エディタ

地図・リッチテキスト・動画プレイヤー・コードエディタは共通は「静かな枠・薄いツール帯」のトーンのみ。UI クロムにプリズムを使わない。

- 地図: クロムは `--mute`/`--border`。目立つマーカー色・プリズムピン禁止。タイル・クラスタ・経路の細部は案件ガイド
- リッチテキスト: 本文は Sora / Noto Sans JP・ツールバーは bone 帯・押下 `--accent-soft`・派手なカラーピッカー禁止。コマンドセットは案件ガイド
- 動画: コントロールは Ink 帯の上に bone 系アイコン（線 1.5）・進捗は無彩色・オーバーレイ広告や派手なエンドカードは共通ガイド外
- コードエディタ: JetBrains Mono・ガターは bone + `--mute` 行番号・シンタックスは `--ink`/`--mute` の最小対比・原色ハイライト禁止
- 独自ウィジェット: 共通ガイドに置かない。そのプロダクト / 案件のガイドで定義する。共有化したいときは先に共通ガイドへ提案する

## 10. スクロールバー（縦・横・両方向）

対象は `overflow: auto` 等でコンテンツをスクロールする領域のバーに加え、**ページ全体（`html` / `:root` / ビューポート）のバー**も含む。見本の `.scroll` は書き方の例で、ページ全体を除外する意味ではない。ビューポートのバーは `:root` 自身の指定で決まり、`scrollbar-width` / `scrollbar-color` は継承されないので、`:root` と子孫（`.scroll` や `*`）の**両方に同じ指定**を書く（`index.html#scrollbar`）。値を変える range スライダー（トラック 4・つまみ 16）とは**別物**で、スライダーの規定は適用しない。OS 標準の太く明るいバーと矢印を、静かな UI から浮かせない。縦・横・両方向で同じ設計。

### 見た目

- 矢印（スクロールボタン）なし・細め・透明 track・透明 corner（縦横の交差部分）・角丸 full のグレー thumb
- カスタム可能な環境（WebKit / Blink）では縦幅・横高さとも **8px**。thumb の角丸 999px
- thumb は通常 `--mute`（Light `#6b6b6e` / Dark `#8b8b8e`）。hover は `color-mix(in srgb, var(--ink) 35%, var(--mute))`、active / drag は同 65%（Light は少し濃く、Dark は少し明るくなる）。背景（bone / surface）との視認性を実際に確認する
- Firefox 等は `scrollbar-width: thin` ＋ `scrollbar-color` で近似。全ブラウザで厳密な 8px は保証しない

### CSS の適用例と優先関係

```css
@media (forced-colors: none) {
  :root, .scroll { scrollbar-width: thin; scrollbar-color: var(--mute) transparent; } /* 標準（Firefox ほか）。:root はページ全体 */
  @supports selector(::-webkit-scrollbar) {                                    /* WebKit / Blink */
    :root, .scroll { scrollbar-width: auto; scrollbar-color: auto; }           /* ← 標準指定を auto に戻す */
    :root::-webkit-scrollbar, .scroll::-webkit-scrollbar { width: 8px; height: 8px; }
    :root::-webkit-scrollbar-track, .scroll::-webkit-scrollbar-track,
    :root::-webkit-scrollbar-corner, .scroll::-webkit-scrollbar-corner { background: transparent; }
    :root::-webkit-scrollbar-button, .scroll::-webkit-scrollbar-button { display: none; } /* 正本のライブ見本は display:none;width:0;height:0 */
    :root::-webkit-scrollbar-thumb, .scroll::-webkit-scrollbar-thumb { background: var(--mute); border-radius: 999px; }
    :root::-webkit-scrollbar-thumb:hover, .scroll::-webkit-scrollbar-thumb:hover { background: color-mix(in srgb, var(--ink) 35%, var(--mute)); }
    :root::-webkit-scrollbar-thumb:active, .scroll::-webkit-scrollbar-thumb:active { background: color-mix(in srgb, var(--ink) 65%, var(--mute)); }
  }
}
```

- **優先関係**: Chromium 121 以降は `scrollbar-width` / `scrollbar-color` が `auto` 以外だと `::-webkit-scrollbar` を無視する。標準指定を先に書き擬似要素を後に並べるだけでは 8px・hover / active の色にならない。`@supports selector(::-webkit-scrollbar)` の中で標準 2 プロパティを `auto` に戻す
- **対応差**: WebKit / Blink = 擬似要素で幅・矢印・hover / active を制御できる。Firefox = thin と色のみ（幅は OS 任せ・hover / active の色は変えられない・矢印は出ないことが多い）。標準指定だけの比較見本では Chromium で矢印が残ることがあり、これは推奨の完成形ではない
- **forced-colors 例外**: `forced-colors: active`（Windows ハイコントラスト等）や OS が太いバーを要求する設定では、カスタムを外して OS 側の見やすさを優先する（カスタムは `@media (forced-colors: none)` の中だけ）
- **OS の制約**: macOS・モバイルのオーバーレイ（自動で隠れる）バーは、擬似要素でカスタムすると常時表示の従来型に変わることがある。OS の常時表示設定でも見え方が変わる。仕様上の制限として許容し、スクロール機能は維持する。全環境で同一 px・同一表示は保証しない

### 守ること（操作性）

- ネイティブスクロールを使う。独自 JS のドラッグ機構や装飾 SVG に置き換えない
- バーを強制的に常時非表示にしない（`overflow: hidden` や `scrollbar-width: none` で問題を隠さない）。スクロールできること・操作性を損なわない。対応できない環境があっても、隠すためにスクロール機能を消さない
- キーボード（Tab で領域へフォーカス → 縦は ↑ ↓ / PageUp / PageDown / Space / Home / End、横は ← →）、タッチ、ホイール、トラックパッドを維持する。thumb は細くドラッグしにくいので、ドラッグ以外の操作を必ず使える状態にする。フォーカスできる領域には名前（正本の見本は `tabindex="0" role="region" aria-label`）を付ける

## 11. Do / Don't まとめ

Do: 背景は Light が bone・Dark が `--page` の地に光（5 枚）・カード surface（枠なし）・区切りは面の濃さと余白（表は `--line-soft`）/ ナビ・上のバー・ポップオーバー・モーダル・トースト・フローティングツールバーは Dark でガラス / 主操作は accent / プリズムはロゴとキービジュアルだけ / 状態はアイコン＋文言＋くすんだ状態色 / ライト・ダーク両方で確認 / サイズはスケールのトークンから選ぶ / 本文 16px Regular（アプリ画面は 5 段 22 / 16 / 15 / 14 / 13）/ ボタンとチップはピル / 等幅の主面は 14px 以上 / `--accent-soft` と行ホバーの上の補助文字は `--mute-on-soft` / タグは文書構造、大きさは CSS（役割クラス）で決める / スクロール領域のバー（ページ全体を含む）は縦横とも §10 の設計でネイティブのまま。

Don't: ボタン・リンク・フォームにプリズム / 鮮やかな原色の状態色 / プロダクトごとの独自パレット / mute を長文本文に / 色だけで意味を伝える / アプリ画面以外でナビ・リンクまで SemiBold / 700 の使用 / Light のカード・表の 1px 枠 / ボタンの角 8px・10px / `--ring` だけのフォーカス / OFL 以外のフォント / ガイドにない部品・モーション / 小さくするためだけに見出しタグを変える / H1 を置くためだけに大見出しを足す / スクロールバーの常時非表示・独自 JS 置き換え・range 規定の流用 / 背景・大きな面に `#000` / `#000000` / Dark の地をベタ 1 色・斜めグラデ 1 枚にする / 画面全体を不透明の面で埋めて地の光を隠す / 一覧・本文・表・カードにガラス / OS・ブラウザ標準のままのスイッチ・スライダー / 4 トークン外の色（ピンク・ローズ等）の状態バッジ / 等幅の主コンテンツを 12px にする / `--accent-soft` 上の補助文字を `--mute` のままにする。
