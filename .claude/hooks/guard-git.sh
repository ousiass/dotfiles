#!/usr/bin/env bash
# git / gh の事前ガード。Claude Code の PreToolUse（matcher "Bash"）と、
# omp の tool_call 拡張（omp/extensions/git-guard.ts）の両方から呼ばれる共有ロジック。
#
# 入力: stdin に JSON `{"tool_input":{"command":"..."}}`（Claude Code の PreToolUse と同じ形）。
# 出力: 禁止なら stderr に 1 行の理由を出して exit 2。それ以外は exit 0。
#
# 禁止する操作:
#   git commit  : -s/--signoff なし、--amend、--no-verify（-n）、メッセージ中の閉じキーワード
#   git merge   : --signoff なし（--abort / --continue / --quit は許可）、--no-verify、メッセージ中の閉じキーワード
#   git push    : -f / --force / --force-with-lease / --force-if-includes、+refspec、--no-verify
#   git rebase  : 常に禁止
#   git reset   : --hard
#   git -c core.hooksPath（--config-env も同様）
#   gh pr merge : --squash(-s) / --rebase(-r) / --admin / --auto
#
# コマンド文字列を簡易的に構文解析し（クォート・$(...)・バッククォート・ヒアドキュメント・
# && ; | & 改行での連結・bash -c / eval の中身）、各コマンドの先頭語が git / gh のときだけ見る。
# echo "git push -f" や commit -m の本文中の語は誤検知しない。
# 限界: エイリアス・変数展開で組み立てたコマンド・オプションの略記（--amen など）・
# -F で渡す、同じコマンド行の中で作るファイルの中身は見ない。
#
# bash 3.2（macOS 標準）でも動くように書く（mapfile / 連想配列 / ${var,,} を使わない）。

set -f
export LC_ALL=C

block() {
  printf 'git-guard: %s\n' "$1" >&2
  exit 2
}

# 閉じキーワード（GitHub が Issue を自動で閉じる語）＋任意の ':' ＋任意の空白＋ #数字 / owner/repo#数字 / Issue URL
CLOSE_RE='(^|[^[:alnum:]_])(close[sd]?|fix(e[sd])?|resolve[sd]?)[[:space:]]*:?[[:space:]]*(([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)?#[0-9]+|https?://github\.com/[^[:space:]]+/issues/[0-9]+)'

check_message() {
  if printf '%s' "$1" | grep -Eiq -- "$CLOSE_RE"; then
    block "コミット/マージのメッセージに閉じキーワード（Closes/Fixes/Resolves #N など）は使えない。Issue は Refs #N で参照する"
  fi
}

# -F <file> の中身。`-` は同じコマンドのヒアドキュメント / here-string（CMD_HEREDOC）。
message_from_file() {
  case "$1" in
    - | /dev/stdin) printf '%s' "$CMD_HEREDOC" ;;
    *) cat -- "$1" 2>/dev/null ;;
  esac
}

check_hookspath() {
  local key
  key="$(printf '%s' "${1%%=*}" | tr 'A-Z' 'a-z')"
  [[ "$key" == core.hookspath ]] && block "-c core.hooksPath でフックを差し替えることは禁止"
  return 0
}

# ---- git ---------------------------------------------------------------------------------

git_commit() {
  local -a a=("$@")
  local n=${#a[@]} i=0 j len w c v signoff=0
  while ((i < n)); do
    w="${a[i]}"
    i=$((i + 1))
    case "$w" in
      --) break ;;
      --amend) block "git commit --amend は禁止" ;;
      --no-verify) block "--no-verify は禁止。pre-commit フックを必ず通す" ;;
      --signoff) signoff=1 ;;
      --no-signoff) signoff=0 ;;
      --message=*) check_message "${w#--message=}" ;;
      --message)
        check_message "${a[i]:-}"
        i=$((i + 1))
        ;;
      --file=*) check_message "$(message_from_file "${w#--file=}")" ;;
      --file)
        check_message "$(message_from_file "${a[i]:-}")"
        i=$((i + 1))
        ;;
      --author | --date | --reuse-message | --reedit-message | --fixup | --squash | --template | --cleanup | --trailer | --pathspec-from-file)
        i=$((i + 1))
        ;;
      --*) ;;
      -?*)
        j=1
        len=${#w}
        while ((j < len)); do
          c="${w:j:1}"
          j=$((j + 1))
          case "$c" in
            s) signoff=1 ;;
            n) block "--no-verify（-n）は禁止。pre-commit フックを必ず通す" ;;
            S | u) break ;; # 値は直後に付く（-S<keyid> / -u<mode>）
            m | F | C | c | t)
              v="${w:j}"
              if [[ -z "$v" ]]; then
                v="${a[i]:-}"
                i=$((i + 1))
              fi
              [[ "$c" == m ]] && check_message "$v"
              [[ "$c" == F ]] && check_message "$(message_from_file "$v")"
              break
              ;;
          esac
        done
        ;;
    esac
  done
  ((signoff)) || block "git commit には -s/--signoff が必要（git commit -s）"
}

