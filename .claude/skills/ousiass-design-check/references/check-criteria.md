# Ousiass デザインガイド準拠チェック項目

正は brand-guide（https://ousiassllc.github.io/brand-guide/ ）。値の詳細は `ousiass-design-guide` スキルの `references/brand-guide.md`（要約）。食い違ったらガイドが正。本書の基準の固定 SHA は `151d515`（フル SHA `151d5158e6e385cd3de35bbcadfc1eb865937a86`。brand-guide main、PR #108 のマージコミット）。アプリ画面は `index.html#app-ui` / `#typography` / `#focus` / `#states`、見出しは `index.html#typography` / `tokens-preview.html#heading-compact`、スクロールバーは `index.html#scrollbar` / `tokens-preview.html#scrollbar`。
「ガイドにない部品・値・モーションは使わない」が全項目の前提。ダークのページ背景（光・フェード・粒）とガラスの値は brand-guide `ff36156` の「4. ダークのページ背景とガラス」の公開値。Dark の面の三段（浮かぶガラス・ソフトガラス・不透明）のうち、ソフトガラス（`--surface-soft` `rgba(20, 20, 18, .55)`・`--surface-soft-border` `rgba(255, 255, 255, .10)`・`--surface-soft-highlight` `rgba(255, 255, 255, .05)`）と不透明の縁（`--surface-border` `rgba(255, 255, 255, .08)`・`--surface-highlight` `rgba(255, 255, 255, .04)`）は `ff36156` の公開値。`--mute-on-soft` は `#soft-ripple`、Dark の `--shadow-modal` は `#layers` の公開値。

重大度: 🔴 重大（ガイドの明示禁止に直接違反し、ブランドを崩す）/ 🟠 重要（ガイドからの逸脱）/ 🟡 提案（トークン化・整理）/ 🟢 軽微。禁止・逸脱・提案の区別は、各項目の「重大度」欄の値に従う。正本が「基本」「近似」「見本」と書いている値のずれ（例: 幅が 8px から外れる）は 🟡 に留め、正本が定めた要素・色そのものの欠落（矢印が残る・thumb 色が違う など。hover / active だけの未指定は 🟡）を 🟠 とする。**ガイドにない禁止を作らない**（ガイドが定めていないことは指摘にせず、「ガイドへの追加提案」に分ける）。

判定は 4 区分: **準拠** / **指摘**（重大度付き）/ **仕様上の例外**（環境差など。根拠付きで記録）/ **未確認**（確認できていない。準拠扱いにしない）。詳細は末尾の「判定の区分と証拠」。

## C. 色

