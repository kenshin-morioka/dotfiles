# shellcheck shell=bash
# ====================
# 環境変数
# ====================
# PATH は非対話シェルでも通るよう zsh/.zshenv に集約している
# COWPATH は Homebrew の prefix が決まる brew shellenv の後で設定する (Tools & Environment 節)

# ====================
# Basic Settings
# ====================
umask 022
limit coredumpsize 0

# ====================
# Tools & Environment
# ====================
# Homebrew の場所は macOS (Apple Silicon) と Linuxbrew で異なる
for brew_bin in /opt/homebrew/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
  [[ -x "$brew_bin" ]] && eval "$("$brew_bin" shellenv)" && break
done
unset brew_bin
export COWPATH="$HOME/.cowsay/cows:${HOMEBREW_PREFIX}/opt/cowsay/share/cowsay/cows"
eval "$(mise activate zsh)"
eval "$(direnv hook zsh)"
eval "$(starship init zsh)"
eval "$(zoxide init zsh)"
# --disable-up-arrow: 上矢印は従来の zsh 履歴のまま、Ctrl-R のみ atuin にする
eval "$(atuin init zsh --disable-up-arrow)"

# ====================
# Key Bindings
# ====================
# EDITOR=nvim だと zsh は viins をデフォルトキーマップにするため、
# プラグイン (zsh-abbr 等) のバインドが emacs キーマップに乗るよう
# sheldon のロードより前に emacs モードへ切り替えておく
bindkey -e
bindkey '^[[1;3D' backward-word
bindkey '^[[1;3C' forward-word
bindkey '^[OH' beginning-of-line
bindkey '^[OF' end-of-line

# ====================
# Plugins (sheldon)
# ====================
# プラグイン定義は ~/.config/sheldon/plugins.toml (sheldon/plugins.toml)
eval "$(sheldon source)"

# oh-my-zsh 廃止に伴い自前で実行する。zsh-completions の fpath 追加より後に置くこと
autoload -Uz compinit && compinit

# ====================
# Aliases
# ====================
alias ls='eza --group-directories-first'
alias cat='bat --paging=never'
alias vim='nvim'
alias midna='pi'
# BSD sed は \s 非対応のため [[:space:]] を使う。fzf は単一選択なので head は不要
alias -g lb='`git branch | fzf --prompt "GIT BRANCH> " | sed -e "s/^\*[[:space:]]*//"`'
alias de='docker exec -it $(docker ps | fzf | cut -d " " -f 1) /bin/bash'

if [[ $(uname) = "Darwin" ]]; then
  alias ldd="echo ldd is not on OSX. use otool -L."
  alias strace="echo strace is not on OSX. use dtruss"
fi

# ====================
# Abbreviations
# ====================
{
  abbr -S ll='eza -l --git --group-directories-first'
  abbr -S la='eza -a --group-directories-first'
  abbr -S lla='eza -la --git --group-directories-first'
  abbr -S v='vim'
  abbr -S g='git'
  # dc は電卓コマンド /usr/bin/dc と同名のため --force が必要
  abbr -S --force dc='docker compose'
  abbr -S gco='git checkout'
  abbr -S gst='git status'
  abbr -S gsw='git switch'
  abbr -S gbr='git branch'
  abbr -S gb='gh browse'
  abbr -S gfe='git fetch'
  abbr -S gpl='git pull'
  abbr -S gad='git add'
  abbr -S gcm='git commit'
  abbr -S gmg='git merge --no-ff'
  abbr -S gpoh='git push origin HEAD'
  abbr -S lg='lazygit'
  abbr -S c='select-ai-cli'
  abbr -S cct='claude --continue'
  abbr -S cr='claude --resume'
  abbr -S crs='claude --resume '
  abbr -S cl='clear'
  abbr -S cwr='claude-worktree-resume'
  abbr -S cwra='claude-worktree-resume-all'
  abbr -S m='midna'
  abbr -S mr='midna --resume'
  abbr -S t='tmux'
  abbr -S tk='tmux kill-session'
  abbr -S tka='tmux kill-server'
  abbr -S tkr='rm -f ~/.local/share/tmux/resurrect/last'
} >> /dev/null