git_merge() {
  local -a a=("$@")
  local n=${#a[@]} i=0 j len w c v signoff=0 control=0
  while ((i < n)); do
    w="${a[i]}"
    i=$((i + 1))
    case "$w" in
      --) break ;;
      --abort | --continue | --quit) control=1 ;;
      --no-verify) block "--no-verify は禁止。フックを必ず通す" ;;
      --signoff) signoff=1 ;;
      --no-signoff) signoff=0 ;;
      --message=*) check_message "${w#--message=}" ;;
      --message)
        check_message "${a[i]:-}"
        i=$((i + 1))
        ;;
      --file=*) check_message "$(message_from_file "${w#--file=}")" ;;
      --file)
        check_message "$(message_from_file "${a[i]:-}")"
        i=$((i + 1))
        ;;
      --strategy | --strategy-option | --into-name) i=$((i + 1)) ;;
      --*) ;;
      -?*)
        j=1
        len=${#w}
        while ((j < len)); do
          c="${w:j:1}"
          j=$((j + 1))
          case "$c" in
            S) break ;;
            m | F | s | X)
              v="${w:j}"
              if [[ -z "$v" ]]; then
                v="${a[i]:-}"
                i=$((i + 1))
              fi
              [[ "$c" == m ]] && check_message "$v"
              [[ "$c" == F ]] && check_message "$(message_from_file "$v")"
              break
              ;;
          esac
        done
        ;;
    esac
  done
  ((control || signoff)) || block "git merge には --signoff が必要（--abort / --continue / --quit は除く）"
}

git_push() {
  local -a a=("$@")
  local n=${#a[@]} i=0 j len w c
  while ((i < n)); do
    w="${a[i]}"
    i=$((i + 1))
    case "$w" in
      --) break ;;
      --no-verify) block "--no-verify は禁止。pre-push フックを必ず通す" ;;
      --force | --force=* | --force-with-lease | --force-with-lease=* | --force-if-includes)
        block "git push の force（--force / --force-with-lease）は禁止"
        ;;
      --push-option | --repo | --receive-pack | --exec) i=$((i + 1)) ;;
      --*) ;;
      -?*)
        j=1
        len=${#w}
        while ((j < len)); do
          c="${w:j:1}"
          j=$((j + 1))
          case "$c" in
            f) block "git push の force（-f）は禁止" ;;
            o) break ;;
          esac
        done
        [[ "${w:1:1}" == o && ${#w} -eq 2 ]] && i=$((i + 1))
        ;;
      +*) block "git push の force（+refspec）は禁止" ;;
    esac
  done
}

# --no-verify / --hard など、他のサブコマンドの単純な語の検査。"--" 以降はパス指定なので見ない。
git_other() {
  local sub="$1" w
  shift
  for w in "$@"; do
    [[ "$w" == -- ]] && break
    [[ "$w" == --no-verify ]] && block "--no-verify は禁止。フックを必ず通す"
    [[ "$sub" == reset && "$w" == --hard ]] && block "git reset --hard は禁止"
  done
  return 0
}

analyze_git() {
  local -a a=("$@")
  local n=${#a[@]} i=0 w
  # サブコマンドの前のグローバルオプション
  while ((i < n)); do
    w="${a[i]}"
    case "$w" in
      -c)
        check_hookspath "${a[i + 1]:-}"
        i=$((i + 2))
        ;;
      --config-env=*)
        check_hookspath "${w#--config-env=}"
        i=$((i + 1))
        ;;
      --config-env)
        check_hookspath "${a[i + 1]:-}"
        i=$((i + 2))
        ;;
      -C | --git-dir | --work-tree | --namespace | --super-prefix | --attr-source) i=$((i + 2)) ;;
      -*) i=$((i + 1)) ;;
      *) break ;;
    esac
  done
  ((i < n)) || return 0
  local sub="${a[i]}"
  local -a rest=("${a[@]:i+1}")
  case "$sub" in
    commit) git_commit "${rest[@]}" ;;
    merge) git_merge "${rest[@]}" ;;
    push) git_push "${rest[@]}" ;;
    rebase) block "git rebase は禁止" ;;
    *) git_other "$sub" "${rest[@]}" ;;
  esac
}