| ID | 確認すること | 違反の例 | 重大度 |
|---|---|---|---|
| C1 | プリズム（`--prism-*`、violet→blue→cyan→green→yellow のグラデ）はロゴ・ヒーロー・キービジュアルだけ。ボタン・リンク・入力欄・バッジ・チャート・アクティブ表示・モーションに使わない | 主ボタンの虹色グラデ、チャート系列にプリズム色、プリズムのボーダーアニメ | 🔴 |
| C2 | 色はトークン（`--ink` `--bone` `--mute` `--surface` `--row-hover` `--surface-sel` `--border` `--border-field` `--line-soft` `--accent` `--accent-soft` と状態色）。ハードコード hex / rgb / Tailwind 既定色を使わない | `#333`、`text-gray-500`、`bg-blue-600` | 🟠（値がガイドと一致していてもトークン未使用なら 🟡） |
| C3 | フォーカスリングは `--focus` を `outline` で描く。入力系（input / textarea / select / タグ欄）は `2px solid`・`outline-offset: -1px`（`border-color` も `--focus`）。ボタン・アイコンボタン・スイッチ・チェック・ラジオ・スライダーは `3px solid`・offset 2px。テキストリンク等とドロップダウンの項目は `2px solid`・offset 2px。`--ring`（40%）を単独の目印にしない（Light 約 1.6:1 で非テキスト 3:1 に届かない）。それ以外の青・アクセント色を UI に足さない | `outline: none` だけ、`--ring` の `box-shadow` だけ、独自の青ボタン、リンクが青 | 🟠 |
| C4 | 状態色は次の 4 トークンだけ。値は必ずこの HEX と照合する（Light / Dark）: `--success` `#3d5c4a` / `#8fafa0`、`--warning` `#7a6a3a` / `#c4b87a`、`--danger` `#7a4545` / `#c49a9a`、`--info` `#4a5a6a` / `#9aabbc`。トークン定義（`:root` / `[data-theme=dark]` / Tailwind theme 等）の値がこれと違えば違反。ステータスのピル・バッジは「文字 `var(--状態)`・枠 `color-mix(in srgb, var(--状態) 40%, transparent)`・地 `color-mix(in srgb, var(--状態) 10%, transparent)`・`--r-full`」だけ。インラインアラートはピルと別で、地 `--surface-sel`・角 16px（`--r-card`）・padding 12×16・状態色は先頭のアイコンか丸だけ・左の帯なし・danger だけ枠 40%。ピンク・ローズ・パステル・ネオンなど 4 トークン以外の色相を状態表示に使わない（中立（下書き・未導入など状態色を持たない）のステータスピルは、地 `--surface-sel`・文字 `--mute-on-soft`・`--r-full`・縁なし（見本 `.pill.neu`）。状態色のピル（文字 `var(--状態)`・枠 40%・地 10%）とは別の形。中立ピルの文字・縁に `--mute` を使う、状態色の淡い塗りを中立に流用するのは指摘）。状態はアイコン＋文言＋色で伝え、色だけに頼らない | `color: red`、`bg-rose-100 text-pink-700`、`#f9a8d4` のピル、`--danger: #ef4444`、色だけのステータス表示 | 🔴（4 トークン外の色相・定義値の不一致）/ 🟠（淡い塗りのルール逸脱） |
| C5 | ライト / ダークの両方で成立する。トークンが `[data-theme=dark]` 等で切り替わる | ダークで文字が読めない、片方のみの値 | 🟠 |
| C6 | `--mute` は補助テキスト・キャプションのみ。本文の長文に使わない。値は Light `#6b6b6e` / Dark `#8b8b8e`（ガイドの HEX と照合）。`--bone` / `--surface` 上で通常テキスト AA 4.5:1 を満たすこと。`--accent-soft` / 行ホバー上の補助文字は C12 | 段落本文が `--mute`、Light で `#8b8b8e` のまま、独自の薄いグレー | 🟠（値の不一致・本文への使用）/ 🟡（用途の逸脱が軽微な場合） |
| C7 | プロダクト独自のパレットを作らない。主操作は `--accent`（インク色） | `--brand-primary` の新設 | 🟠 |
| C8 | 純黒 `#000` / `#000000` / `rgb(0,0,0)` / `bg-black` をページ背景・大きな面に使わない。Dark の面は三段（浮かぶガラス・ソフトガラス・不透明。C10・C13）で、`--surface`（Light `#ffffff` / Dark `#1c1c1a`）は不透明の面（文字がびっしり詰まった面）の塗り。行の形の選択肢（一覧・表の行・フォルダ選択・スキル選択）のホバーは `--row-hover`（Dark `#262624`）、選択中は `--accent-soft`（Dark `#2a2a2a`）で、ホバーと選択を同じ色にしない（Dark は `#1c1c1a` → `#262624` → `#2a2a2a` の 3 段）。二次ボタン・ドロップダウン項目など単体コントロールのホバーは `--accent-soft`。Light の `--row-hover` の値は変えない（アプリ側で `var(--accent-soft)` に合わせて Light を従来の見た目にするのは可）。表・一覧の区切りは `--line-soft` か余白（`--border` はページの区切り。入力欄の枠は `--border-field`。S3）。面に `#141414` など旧値や、`--bone` の Dark 値 `#141413` をカード・パネル・一覧・表・本文の塗りに使わない（入力欄・コード枠など、ガイドの見本が `--bone` を使う部品は対象外）。画面全体（ページの端・カード同士のすき間まで）を不透明の面で埋めて、地の光が見える端の余白かすき間が無いものも指摘する | ダークの `body{background:#000}`、`bg-black`、サイドバーだけ `#000`、カード面が `#141414`、行ホバーが旧値、フォルダ選択のホバーと選択がどちらも `#2a2a2a`、シェル全体が `#1c1c1a` の面で隙間なく埋まり光が見えない | 🟠 |
| C9 | ダークのページ背景は `--page` = `#0e0e0e` のインクの上に 5 枚（右上の光 120vh・opacity .18、左下の光 100vh・opacity .10、どちらも `blur(64px)` の `radial-gradient` でボーン色、上下のフェード、粒 overlay .13）を重ねる。動きなし・`pointer-events: none`・内容より下で、`z-index: -1` で body / html の背景の裏に隠れる形にしない。次は違反: 地がベタ 1 色だけ（光がない）、斜めグラデ 1 枚（`linear-gradient(165deg, …)` 等）、`#000` / `#050505` の 1 色。`#050505` は Light の `--ink` の値なので、Light の文字色は対象外。ライトは変えない。光とフェードの `radial-gradient` / `linear-gradient` は地の 5 枚で、違反ではない。地以外（プリズム・チャート）のグラデは対象外 | ダークの `body{background:#0e0e0e}` だけで光が無い、`body{background:linear-gradient(165deg,…)}`、`body{background:#050505}`、`body{background:#000}`、光が `z-index:-1` で body の背景の裏に隠れて見えない、光が動く（animation） | 🟠 |
| C10 | ガラス（`backdrop-filter` ＋半透明地）は浮かぶ面（サイドバー（ナビ）・上のバー・ポップオーバー・ドロップダウン・モーダル・トースト・フローティングツールバー）に使う。ナビや上のバーにガラスが無い（不透明の面のまま）のは指摘。一覧・カード・設定のパネルなど普通の内容の面は、この浮かぶガラスの値にせずソフトガラス（C13）にする。不透明の `--surface`（`#1c1c1a`）は文字がびっしり詰まった面だけ（下が写真・映像・白い資料になりうる画面で浮かぶものは例外で、不透明。C11・C13）。`backdrop-filter` が無い環境と、白い内容（PDF・ドキュメント・淡いプレビュー）の上に開くモーダルは不透明の `#1c1c1a`（`@supports not (backdrop-filter: …)` 等）。ガラスの値は `background: rgba(20, 20, 18, 0.42)` / `backdrop-filter: blur(28px) saturate(1.7)`（`-webkit-` 付き）/ `border: 1px solid rgba(255, 255, 255, 0.18)` / `box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.28), 0 12px 32px rgba(0, 0, 0, 0.35)` | ナビ・上のバーが不透明の `#1c1c1a` のまま、カード・一覧・表・本文に `backdrop-filter`、ページ全面を半透明＋ぼかし、`backdrop-filter` 非対応環境で半透明のまま、白い PDF の上のモーダルがガラス、写真・映像・白い資料の上のポップオーバー・トースト・上のバー・ナビ・フローティングツールバーがガラスのまま（C11）、一覧・カードに浮かぶガラスの値（`.42`・`blur(28px)`）を使う | 🟠 |
| C11 | ガラスの下（ガラス面とその背景）で文字が読める。通常テキストは AA 4.5:1 以上で、`--mute` `#8b8b8e` が 4.5:1 未満になる組み合わせを含む。ガラスの背後に写真・色のたまり・明るい面が来る構成を確認する。実際に重なる背景（Light / Dark、スクロール位置）で見る。**浮かぶガラス（ポップオーバー・トースト・上のバー・ナビ・フローティングツールバー）の下が写真・映像・白い資料になりうる画面では、その部品を不透明の `--surface` `#1c1c1a`（縁 `--surface-border`・ハイライト `--surface-highlight`）にする**（白い内容の上のモーダルと同じ扱い）。白い下地の上のガラス（`rgba(20, 20, 18, .42)` を `#ffffff` に重ねた色）は `--ink` が 2.74:1 で 7:1 に届かない。ガラスの濃さを上げる・縁取りを足す・スクリムを敷く、で逃げるのは指摘 | ガラスのドロップダウンの上で `--mute` のキャプションが背後の明るい面に埋もれる、コントラスト未計測のまま `--mute` を載せる、写真・映像・白い資料の上のトースト・ポップオーバーがガラスのまま（`.42` を濃くする・縁を足す・スクリムを敷くで済ませる） | 🟠 |
| C12 | `--accent-soft`（ホバー・選択）の上、Dark の `--row-hover` `#262624` の上、Light の `--surface-sel` の上の補助文字は `--ink` か `--mute-on-soft`（`color-mix(in srgb, var(--mute) 85%, var(--ink))`。目安は Light `#5c5c5e` / Dark `#9c9c9f`）。`--mute` のまま置かない（`--accent-soft` 上は Light 4.29:1 / Dark 4.22:1、Dark の `--row-hover` 上は 4.46:1 で AA に届かない）。新しい HEX は作らない | 選択中の行の説明が `--mute` のまま、`has-checked:bg-accent-soft` の中に `text-mute` | 🟠 |
| C13 | Dark の面は三段にし、枠なしの一色にしない。(1) 浮かぶガラス（C10。ナビ・上のバー・ポップオーバー・モーダル・トースト・フローティングツールバー）は C10 の値のまま。(2) **ソフトガラス**（一覧・カード・設定のパネルなど普通の内容の面）は `background: var(--surface-soft)`（`--surface-soft` = `rgba(20, 20, 18, .55)`）/ `backdrop-filter: blur(20px) saturate(1.4)`（`-webkit-` 付き）/ `border: 1px solid var(--surface-soft-border)`（`--surface-soft-border` = `rgba(255, 255, 255, .10)`）/ `box-shadow: inset 0 1px 0 var(--surface-soft-highlight)`（`--surface-soft-highlight` = `rgba(255, 255, 255, .05)`）。`backdrop-filter` が使えない環境では、`@supports not (backdrop-filter: …)` で `#1c1c1a` に `--surface-border` と `--surface-highlight` を付けた形に落とす。**ソフトガラスは地と同じか少し暗い色味にし、浮かぶガラスより濃く、縁も弱くする**（塗り .55 は .42 より濃く、縁 .10 は .18 より、ハイライト .05 は .28 より弱い。同じ値や薄い値は指摘。落ち影は浮かぶガラスだけで、ソフトガラスに影を付けるのも指摘）。(3) **不透明**（ターミナル・ログ・コード・長い表・メール本文など文字がびっしり詰まった面と、白い中身の上のモーダル。塗りは `--surface` `#1c1c1a`）は、塗りそのままで縁 `border: 1px solid var(--surface-border)`（`--surface-border` = `rgba(255, 255, 255, .08)`）と上辺のハイライト `box-shadow: inset 0 1px 0 var(--surface-highlight)`（`--surface-highlight` = `rgba(255, 255, 255, .04)`）を付ける。**不透明を使うのは文字がびっしり詰まった面だけ**（下が写真・映像・白い資料になりうる画面で浮かぶものは例外で、不透明）で、一覧・カード・パネルを不透明にするのは指摘。行（ホバー `--row-hover` `#262624`・選択 `--accent-soft` `#2a2a2a`）には縁を付けず、ソフトガラスの上でも値は変えない（ソフトガラスは地と同じか少し暗いので行は沈まない。置き換えの値は使わない）。ソフトガラス上の文字は、地の光のいちばん明るいところの上（合成後の背景色）で `--ink` 7:1 以上・`--mute` 4.5:1 以上（brand-guide PR #102 の実測: 右上の光の中心 `#212121` に重ねた `#1a1a19` で `--ink` 17.42:1・`--mute` 5.13:1・選択行の `--mute-on-soft` 5.24:1。濃さ .55）。Light は変えない | 一覧・カードが不透明の `--surface` のまま、ソフトガラスの値が浮かぶガラスと同じ（塗り `.42`・縁 `.18`）、縁もハイライトも無い一色の面、縁を `--border`（`#2a2a2a`）で済ませる、行に `border` を付ける、Light のカードに枠を足す | 🟠 |
| C14 | 入力欄（検索・テキスト・テキストエリア・select）の枠は `--border-field`（Light `#86868a` / Dark `#6b6b6e`。定義値もこの HEX と照合）。タグ欄（chips input）の外枠も同じ（中の入力は枠なし）。入力欄の枠に `--border`（`--stroke` 経由を含む）を使っていたら指摘、`--border-field` なら準拠（行の中で編集させる入力欄を除く）。例外: 行の中で編集させる入力欄の枠が `--mute` のときは指摘しない（入力欄は選択中・ホバー中の行の上に置かず、行の中で編集させるときだけ枠を `--mute` にする。`#2a2a2a` 上で 4.22:1）。行の中で編集させる入力欄の枠が `--mute` でなければ指摘する（`--border-field` は Dark の `#2a2a2a` 上で 2.70:1）。行の外の入力欄の通常時の枠には、この例外を当てない（hover の `--mute`・focus の `--focus`・エラーの `--danger` は入力欄の状態の色で、指摘しない。O7）。`--border` はページの区切り | `input { border: 1px solid var(--border) }`、`<input class="border-border">`、`--border-field` の定義値が違う | 🟠 |