# ====================
# Functions
# ====================
function select-ai-cli() {
  local -a choices
  local selected
  choices=()
  command -v claude &>/dev/null && choices+=(claude)
  command -v agy &>/dev/null && choices+=(agy)
  whence -p codex &>/dev/null && choices+=(codex)
  whence -p pi &>/dev/null && choices+=(midna)
  (( ${#choices} > 0 )) || return
  selected=$(print -rl -- "${choices[@]}" | fzf --height=40% --reverse --prompt='AI> ') || return
  if [[ "$selected" = codex ]]; then
    codex "$@"
  elif [[ "$selected" = midna ]]; then
    # midna は pi の alias で command では解決できないため pi を直接呼ぶ
    pi "$@"
  else
    command "$selected" "$@"
  fi
}

# 共有設定をプロファイルとして適用し、信頼済みプロジェクトなどの自動生成設定はローカルに保持する
function codex() {
  command codex --profile dotfiles "$@"
}

# 起動前に 1 秒だけ cmatrix を流す遊び。cmatrix / timeout が無い環境では素直に nvim を起動する
function nvim() {
  if command -v cmatrix &>/dev/null; then
    if command -v gtimeout &>/dev/null; then
      gtimeout 1 cmatrix -u 1
    elif command -v timeout &>/dev/null; then
      timeout 1 cmatrix -u 1
    fi
  fi
  command nvim "$@"
}

# ====================
# Claude Worktree Resume
# ====================
function claude-worktree-resume() {
  local worktree_dir=".claude/worktrees"
  if [ ! -d "$worktree_dir" ]; then
    echo "No worktrees found in $worktree_dir"
    return 1
  fi

  local selected
  selected=$(find "$worktree_dir" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | fzf --prompt "WORKTREE> ")
  if [ -n "$selected" ]; then
    (cd "$worktree_dir/$selected" && claude --resume)
  fi
}

function claude-worktree-resume-all() {
  local worktree_dir=".claude/worktrees"
  if [ ! -d "$worktree_dir" ]; then
    echo "No worktrees found in $worktree_dir"
    return 1
  fi

  local worktrees=("$worktree_dir"/*(N/))
  if [ ${#worktrees[@]} -eq 0 ]; then
    echo "No worktrees found in $worktree_dir"
    return 1
  fi

  for wt in "${worktrees[@]}"; do
    local name="${wt:t}"
    wezterm cli spawn --new-window --cwd "$PWD/$wt" -- claude --resume
    echo "Spawned: $name"
  done
}

# ====================
# cargo
# ====================
function _cargo-project-root() {
  local proj="$PWD"
  while [ "$proj" != "/" ] && [ ! -f "$proj/Cargo.toml" ]; do
    proj="$(dirname "$proj")"
  done
  if [ ! -f "$proj/Cargo.toml" ]; then
    echo "Cargo.toml not found" >&2
    return 1
  fi
  echo "$proj"
}

# cargo metadata から列挙するので src/bin/foo/main.rs 形式や [[bin]] 定義も拾える
function crb() {
  local proj
  proj=$(_cargo-project-root) || return 1

  local targets
  targets=$(cargo metadata --no-deps --format-version 1 --manifest-path "$proj/Cargo.toml" |
    jq -r '.packages[].targets[] | select(.kind | index("bin")) | .name')
  if [ -z "$targets" ]; then
    echo "no bin targets in $proj"
    return 1
  fi

  local bin
  bin=$(echo "$targets" | fzf --height=40% --reverse --prompt="cargo run --bin> ")
  if [ -n "$bin" ]; then
    (cd "$proj" && cargo run --bin "$bin")
  fi
}

function cg() {
  local proj
  proj=$(_cargo-project-root) || return 1

  local subcmd
  subcmd=$(print -rl -- run build test check clippy fmt doc clean | fzf --height=40% --reverse --prompt="cargo> ")
  if [ -n "$subcmd" ]; then
    (cd "$proj" && cargo "$subcmd")
  fi
}

# ====================
# tmux
# ====================
function tm() {
  if ! command -v tmux &>/dev/null; then
    echo "tmux is not installed"
    return 1
  fi

  local sessions
  sessions=$(tmux list-sessions -F '#S' 2>/dev/null)

  if [ -z "$sessions" ]; then
    tmux new
    return
  fi

  local session
  session=$(echo "$sessions" | fzf --height 40% --reverse --prompt='tmux> ')
  [ -n "$session" ] && tmux a -t "$session"
}

# 各タブはそのセッションのアクティブペイン cwd で起動するため、
# WezTerm のタブ名 (format.tab_label) がリポジトリ名等を解決できる
function tma() {
  if ! command -v tmux &>/dev/null; then
    echo "tmux is not installed"
    return 1
  fi
  if ! command -v wezterm &>/dev/null; then
    echo "wezterm cli not available"
    return 1
  fi

  local sessions
  sessions=$(tmux list-sessions -F '#S' 2>/dev/null)

  if [ -z "$sessions" ]; then
    echo "No tmux sessions found"
    return 1
  fi

  while IFS= read -r session; do
    local cwd
    # display-message はクライアント状態を参照することがあり、対象セッションと
    # 異なる cwd を返す場合があるため、list-panes で確実にセッションのアクティブ
    # ペインを特定して cwd を取る
    cwd=$(tmux list-panes -t "${session}:" -F '#{?pane_active,#{pane_current_path},}' 2>/dev/null | grep -v '^$' | head -1)
    if [ -n "$cwd" ] && [ -d "$cwd" ]; then
      wezterm cli spawn --cwd "$cwd" -- tmux attach -t "$session"
    else
      wezterm cli spawn -- tmux attach -t "$session"
    fi
    echo "Spawned tab: $session ($cwd)"
  done <<< "$sessions"
}

# ====================
# fzf
# ====================
export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
export FZF_ALT_C_COMMAND='fd --type d --hidden --follow --exclude .git'


# cdr の初期化 (fzf-cdr が `cdr -l` を使うために必要)
autoload -Uz chpwd_recent_dirs cdr add-zsh-hook
add-zsh-hook chpwd chpwd_recent_dirs

# WSL: WezTerm が新規タブ・分割で現在のディレクトリを引き継げるよう、プロンプトごとに OSC 7 で通知する。
# 通知が無いと Windows 側のディレクトリ (/mnt/c/...) で開き、starship の走査もタイムアウトする。
# ホスト名は localhost にする ($(hostname) では WSL のパスとして解釈されず / で開いた)
if [[ -n "$WSL_DISTRO_NAME" ]]; then
  function osc7-cwd() {
    # shellcheck disable=SC1003
    printf '\033]7;file://localhost%s\033\\' "${PWD// /%20}"
  }
  add-zsh-hook precmd osc7-cwd
fi

# shellcheck disable=SC2153
function fzf-get-destination-from-cdr() {
  cdr -l |
    sed -e 's/^[[:digit:]]*[[:blank:]]*//' |
    fzf --query "$LBUFFER"
}

# shellcheck disable=SC2034
function fzf-cdr() {
  local destination
  destination="$(fzf-get-destination-from-cdr)"
  if [ -n "$destination" ]; then
    BUFFER="cd $destination"
    zle accept-line
  else
    zle reset-prompt
  fi
}
zle -N fzf-cdr
bindkey '^u' fzf-cdr

# ====================
# History
# ====================
setopt EXTENDED_HISTORY
setopt hist_ignore_all_dups
setopt hist_ignore_space
setopt hist_verify
setopt hist_reduce_blanks
setopt hist_save_no_dups
setopt hist_no_store
setopt hist_expand
setopt share_history

# ====================
# Other
# ====================
export LISTMAX=50
unsetopt bg_nice
setopt list_packed
setopt no_beep
unsetopt list_types

# ====================
# IDE Integration
# ====================
# shellcheck disable=SC1090
[[ "$TERM_PROGRAM" == "kiro" ]] && . "$(kiro --locate-shell-integration-path zsh)"

# ====================
# Machine Local Settings
# ====================
# マシン固有の設定 (git 追跡外)
# shellcheck disable=SC1090,SC1091
[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"

# Vite+ bin (https://viteplus.dev)
# shellcheck disable=SC1091
[ -f "${HOME}/.config/vite-plus/env" ] && . "${HOME}/.config/vite-plus/env"