# ---- gh ----------------------------------------------------------------------------------

analyze_gh() {
  [[ "${1:-}" == pr && "${2:-}" == merge ]] || return 0
  shift 2
  local -a a=("$@")
  local n=${#a[@]} i=0 j len w c
  while ((i < n)); do
    w="${a[i]}"
    i=$((i + 1))
    case "$w" in
      --squash | --rebase | --admin | --auto)
        block "gh pr merge ${w} は禁止。--merge（マージコミット）を使う"
        ;;
      --repo | --author-email | --body | --body-file | --subject | --match-head-commit) i=$((i + 1)) ;;
      --*) ;;
      -?*)
        j=1
        len=${#w}
        while ((j < len)); do
          c="${w:j:1}"
          j=$((j + 1))
          case "$c" in
            s | r) block "gh pr merge -${c} は禁止。--merge（マージコミット）を使う" ;;
            R | A | b | F | t)
              [[ $j -ge $len ]] && i=$((i + 1))
              break
              ;;
          esac
        done
        ;;
    esac
  done
}

# ---- コマンド単位の振り分け -------------------------------------------------------------------

# analyze_command <word>...: 1 つの単純コマンド（引用符を外した語の並び）を検査する。
analyze_command() {
  local -a a=("$@")
  local n=${#a[@]} i=0 w base
  # 環境変数の代入・予約語・ラッパーを飛ばす
  while ((i < n)); do
    w="${a[i]}"
    if [[ "$w" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
      i=$((i + 1))
      continue
    fi
    case "${w##*/}" in
      if | then | else | elif | do | while | until | '!' | '{' | time | exec | command | builtin | nohup | sudo | env | nice)
        i=$((i + 1))
        while ((i < n)) && [[ "${a[i]}" == -* ]]; do i=$((i + 1)); done
        continue
        ;;
    esac
    break
  done
  ((i < n)) || return 0
  base="${a[i]##*/}"
  local -a rest=("${a[@]:i+1}")
  case "$base" in
    git) analyze_git "${rest[@]}" ;;
    gh) analyze_gh "${rest[@]}" ;;
    eval) check_string "${rest[*]}" ;;
    bash | sh | zsh | dash | ksh)
      local k=0 m=${#rest[@]}
      while ((k < m)); do
        w="${rest[k]}"
        [[ "$w" == -* ]] || break
        if [[ "$w" != -- && "$w" != --* && "$w" == *c* ]]; then
          check_string "${rest[k + 1]:-}"
          break
        fi
        k=$((k + 1))
      done
      ;;
  esac
}

# ---- 構文解析 ---------------------------------------------------------------------------------
# S（解析対象）・I（現在位置）・LEN は check_string のローカルで、下の関数群が共有する。
# parse_list のローカル（W / word / has_word / mode など）は、そこから呼ばれる補助関数が読み書きする。

DEPTH=0

# check_string <text>: シェルの文字列を解析し、含まれる各コマンドを検査する。
check_string() {
  local S="$1" I=0 LEN=${#1}
  DEPTH=$((DEPTH + 1))
  if ((DEPTH <= 8)); then
    parse_list ""
  fi
  DEPTH=$((DEPTH - 1))
}

end_word() {
  ((has_word)) || return 0
  case "$mode" in
    redir) ;;
    heredoc)
      hd_delims+=("$word")
      hd_strip+=("$strip")
      ;;
    here) CMD_HEREDOC="$CMD_HEREDOC$word"$'\n' ;;
    *) W+=("$word") ;;
  esac
  mode=""
  word=""
  has_word=0
}