## T. タイポグラフィ

| ID | 確認すること | 違反の例 | 重大度 |
|---|---|---|---|
| T1 | フォントは Sora + Noto Sans JP（`font-family: Sora, "Noto Sans JP", sans-serif`）とコード・数値の JetBrains Mono。OFL 以外を持ち込まない | Inter / システムフォント指定、商用フォントの読み込み | 🟠 |
| T2 | **先に画面の種類（アプリ画面＝管理画面・ダッシュボードなど操作が中心、か、記事・ドキュメント・LP 等）を判定する**（不明なら未確認）。アプリ画面は項目名・ナビ・ボタンも SemiBold (600) で、ウェイトは最大 600（700 は使わない）。それ以外の画面の SemiBold は**見出しとボタンだけ**で、ナビ・リンク・ラベル・本文は Regular (400) | アプリ画面以外のナビリンクが `font-semibold`、本文に `font-bold`、アプリ画面の 700 | 🟠（700 以上）/ 🟡（アプリ画面以外のナビ・リンクの 600） |
| T3 | **画面の種類を先に判定する**（不明なら未確認）。アプリ画面は 5 段: ページタイトル 22px / 600（`--app-title`）・節とカードの題 16px / 600（`--app-section`）・項目名とナビとボタン 15px / 600（`--app-item`。小ボタンは 14 / 600）・本文 14px / 400（`--app-body`）・説明とチップと表の見出し 13px / 400（`--app-desc`・`--mute`）。13px・15px はアプリ画面では準拠。14px は注記・ダイアログの補足・狭い設定の入力・legend・パンくず・題なしアラートにも可。12px は注記・バッジ・補助の等幅、11px Mono は通知バッジの数字、24px Mono はペアリングコードの例外。5 段の外でガイドに定めのあるもの（ダイアログ・モーダルの題と設定画面の見出し付きカードの題 lg 18 / 600、ツールチップ 12px、入力欄の文字 16px / 400（狭い設定は 14 可・640px 以下は必ず 16）、スイッチのラベル 16px / 400、インラインアラートの題 14px / 600）は準拠。それ以外の画面と長文（ダイアログ本文を含む）は `xs` 12 / `sm` 14 / `base` 16 / `lg` 18 / `xl` 24 / `2xl` 32 / `3xl` 40 で、本文は 16px Regular（14px 未満を本文にしない）。等幅の主コンテンツは T9 | アプリ画面のナビが 12px、ページタイトルが 20px / 記事の本文が 13px | 🟡（段・スケール外）/ 🟠（主な段に 12px などの中間サイズ・本文が 14px 未満） |
| T4 | 行間はスケール（アプリ画面は T3 の 5 段）の値（長文の本文 1.8 前後）。日本語長文を詰めない。日本語の長文（続けて読む本文）の行長は全角 35〜45 字（`max-width: 35em〜45em`。狭い画面で自然に短くなるのは可） | `line-height: 1.2` の本文、幅いっぱいに伸びた長文 | 🟡 |
| T5 | コード・桁を揃える数値は JetBrains Mono。テーブルの数値列は Mono・右寄せ。表は枠なしのカード（角 16）に載せ、見出し 13 / 400 `--mute`、本文 14 / 400、区切り `--line-soft`、行ホバー `--row-hover`（もともと `--accent-soft` だった既存アプリは Light だけ合わせてよい） | 数値列が左寄せ・可変幅、表の見出しが SemiBold 12 | 🟡 |
| T6 | 見出しタグ（h1〜h6）は文書の意味構造、サイズは視覚的な役割で、**独立**して指定されている。サイズ・ウェイトは役割クラスの CSS や computed style で確認する。**`h1`=40 / `h2`=32 / `h3`=24 や、正本コンパクト見本の h3 24 → h4 18 → h5 16 を合否基準にしない**（用途例・見本であり規範ではない。h1 が 24 でも準拠）。見出しの間隔（`--gap-h1` `--gap-h2` `--gap-h3`）もタグ番号ではなく見た目の大・小で決まる | 小さく見せるためだけに h1 → h4 へ下げ、同じ画面の文書階層が崩れていることを文脈込みで確認できる（タグを保って CSS で調整するのが定め） | 🟡 |
| T7 | **H1 は必須ではない**。H1 なし・h3 / h4 始まりは、既存シェルへの埋め込み画面などの文脈で準拠。H1 を置くためだけに大見出しを足さない。途中でレベルを飛ばす（例: h2 → h4）場合は、周辺の文脈（シェルの見出し・コンポーネントの入れ子）を読んで判断する: 理由が読み取れれば準拠、理由が見当たらないまま飛ばしていれば 🟡、文脈が読めない（コンポーネント単体・画面未確認）なら「未確認」。**H1 の有無・h3 開始だけを理由に指摘しない** | 文脈上の理由なく h2 → h4 へ飛ばす / H1 を置くためだけに追加した大見出し | 🟡 |
| T8 | 見出しを全画面・全見出しで一律に縮小しない（役割間のサイズ差を保つ）。サイズは既存スケール（12 / 14 / 16 / 18 / 24 / 32 / 40）から役割に合わせて選ぶ。画面の種類を先に判定し（不明なら未確認）、アプリ画面は T3 の 5 段（13px・15px は準拠）、それ以外は本文 16px Regular（行間 1.8 前後）・通常ボタン 16px / 小ボタン 14px・見出しとボタンだけ 600 を維持。カードタイトル（`.cd-t` 相当）と説明文を混同しない | 全見出しを 14〜16 に揃えて階層が消える / 説明文までカードタイトルと同じ 600 | 🟡（本文が 14px 未満になるなら T3 で 🟠） |
| T9 | 等幅（JetBrains Mono）の主コンテンツ（ターミナル出力・ログ・コードビュー）の最小サイズは `sm` 14px（行間 1.7）。`xs` 12px は注記・バッジ・補助情報（「一部のみ表示」・CWD など）だけ。密度を理由に主面を 12px にしない（Light / Dark とも） | ペイン出力の `font-mono text-xs`（12px）、ログビューが 12px | 🟠 |

## S. 形・余白・線

| ID | 確認すること | 違反の例 | 重大度 |
|---|---|---|---|
| S1 | 角丸は `--r-*`。カード・表・バナー・モーダルは 16px（`--r-card`＝`--r-xl`）/ ボタン・チップ・選んでいるナビはピル `999px`（`--r-pill`）/ 入力欄・ドロップダウンとスナックバーの面 `--r-md` 8 / サムネイル・タグ・チェック・ツールチップ・ドロップダウンの項目 `--r-sm` 4 / ポップオーバー・ドロップ領域など `--r-lg` 12 / 選択可能なリスト行 8（項目間 0）/ アバター `full` | ボタンの角 8px・10px、カード 12px・20px | 🟠（ボタンの角 8px・10px）/ 🟡 |
| S2 | 余白は 4px 基準の `--s-*`（4/8/12/16/24/32/48/64）。UI ごとの間隔レシピ（`--gap-*` `--pad-card*` `--menu-item-h` 等）に合わせる。アプリ画面はカード内側 20〜24（標準 22 = `--pad-card`）・カード同士 16。入れ子パネルは `--surface-sel` + `--r-card` | メニュー項目間 10、カード同士 32 | 🟡 |
| S3 | Light のカード・表・サブナビ・バナーは枠なし（面の明るさ差で分ける。Dark は C13）。表の行区切りは `--line-soft`（`color-mix(in srgb, var(--accent) 6%, transparent)`）か余白。カードの題の下・フォームのグループの上に線を引かない（項目 16・まとまり 24）。例外は入力欄の枠・focus の輪・danger の枠 40%・`@media print` のカードの 1px `--border`（O9）。浮かぶ面（モーダル・ドロップダウン・ポップオーバー・スナックバー）は 1px `--line-soft`（Dark のアプリ UI はガラスの値）。影はモーダルだけ（`--shadow-modal`）で、不透明のモーダル・ダイアログに使う。値は Light `0 1px 2px rgb(0 0 0 / 6%)`、Dark `0 1px 2px rgb(0 0 0 / 40%)`。カード・パネルは影なし。ガラスの面は `--shadow-modal` でなくガラスの `box-shadow`（C10 の値だけ） | Light のカードに `1px solid var(--border)`、題の下の区切り線、カードに `box-shadow`、ダークの `--shadow-modal` が `.06` のまま、ガラスの面に `--shadow-modal`、ガラス以外の面にガラスの影 | 🟠（カード・表の枠線）/ 🟡 |
| S4 | 空状態・ドロップ領域は `1px dashed`。強調枠は `1px var(--mute)` | 太い枠、二重枠 | 🟢 |
| S5 | セクション間は 48〜72（標準 `--gap-section` 72）。ブレークポイントは `--bp-*`（640 / 768 / 1024 / 1280）、ガターはモバイル `--s-4`・デスクトップ `--s-6` | 独自ブレークポイント 900 | 🟡 |

## I. アイコン

| ID | 確認すること | 違反の例 | 重大度 |
|---|---|---|---|
| I1 | UI アイコンは Iconoir（MIT）。他のアイコンセットを混ぜない（ブランドロゴは別） | Lucide / Font Awesome / Material Icons の併用 | 🟠 |
| I2 | サイズは 16 / 20 / 24（`--icon-sm/md/lg`）。32 は empty state のみ。ストローク ≈1.5・`currentColor` | 18px、色のハードコード、塗りアイコン | 🟡 |
| I3 | Nefos 製品の枠つきアプリアイコンは共通の枠: 地 `#1c1c1a`、角丸は一辺の 23.5%、縁 `rgba(255, 255, 255, 0.18)` | 地が別の色、角丸が一辺の 23.5% でない、縁なし | 🟠 |

## M. モーション

| ID | 確認すること | 違反の例 | 重大度 |
|---|---|---|---|
| M1 | 動かすのは状態変化・出現/退出を伝えるときだけ。トークン（`--motion-fast` 120 / `base` 180 / `slow` 280 / `fade-in` 320 / `fade-out` 240 と `--ease-*`）を使う。ホバーは色・背景のみ ≤180ms、フォーカスは即時〜120ms | ホバーで位置・サイズが動く、独自 duration | 🟡 |
| M2 | 禁止: バウンス / スプリング / scale ポップ（使うなら最大 1.02）/ 装飾だけのループ・視差・大きな移動 / UI 上のプリズム（虹色）モーション / 定義トークン以外の 300ms 超 UI トランジション | `cubic-bezier` のオーバーシュート、背景パララックス | 🟠（プリズムモーションは 🔴） |
| M3 | `prefers-reduced-motion: reduce` に対応する。移動・スライドは無効化、必要な opacity フェードは ≤100ms またはなし。スピナーなど処理中表示は維持 | reduced-motion の分岐が無い | 🟠 |
| M4 | ボタンとクローズ（アイコンボタン）の押下は小さなリップル（クリック点から円が広がって消える・280ms ease-out） | リップルなし、別種のエフェクト | 🟡 |
| M5 | 出現はフェードイン 320ms（ease-out）、退出はフェードアウト 240ms（ease-in）。移動は 4〜8px。ガイドに定義のないモーションパターンを足さない | 独自のズーム・フリップ演出 | 🟡 |
| M6 | スケルトンのパルスは任意。reduced-motion では静止 | 派手なシマー、reduced-motion で動き続ける | 🟡 |

## O. 部品・オーバーレイ