end_cmd() {
  if ((${#W[@]} > 0)); then
    analyze_command "${W[@]}"
  fi
  W=()
  CMD_HEREDOC=""
}

# 改行の直後から、保留中のヒアドキュメントの本文を読み飛ばして CMD_HEREDOC に溜める。
flush_heredocs() {
  local k=0 delim rest line cmp nl=$'\n' tab=$'\t' # "${var%%$'\n'*}" は bash 3.2 で解釈されないので変数に入れる
  while ((k < ${#hd_delims[@]})); do
    delim="${hd_delims[k]}"
    while ((I < LEN)); do
      rest="${S:I}"
      line="${rest%%"$nl"*}"
      I=$((I + ${#line} + 1))
      cmp="$line"
      if [[ "${hd_strip[k]}" == 1 ]]; then
        while [[ "$cmp" == "$tab"* ]]; do cmp="${cmp#"$tab"}"; done
      fi
      [[ "$cmp" == "$delim" ]] && break
      CMD_HEREDOC="$CMD_HEREDOC$line"$'\n'
    done
    k=$((k + 1))
  done
  hd_delims=()
  hd_strip=()
}

handle_redirect() {
  if ((has_word)) && [[ -z "$mode" && "$word" =~ ^[0-9]+$ ]]; then
    word=""
    has_word=0 # 2>&1 の "2"
  else
    end_word
  fi
  [[ "${S:I:1}" == "&" ]] && I=$((I + 1)) # &>file
  case "${S:I:3}" in
    '<<<'*)
      mode=here
      I=$((I + 3))
      ;;
    '<<-'*)
      mode=heredoc
      strip=1
      I=$((I + 3))
      ;;
    '<<'*)
      mode=heredoc
      strip=0
      I=$((I + 2))
      ;;
    *)
      while ((I < LEN)); do
        case "${S:I:1}" in
          '<' | '>' | '&' | '|') I=$((I + 1)) ;;
          *) break ;;
        esac
      done
      mode=redir
      ;;
  esac
}

read_squote() {
  local rest lit sq="'"
  I=$((I + 1))
  rest="${S:I}"
  lit="${rest%%"$sq"*}"
  word="$word$lit"
  has_word=1
  I=$((I + ${#lit} + 1))
}

# $'...'（ANSI-C クォート）。\' だけ解釈し、他の \ はそのまま残す。
read_ansi_quote() {
  local c
  I=$((I + 2))
  while ((I < LEN)); do
    c="${S:I:1}"
    if [[ "$c" == "'" ]]; then
      I=$((I + 1))
      break
    elif [[ "$c" == '\' ]]; then
      if [[ "${S:I+1:1}" == "'" ]]; then
        word="$word'"
      else
        word="$word\\${S:I+1:1}"
      fi
      I=$((I + 2))
    else
      word="$word$c"
      I=$((I + 1))
    fi
  done
  has_word=1
}

# $(...) / $((...))。$(...) は中のコマンドを検査し、中身の文字列をそのまま語に足す
# （-m "$(cat <<'EOF' ... EOF)" の本文を閉じキーワード検査に回すため）。
read_dollar_paren() {
  local start depth c len
  if [[ "${S:I:3}" == '$((' ]]; then
    I=$((I + 3))
    depth=2
    while ((I < LEN && depth > 0)); do
      c="${S:I:1}"
      [[ "$c" == "(" ]] && depth=$((depth + 1))
      [[ "$c" == ")" ]] && depth=$((depth - 1))
      I=$((I + 1))
    done
    has_word=1
    return 0
  fi
  I=$((I + 2))
  start=$I
  parse_list ")"
  len=$((I - start - 1))
  ((len < 0)) && len=0 # ")" で閉じていない
  word="$word${S:start:len}"
  has_word=1
}

read_backtick() {
  local start c inner
  I=$((I + 1))
  start=$I
  while ((I < LEN)); do
    c="${S:I:1}"
    [[ "$c" == '`' ]] && break
    [[ "$c" == '\' ]] && I=$((I + 1))
    I=$((I + 1))
  done
  inner="${S:start:I-start}"
  I=$((I + 1))
  check_string "$inner"
  word="$word$inner"
  has_word=1
}

read_dquote() {
  local c n
  I=$((I + 1))
  has_word=1
  while ((I < LEN)); do
    c="${S:I:1}"
    case "$c" in
      '"')
        I=$((I + 1))
        return 0
        ;;
      '\')
        n="${S:I+1:1}"
        case "$n" in
          '"' | '\' | '$' | '`') word="$word$n" ;;
          $'\n') ;;
          *) word="$word\\$n" ;;
        esac
        I=$((I + 2))
        ;;
      '$')
        if [[ "${S:I+1:1}" == "(" ]]; then
          read_dollar_paren
        else
          word="$word$"
          I=$((I + 1))
        fi
        ;;
      '`') read_backtick ;;
      *)
        word="$word$c"
        I=$((I + 1))
        ;;
    esac
  done
}

# parse_list <closer>: I の位置から closer（")" または空 = 文字列の終わり）まで読み、
# 区切り（改行 ; && || | &）ごとに単純コマンドを analyze_command へ渡す。
parse_list() {
  local closer="$1"
  local -a W=() hd_delims=() hd_strip=()
  local word="" has_word=0 mode="" strip=0 CMD_HEREDOC=""
  local c

  while ((I < LEN)); do
    c="${S:I:1}"
    case "$c" in
      ' ' | $'\t')
        end_word
        I=$((I + 1))
        ;;
      $'\n')
        end_word
        I=$((I + 1))
        ((${#hd_delims[@]} > 0)) && flush_heredocs
        end_cmd
        ;;
      '\')
        if [[ "${S:I+1:1}" == $'\n' ]]; then
          I=$((I + 2))
        else
          word="$word${S:I+1:1}"
          has_word=1
          I=$((I + 2))
        fi
        ;;
      "'") read_squote ;;
      '"') read_dquote ;;
      '`') read_backtick ;;
      '$')
        case "${S:I+1:1}" in
          '(') read_dollar_paren ;;
          "'") read_ansi_quote ;;
          *)
            word="$word$"
            has_word=1
            I=$((I + 1))
            ;;
        esac
        ;;
      '#')
        if ((has_word)); then
          word="$word#"
          I=$((I + 1))
        else
          while ((I < LEN)) && [[ "${S:I:1}" != $'\n' ]]; do I=$((I + 1)); done
        fi
        ;;
      '<' | '>') handle_redirect ;;
      '&')
        if [[ "${S:I+1:1}" == ">" ]]; then
          handle_redirect
        else
          end_word
          while [[ "${S:I:1}" == '&' || "${S:I:1}" == ';' || "${S:I:1}" == '|' ]]; do I=$((I + 1)); done
          end_cmd
        fi
        ;;
      ';' | '|')
        end_word
        while [[ "${S:I:1}" == '&' || "${S:I:1}" == ';' || "${S:I:1}" == '|' ]]; do I=$((I + 1)); done
        end_cmd
        ;;
      '(')
        end_word
        end_cmd
        I=$((I + 1))
        ;;
      ')')
        end_word
        end_cmd
        I=$((I + 1))
        [[ "$closer" == ")" ]] && return 0
        ;;
      *)
        word="$word$c"
        has_word=1
        I=$((I + 1))
        ;;
    esac
  done
  end_word
  end_cmd
}

# ---- main --------------------------------------------------------------------------------

if ! command -v jq >/dev/null 2>&1; then
  echo "git-guard: jq が無いのでガードを実行できない（コマンドは止めない）" >&2
  exit 0
fi

cmd_text="$(jq -r '.tool_input.command // empty' 2>/dev/null)"
[[ -n "$cmd_text" ]] || exit 0

# git / gh を含まないコマンドは解析しない
case "$cmd_text" in
  *git* | *gh*) ;;
  *) exit 0 ;;
esac

check_string "$cmd_text"
exit 0