| ID | 確認すること | 違反の例 | 重大度 |
|---|---|---|---|
| O1 | オーバーレイは**中央モーダルが基本**。共有・短い選択肢はボトムシート可。モーダル・シート・ドロワー・ポップオーバー・コマンドパレットは**外側（スクラム）クリックで閉じる**。スクラムはオーバーレイと一緒にフェード | 外側クリックで閉じないモーダル、全画面ページで確認を取る | 🟠 |
| O2 | 確認・破壊的操作は中央モーダル（`--r-xl`・`--shadow-modal`）。ドロワー＝持続するサイド文脈（詳細・フィルタ）、ボトムシート＝短い選択肢で混同しない | 破壊的操作をトーストで確認 | 🟠 |
| O3 | トーストは画面下中央・端から 24・高さ 40・ピル・1 行の短文・3 秒（アクション付き 5 秒）・同時 1 つ・アクションは 1 つまで。エラー詳細・フォーム検証・確認・破壊的操作に使わない。戻せる作業結果はスナックバー | 右上に複数積む、10 秒表示、検証エラーをトースト | 🟠 |
| O4 | z-index は `--z-*`（base 0 / dropdown 100 / sticky 200 / drawer 300 / modal 400 / toast 500） | `z-index: 9999` | 🟡 |
| O5 | コーチマーク（オンボーディング）はスポットライトが `--ink` グレーのベースリング＋広がって薄れるパルス＋外側ディム。**focus 青は使わない**。チップは `--surface` カード・同時に 1 つ | 青いパルス、複数同時表示 | 🟠 |
| O6 | チャートの系列色は `--success` `--warning` `--info` `--mute` `--ink`（無彩色系）。プリズム・塗りつぶしグラデ禁止。系列は最大 4〜5 | 虹色の棒グラフ | 🟠（プリズムは 🔴） |
| O7 | ボタンはピル（`--r-pill`）で、主（`--accent` の塗り）/ それ以外（`--surface-sel` の静かなピル・枠なし）/ ゴースト（透明・文字 `--ink`・hover `--surface-sel`）/ 危険（`--danger` の文字と枠 45%・hover 10%）。SemiBold・小は高さ 32。disabled はボタン・入力欄・メニュー項目とも opacity .4（`.5` は使わない）。入力欄の状態は枠 `--border-field`（C14。行の中で編集させる入力欄の `--mute` は C14 の例外）、hover で `--mute`、focus-visible は `--focus` リング（幅は C3）、エラーは枠 `--danger`、disabled は .4。無効状態の補助テキスト（説明・理由・ヒント）は地に対して 2.5:1 以上で、opacity を重ねず `--mute` のまま。loading は寸法維持・薄くしない・ラベル透明＋中央スピナー・`aria-busy="true"`・クリック無効。ナビ・リンクは Regular（アプリ画面は T2）。ページネーションの「もっと見る」は無限スクロールより明示ボタン | サブボタンが透明＋1px `--border`、disabled が `.5`、loading で薄くする・幅が変わる、無効の説明に opacity を重ねる | 🟡 |
| O8 | **ガイドにない部品を使わない**。独自ウィジェットは案件ガイドで定義する（共通ガイドに発明しない）。必要ならガイドへ追加提案が先 | 共通 UI 層に独自の評価ウィジェットを新設 | 🟠 |
| O9 | 印刷・PDF がある場合: ink on bone、ナビ・ドロワー・トースト等は `@media print` で非表示、状態色は文言併記、プリズム装飾は印刷しない | ダークテーマのまま印刷 | 🟡 |
| O10 | スイッチはガイドの見た目必須（OS / ブラウザ標準のまま出さない）: トラック 36×20・つまみ 14・`--r-full`、OFF は `--accent-soft`＋1px `--border`、ON は `--accent`（つまみ `--bone`）、フォーカスは `3px solid var(--focus)`・offset 2px（`--ring` を単独で使わない）、ラベル Regular base 16（SemiBold にしない。15 は使わない）、disabled は opacity .4 | 素の `<input type="checkbox" role="switch">`、緑の ON、iOS 風の別サイズ、`--ring` だけのフォーカス | 🟠 |
| O11 | スライダーはガイドの見た目必須: トラック高さ 4・`--r-full`、未充填 `--accent-soft`・充填 `--accent`、つまみ 16 の円・`--surface`＋1px `--border`（ダークも同じ構造）。`accent-color` だけに頼らず track / thumb を明示スタイル。フォーカスは `3px solid var(--focus)`・offset 2px。値表示は Mono `--mute` 可 | 素の `<input type="range">`、`accent-color` のみ、青い充填 | 🟠 |
| O12 | 進捗・ローディング表示はガイドの見た目必須: プログレスバーは track `--accent-soft`・fill `--accent`・高さ 6・`--r-full`（`role="progressbar"` と `aria-valuenow` 等を付ける）。スピナーは 20px・線 2px（track `--accent-soft`・先端 `--accent`）。スケルトンは `--accent-soft` の角丸バー。OS / ブラウザ標準の `<progress>` / `<meter>`、虹色・グラデの充填、青や緑の充填、独自の太さ・サイズにしない（動きは M2・M3・M6） | 素の `<progress>`、青い充填、高さ 12 のバー、グラデーションの充填、独自のローディング表示 | 🟠 |

## B. スクロールバー（縦・横・両方向）

対象は `overflow: auto` 等でコンテンツをスクロールする領域と、ページ全体（`html` / `:root` / ビューポート）のバー。値を変える range スライダー（トラック 4px・つまみ 16px）とは別物。基準は `ousiass-design-guide` の `references/brand-guide.md` §10。**CSS 文字列だけで合否を確定しない**（優先関係・computed style・実動作で確認する）。

| ID | 確認すること | 違反の例 | 重大度 |
|---|---|---|---|
| B1 | **縦・横・両方向**のスクロール領域すべてに同じ設計を当てる。カスタム可能な環境（WebKit / Blink）で、一方向だけカスタムし他方向が OS 標準の太く明るいバーのまま、は逸脱 | 縦は `::-webkit-scrollbar { width }` だけで `height` が無く、横は標準の太いバー | 🟠 |
| B2 | 見た目の実値: 矢印なし（`::-webkit-scrollbar-button` 非表示）・透明 track / corner・thumb は `--mute`（Light `#6b6b6e` / Dark `#8b8b8e`）で角丸 999px・WebKit / Blink で幅・高さ 8px（基本）。hover は `color-mix(in srgb, var(--ink) 35%, var(--mute))`、active / drag は同 65%。標準側は `scrollbar-width: thin; scrollbar-color: var(--mute) transparent`。Light / Dark の bone・surface 上で見えること | 矢印が残る、thumb が accent やハードコード色、track に塗り / 幅・高さが 8px から外れる（例: 12px）、hover / active 色の指定なし | 🟠（矢印・thumb 色・track の塗り）/ 🟡（幅・高さのずれ、hover / active のみ未指定） |
| B3 | **優先関係**: Chromium 121 以降は `scrollbar-width` / `scrollbar-color` が `auto` 以外だと `::-webkit-scrollbar` を無視する。`@supports selector(::-webkit-scrollbar)` の中で標準 2 プロパティを `auto` に戻す。標準 → 擬似要素の順に並べるだけでは不可。Chromium の computed style（`scrollbarWidth` が `auto`）と実描画（幅 8px・矢印なし・hover 色）で確認する | 標準指定を残したまま擬似要素を書き、Chromium で 8px / hover / active が効かない | 🟠 |
| B4 | カスタムは `@media (forced-colors: none)` に限定する。`forced-colors: active` や OS が太いバーを要求する設定では OS の見やすさを優先し、カスタムを外す | forced-colors に関係なく常にカスタムを適用 | 🟠 |
| B5 | range スライダーの規定（トラック 4px・つまみ 16px）をスクロールバーに流用しない。スクロールバーの規定を range に流用しない。幅の値がずれているだけなら B2 の 🟡。range の規定を流用している根拠（range 用の値・クラスの再利用、range の指定をスクロールバーへ当てている など）が読めるときに 🟠 | range 用のトラック 4px・つまみ 16px の指定をスクロールバーに当てている（thumb 幅 16px・高さ 4px） | 🟠 |
| B6 | ネイティブスクロールを維持する。独自 JS のドラッグ機構・装飾 SVG への置き換え、バーの常時非表示（`scrollbar-width: none`・`::-webkit-scrollbar { display: none }`）や `overflow: hidden` で問題を隠してスクロール・キー操作を失わせることをしない。キーボードで領域を操作できる: 領域内にフォーカス可能な要素がなければ Tab で領域自体にフォーカスでき（`tabindex="0"`・領域名。正本の見本は `role="region" aria-label` 付き）、縦は ↑↓ / PageUp / PageDown / Space / Home / End、横は ← → で動く。ホイール・トラックパッド・タッチ・ドラッグ以外の代替操作を維持する | バーを隠した上にキーボードで動かせない、独自 JS スクロールバー | 🟠 |
| B7 | ページ全体のスクロールバーも B1〜B4 の対象。`:root` と子孫（`.scroll` や `*`）の**両方に同じ指定**を書く。ビューポートのバーは `:root` 自身の指定で決まり、`scrollbar-width` / `scrollbar-color` は継承されないため、子孫だけに書くと OS 標準の太く明るいバーが残る。forced-colors の例外は B4 のとおり | `.scroll` や `*` だけに指定し `:root` に無い、ページ全体のバーが OS 標準のまま | 🟠 |

### 環境差による仕様上の例外

次は「仕様上の例外」として記録でき、指摘にしない。**環境・設定・理由・スクロール機能が保たれている証拠**を必ず添える。例外を未実装の隠れ蓑にしない（根拠がなければ B1〜B6 の指摘か「未確認」）。

- Firefox: thin と色による近似。厳密な 8px・個別の hover / drag 色は要求しない。矢印は出ないことが多い。標準指定のみの比較見本で Chromium に矢印が残るのは推奨の完成形ではない
- macOS・モバイルのオーバーレイ（自動非表示）、OS の常時表示設定、ブラウザの制約。全環境で同一 px・同一表示は保証しない
- `forced-colors: active` や OS が太いバーを要求する設定で、カスタムを外して OS 標準を使っている

## 判定の区分と証拠

| 区分 | 使うとき |
|---|---|
| 準拠 | 基準を満たすと、実装・computed style・実動作のいずれかで裏付けが取れた |
| 指摘 | 基準から外れていると裏付けが取れた。項目 ID・重大度・推奨を付ける |
| 仕様上の例外 | 環境差などガイドが許容する理由があり、機能が維持されている（上の例外節） |
| 未確認 | 確認していない・確認できない（未検証のブラウザ・実機・OS 設定・キーボード操作・Light / Dark を含む）。**準拠扱いにしない** |

- grep・タグの有無・CSS 文字列は**候補の検出のみ**。該当行と周辺の CSS・文脈を読み、必要なら computed style・実動作で確かめてから区分を決める
- 静的な確認（コードを読んだだけ）では「実操作済み」と書かない。実ブラウザで確認した範囲と、していない範囲を分けて書く
- レポートに残す証拠: 項目 ID・対象（`ファイル:行`、または URL と要素）・参照 SHA / アンカー・Light / Dark・縦 / 横 / 両方向・通常 / hover / active・ブラウザ / OS / 設定（forced-colors・OS の常時表示など）・操作結果・スクリーンショット等

### 判定例（回帰確認）

| 例 | 判定 | 根拠 |
|---|---|---|
| 役割クラスで 24px にした h1 | 準拠 | T6: h1 でも 40 への拡大は求めない |
| 説明 13px・ボタン 15px のアプリ画面 | 準拠 | T3: アプリ画面の 5 段 |
| アプリ画面のモーダルの題が 18px / 600 | 準拠 | T3: ダイアログの題は lg 18（`#dialog`） |
| 既存シェル内で H1 なし、h3 / h4 から始まる | 準拠 | T7: H1 の不在・h3 開始だけで指摘しない |
| 「h1 は常に 40px」を要求するチェック / コンパクト見本の 24 / 18 / 16 を全画面に要求するチェック | チェック自体の誤り（このスキルでは行わない） | T6: 用途例・見本は規範ではない |
| 小さくするためだけに h1 → h4 へ変更し、文書構造が崩れていると文脈込みで確認できる | 指摘 🟡 | T6 |
| カスタム可能な同じ環境で縦だけ対応し、横は OS 標準の太く明るいバー | 指摘 🟠 | B1 |
| バーを隠してスクロール・キー操作まで失わせる / range の 4px・16px を流用 / Chromium で標準プロパティが残り 8px・hover 指定が無効 | 指摘 🟠 | B6 / B5 / B3 |
| Firefox で thin 近似・hover 色なし、または forced-colors で OS 標準 | 仕様上の例外（環境・理由・機能維持の証拠が要る） | B 節の例外 |
| Safari や実機で操作を試していない | 未確認（検証済みと書かない） | 判定の区分 |

## 機械検出のレシピ（対象ディレクトリを `<dir>` に置き換える）

ヒットは「疑い」。必ず該当行を読んで判定し、`ファイル:行` を根拠にする。

```bash
# C1/C2 プリズム値・ハードコード色（ガイドの prism hex と一般的な hex / rgb）
rg -n -i '#(8b6ad4|a78bfa|4a72d0|60a5fa|3aaaba|22d3ee|3d9a7a|34d399|b8a24a|fbbf24)\b|--prism-' <dir>
rg -n -i '#[0-9a-f]{3,8}\b|rgba?\(|hsla?\(' <dir> --glob '!**/{tokens*,variables.css,tailwind.config.*,theme.*}' --glob '!**/*.svg'
# C2 Tailwind 既定色
rg -n '\b(text|bg|border|ring|from|to|via)-(red|green|blue|yellow|gray|slate|zinc|neutral|stone|orange|amber|lime|emerald|teal|cyan|sky|indigo|violet|purple|fuchsia|pink|rose)-[0-9]{2,3}\b' <dir>
# C3 フォーカス
rg -n 'outline:\s*(none|0)|outline-none|focus:outline-none' <dir>
# T1/T2/T3 フォント・ウェイト・サイズ
rg -n 'font-family|font-weight:\s*(600|700|800|900)|font-(semibold|bold|extrabold|black)' <dir>
rg -n -i 'font-size:\s*[0-9.]+(px|rem)|text-\[[0-9.]+(px|rem)\]' <dir>
# S1/S2/S3 角丸・余白・影
rg -n 'border-radius:\s*[0-9.]+px|rounded-\[|box-shadow' <dir>
# I1 アイコンセット
rg -n -i "from '(lucide|@fortawesome|react-icons|@mui/icons|@heroicons|feather)|lucide-|fa-solid|material-icons" <dir>
# M1〜M3 モーション
rg -n 'transition|animation|@keyframes|cubic-bezier|transform:\s*scale|duration-[0-9]+' <dir>
rg -n 'prefers-reduced-motion|motion-reduce' <dir>
# O1/O4 オーバーレイ・z-index
rg -n 'z-index:\s*[0-9]{4,}|z-\[[0-9]+\]|z-(10|20|30|40|50)\b' <dir>
rg -n -i 'modal|dialog|drawer|scrim|backdrop|overlay' <dir>
# C6 mute 値照合
rg -n -i -- '--mute\s*:' <dir>
# ↑ Light で #8b8b8e のみ・#6b6b6e が無い、または独自 HEX なら読んで判定（トークン定義ファイルも対象）
# C4 状態色の照合（許可外の色相・定義値の不一致）
rg -n -i -- '--(success|warning|danger|info)\s*:' <dir>
# ↑ 値が 3d5c4a / 8fafa0 / 7a6a3a / c4b87a / 7a4545 / c49a9a / 4a5a6a / 9aabbc 以外なら違反（トークン定義ファイルも対象）
rg -n '\b(text|bg|border|ring)-(red|green|yellow|pink|rose|fuchsia|orange|amber|emerald|lime)-[0-9]{2,3}(/[0-9]+)?\b|\b(bg|text)-(pink|rose|red|green)-50\b' <dir>
rg -n -i 'badge|pill|chip|status|tag' <dir>
# ↑ ヒットした部品の色が 4 トークン＋淡い塗り（文字 / 枠40% / 地10%）かを読んで判定
# C8〜C13 純黒・ダークの地と面・ガラス・補助文字・面の三段と縁（候補検出。ダークかどうか・面の種類は読んで判定）
rg -n -i '#(000|000000)([^0-9a-f]|$)|rgb\([[:space:]]*0[[:space:]]*,[[:space:]]*0[[:space:]]*,[[:space:]]*0[[:space:]]*\)|bg-black' <dir>
rg -n -i '#(050505|141413|141414|1c1b19)([^0-9a-f]|$)|linear-gradient|radial-gradient|conic-gradient' <dir>
# ↑ ダークのページ背景（--page・body / html の background）が #000 / #050505 なら C9。斜めグラデ 1 枚（linear-gradient が地の全面）なら C9。面（--surface・カード・パネル）が #141414 / #141413 など旧値なら C8。Light の --ink（#050505）、プリズム・チャートなど地以外のグラデは対象外。光の radial-gradient とフェードの linear-gradient は地の 5 枚なので正しい
rg -n -i 'backdrop-filter|rgba\([[:space:]]*20[[:space:]]*,[[:space:]]*20[[:space:]]*,[[:space:]]*18([^0-9]|$)' <dir>
# ↑ 浮かぶ面（サイドバー（ナビ）・上のバー・ポップオーバー・ドロップダウン・モーダル・トースト・フローティングツールバー）にあるかを見る。ナビ・上のバーに 0 件なら C10（ガラス無し）。カード・パネル・一覧・表・本文に付いていれば C10。非対応環境で #1c1c1a に落ちているか、白い内容の上のモーダルが不透明かも見る。ガラスの下の文字コントラストは実描画・実測で確認（C11）
rg -n -i '<video|<img[[:space:]]|background(-image)?:[[:space:]]*url\(|object-fit|background(-color)?:[[:space:]]*(#fff|#ffffff|white)([^0-9a-f]|$)' <dir>
# ↑ C11 の候補。ガラスの下に写真・映像・白い下地が来る画面か。同じ画面で浮かぶガラス（ポップオーバー・トースト・上のバー・ナビ・フローティングツールバー）が backdrop-filter のままなら C11（不透明の --surface #1c1c1a に縁 --surface-border・ハイライト --surface-highlight にする）。濃さを上げる・縁取りを足す・スクリムを敷くで済ませているのも C11。白い下地の上で不透明にしているなら正しい
rg -n -i 'neu(tral)?([^a-z]|$)|draft|下書き|未導入' <dir>
# ↑ C4 の候補。中立（状態色を持たない）のステータスピルを拾う。地 --surface-sel・文字 --mute-on-soft・--r-full・縁なしか読んで判定
rg -n -i '(pill|badge|chip|status)[^{]*\{[^}]*(color:[[:space:]]*var\(--mute\)|border[^;]*var\(--mute\))' <dir>
# ↑ C4 の候補。ステータスピルの文字・縁に --mute を直接使う指定。中立ピルなら文字は --mute-on-soft・縁なし（--mute は Light / Dark で AA に届かない）。状態色のピルなら var(--状態) の組み合わせ（C4）
rg -n -i 'blur\([[:space:]]*64px|z-index:[[:space:]]*-1|mix-blend-mode:[[:space:]]*overlay|feTurbulence' <dir>
# ↑ ダークの地の 5 枚（光 2 枚・フェード・粒）が地として描かれているか。0 件で body / html の background がベタ 1 色だけなら C9（光なし）。z-index:-1 は body の背景の裏に隠れる形なら C9。全面を不透明の面で埋めて光が見えないかは実描画で確認（C8）
rg -n -i -- '--mute-on-soft|accent-soft|row-hover|surface-sel' <dir>
# ↑ C12 / C8 の候補。該当の面の上の補助文字（text-mute・var(--mute)）を読んで判定。行ホバーと選択が同じ色でないかも見る
rg -n -i 'background:[[:space:]]*(#1c1c1a|var\(--surface\))|bg-surface([^-a-z]|$)' <dir> | rg -v 'surface-border'
# ↑ C13 の候補。Dark の不透明の面（カード・表・パネル・モーダル・バナー）で、同じ行に --surface-border が無いものを拾う（border: が --border や #2a2a2a のものも拾う）。縁もハイライトも無い一色の面、縁が --surface-border でない面なら C13。行（--row-hover・--accent-soft）・Light の面は対象外なので、ダークの面かを読んで判定。複数行に分けて書かれた縁は、この行だけでは見えないので該当ブロックを読む
rg -n -i 'surface-border|surface-highlight|rgba\([[:space:]]*255[[:space:]]*,[[:space:]]*255[[:space:]]*,[[:space:]]*255[[:space:]]*,[[:space:]]*0?\.(04|08)\)' <dir>
# ↑ C13 の縁とハイライトのトークンの使用。ダークの面があるのに 0 件なら C13（縁・ハイライトなし）。縁が 0.18（ガラスの値）なら不透明の面に使うのは C13
rg -n -i -- '--surface-soft[a-z-]*[[:space:]]*:' <dir>
# ↑ C13 のソフトガラスのトークンの定義。値を読んで判定: --surface-soft の不透明度は .42 より濃く（.55）、--surface-soft-border は .18 より弱く（.10）、--surface-soft-highlight は .28 より弱く（.05）。同じ値・薄い値なら C13。ダークの一覧・カードがあるのに 0 件ならソフトガラスが無い（C13）
rg -n -i 'rgba\([[:space:]]*20[[:space:]]*,[[:space:]]*20[[:space:]]*,[[:space:]]*18[[:space:]]*,[[:space:]]*0?\.42\)|blur\([[:space:]]*28px' <dir>
# ↑ C13 の候補。浮かぶガラスの値（.42・blur(28px)）。ナビ・上のバー・ポップオーバー・モーダル・トースト・フローティングツールバー以外（一覧・カード・パネル）に付いていればソフトガラスにする（C13）
rg -n -i '(card|list|panel|settings?)[^{]*\{[^}]*background:[[:space:]]*(#1c1c1a|var\(--surface\))' <dir>
# ↑ C13 の候補。一覧・カード・パネルが不透明の面になっていないか。中身が文字がびっしり詰まった面（ターミナル・ログ・コード・長い表・メール本文）なら不透明で正しい。普通の内容なら C13（ソフトガラスにする）
rg -n -i 'font-mono[^"]*text-xs|text-xs[^"]*font-mono|(JetBrains Mono|monospace)[^}]*font-size:[[:space:]]*12px' <dir>
# ↑ T9 の候補。主コンテンツ（出力・ログ・コード）か補助かを読んで判定
# O10 / O11 標準コントロール
rg -n 'type=["'"'"']?(range|checkbox)|role=["'"'"']?switch|accent-color' <dir>
# T6〜T8 見出し（候補検出のみ。タグの有無・番号で合否にしない）
rg -n -i '<h[1-6][ >]|role="heading"' <dir>
rg -n '(^|[[:space:],}>])h[1-6][[:space:]]*[,{]' <dir>
# B1〜B7 スクロールバー（候補検出のみ。優先関係・computed style・実動作で確認する）
rg -n 'overflow(-x|-y)?[[:space:]]*:[[:space:]]*(auto|scroll)|overflow-(x-|y-)?(auto|scroll)' <dir>
rg -n '::-webkit-scrollbar|scrollbar-(width|color|gutter)|forced-colors|@supports[[:space:]]+selector' <dir>
rg -n 'scrollbar-width[[:space:]]*:[[:space:]]*none|scrollbar-none|no-scrollbar' <dir>
rg -n -i 'type="range"|\[type=range\]|::-webkit-slider|::-moz-range' <dir>
rg -n -i '(:root|html)[^{}]*(::-webkit-scrollbar|scrollbar-(width|color))' <dir>
# ↑ B7 の候補。0 件でページ全体が OS 標準のバーなら B7。子孫（.scroll・*）だけに書いてあれば B7
# アプリ画面（T3・S1・S3・C3・O7）の候補。行内に書かれた指定だけを拾う。画面の種類と Light / Dark は読んで判定
rg -n -i 'font-size:[[:space:]]*([0-9]|1[0127-9]|2[013-9]|[3-9][0-9]|[1-9][0-9]{2})(\.[0-9]+)?px|font-weight:[[:space:]]*(700|800|900|bold)' <dir>
# ↑ アプリ画面の 5 段（22 / 16 / 15 / 14 / 13）の外の px と 700 以上。12px の注記とツールチップ・11px / 24px の Mono・18px のダイアログや見出し付きカードの題・記事や LP は読んで除く
rg -n -i '(button|\.btn)[^{}]*\{[^}]*border-radius:[[:space:]]*([0-9]{1,2}px|var\(--r-(sm|md|lg|xl)\))' <dir>
# ↑ ピルでないボタン角（S1。8px・10px は 🟠）
rg -n -i '(card|table|subnav|banner)[^{}]*\{([^}]*[;[:space:]])?border:[[:space:]]*1px[[:space:]]+solid' <dir>
# ↑ カード・表の 1px 枠（S3。Light は指摘。Dark の面の縁は C13 で正しい）
rg -n -i 'focus[^{}]*\{[^}]*var\(--ring\)' <dir>
# ↑ --ring を使うフォーカス指定（C3。実線の --focus の outline が別に無ければ指摘）
rg -n -i 'disabled[^{}]*\{[^}]*opacity:[[:space:]]*0?\.50*([^0-9]|$)|disabled:opacity-50' <dir>
# ↑ 無効状態の opacity .5（O7。.4 にする）
# O12 進捗・ローディング
rg -n -i '<progress|<meter|role=["'"'"']progressbar|progress-?bar|spinner|loader|loading|skeleton|animate-spin|animate-pulse' <dir>
# ↑ ヒットした部品の track / fill / 高さ / 色を読んで判定（animate-spin / animate-pulse は色とサイズも見る）
# C14 入力欄の枠（候補検出）。CSS の 1 行に書かれた input / textarea / select / .fld / 検索 / タグ欄（.tags）、-input・-textarea・-select で終わるクラス・ID、入力系の type 属性セレクタのブロック
rg -n -i '((^|[^-a-z0-9_])(input|textarea|select|fld)|[.#][a-z0-9_-]*[-_](input|textarea|select)|[.#][a-z0-9_-]*tags|\[type[[:space:]]*=[[:space:]]*["'"'"']?(text|email|password|number|tel|url|date|time|search)["'"'"']?[[:space:]]*]|(^|[^a-z0-9_])search[a-z0-9_-]*)([^-a-z0-9_{}][^{}]*)?\{([^}]*[;[:space:]])?border(-(top|right|bottom|left|color|(block|inline)(-(start|end))?))?(-color)?[[:space:]]*:[^;}]*var\([[:space:]]*--(color-)?(border|stroke)[[:space:]]*[),]' <dir>
# ↑ C14 の候補。入力欄の枠が --border / --stroke なら指摘（--border-field は準拠）。チェックボックス・スイッチ・スライダー・検索結果の一覧・タグの一覧などは読んで除く。行の中で編集させる入力欄の枠が --border-field の場合はここに出ないので、行内編集の画面は読んで確認する。複数行のブロックはこの行だけでは見えないので、入力欄のセレクタのブロックを読む。.form-control のようにセレクタ名から分からない入力欄と `@apply border-border` は読んで確認する。fallback に書いた var(--border)（`var(--x, var(--border))`）は実際に効くかを読んで確認し、効かなければ除く
rg -n -i '<(input|select|textarea)[[:space:]](([^>]|=>)*[^-a-z0-9_>])?border-border([^-a-z0-9_]|$)' <dir>
# ↑ C14 の候補。Tailwind の border-border を入力欄に当てている（border-border-field は準拠）。type が checkbox / range なら除く。属性が複数行の要素や共通コンポーネントの class は読んで確認する
rg -n -i -o -- '--border-field[[:space:]]*:[^;}]*' <dir> | rg -v -i -- '--border-field[[:space:]]*:[[:space:]]*#(86868a|6b6b6e)([^0-9a-f]|$)'
# ↑ C14 の候補。定義値が Light #86868a / Dark #6b6b6e 以外。Light / Dark の取り違えはヒットしないので、定義を読んで照合する（トークン定義ファイルも対象）
```

- `rg` が無ければ `grep -rnE`（`-i` 付きは `grep -rniE`）に読み替える（`--glob '!X'` は `--exclude=X` / `--exclude-dir=X` に置き換える）。T6〜T8・B の行は `grep -rnE` でもそのまま動く書き方にしてある。`::-webkit-scrollbar` ブロック内の `display: none`（`-button` 以外）は複数行にまたがるので、2 行目の検出行の前後を読んで確認する
- トークン定義ファイル（`tokens*` / `variables.css` / `tailwind.config.*` / `theme.*` で、ガイドの値を `:root` 等に定義する箇所）は C2 の対象外。C2 のコマンドは除外済み。**C4 の定義値照合ではこの除外を適用しない**（定義そのものの誤りを拾うため）
- 検出が 0 件でも、読んで確認できていない項目は「未確認」と書き、問題なしと書かない
