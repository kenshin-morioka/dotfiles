# shellcheck shell=bash

# FPATH は export されて入れ子のシェルで重複し、compinit のキャッシュが毎回無効になるため重複を除く
# shellcheck disable=SC2034
typeset -U fpath path

umask 022
limit coredumpsize 0

for brew_bin in /opt/homebrew/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
  [[ -x "$brew_bin" ]] && eval "$("$brew_bin" shellenv)" && break
done
unset brew_bin
export COWPATH="$HOME/.cowsay/cows:${HOMEBREW_PREFIX}/opt/cowsay/share/cowsay/cows"
eval "$(direnv hook zsh)"
eval "$(starship init zsh)"
eval "$(atuin init zsh --disable-up-arrow)"

# EDITOR=nvim だと zsh は viins を既定にし、sheldon で読むプラグインのバインドが emacs キーマップに乗らないため、
# sheldon のロードより前に切り替える
bindkey -e
bindkey '^[[1;3D' backward-word
bindkey '^[[1;3C' forward-word
bindkey '^[OH' beginning-of-line
bindkey '^[OF' end-of-line

eval "$(sheldon source)"

# zsh-completions の fpath 追加より後に置く必要がある
autoload -Uz compinit && compinit

# mise は compinit が未実行だと自分で実行し、fpath が揃う前のキャッシュを書くため compinit より後に置く。
# zoxide は compinit の後でないと z の補完を登録しない
eval "$(mise activate zsh)"
eval "$(zoxide init zsh)"

alias ls='eza --group-directories-first'
alias cat='bat --paging=never'
alias vim='nvim'
alias midna='pi'
# BSD sed は \s 非対応のため [[:space:]] を使う
alias -g lb='`git branch | fzf --prompt "GIT BRANCH> " | sed -e "s/^\*[[:space:]]*//"`'
alias de='docker exec -it $(docker ps | fzf | cut -d " " -f 1) /bin/bash'

if [[ $(uname) = "Darwin" ]]; then
  alias ldd="echo ldd is not on OSX. use otool -L."
  alias strace="echo strace is not on OSX. use dtruss"
fi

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
  abbr -S tm='tmux-attach-select'
  abbr -S tma='tmux-attach-all-in-wezterm-tabs'
  abbr -S crb='cargo-run-bin-select'
  abbr -S cg='cargo-subcommand-select'
} >> /dev/null

function select-ai-cli() {
  local -a choices
  local selected
  choices=()
  command -v claude &>/dev/null && choices+=(claude)
  whence -p agy &>/dev/null && choices+=(agy)
  whence -p codex &>/dev/null && choices+=(codex)
  whence -p pi &>/dev/null && choices+=(midna)
  (( ${#choices} > 0 )) || return
  selected=$(print -rl -- "${choices[@]}" | fzf --height=40% --reverse --prompt='AI> ') || return
  if [[ "$selected" = codex ]]; then
    codex "$@"
  elif [[ "$selected" = midna ]]; then
    pi "$@"
  else
    command "$selected" "$@"
  fi
}

function codex() {
  command codex --profile dotfiles "$@"
}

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

  for worktree in "${worktrees[@]}"; do
    local name="${worktree:t}"
    wezterm cli spawn --new-window --cwd "$PWD/$worktree" -- claude --resume
    echo "Spawned: $name"
  done
}

function _find-cargo-project-dir() {
  local project_dir="$PWD"
  while [ "$project_dir" != "/" ] && [ ! -f "$project_dir/Cargo.toml" ]; do
    project_dir="$(dirname "$project_dir")"
  done
  if [ ! -f "$project_dir/Cargo.toml" ]; then
    echo "Cargo.toml not found" >&2
    return 1
  fi
  echo "$project_dir"
}

function cargo-run-bin-select() {
  local project_dir
  project_dir=$(_find-cargo-project-dir) || return 1

  local targets
  targets=$(cargo metadata --no-deps --format-version 1 --manifest-path "$project_dir/Cargo.toml" |
    jq -r '.packages[].targets[] | select(.kind | index("bin")) | .name')
  if [ -z "$targets" ]; then
    echo "no bin targets in $project_dir"
    return 1
  fi

  local bin
  bin=$(echo "$targets" | fzf --height=40% --reverse --prompt="cargo run --bin> ")
  if [ -n "$bin" ]; then
    (cd "$project_dir" && cargo run --bin "$bin")
  fi
}

function cargo-subcommand-select() {
  local project_dir
  project_dir=$(_find-cargo-project-dir) || return 1

  local subcmd
  subcmd=$(print -rl -- run build test check clippy fmt doc clean | fzf --height=40% --reverse --prompt="cargo> ")
  if [ -n "$subcmd" ]; then
    (cd "$project_dir" && cargo "$subcmd")
  fi
}

function tmux-attach-select() {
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

# WezTerm のタブ名 (title.tab_title) は cwd から決まるため、セッションの cwd で起動する
function tmux-attach-all-in-wezterm-tabs() {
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
    # display-message はクライアント状態により別セッションの cwd を返すことがあるため使わない
    cwd=$(tmux list-panes -t "${session}:" -F '#{?pane_active,#{pane_current_path},}' 2>/dev/null | grep -v '^$' | head -1)
    if [ -n "$cwd" ] && [ -d "$cwd" ]; then
      wezterm cli spawn --cwd "$cwd" -- tmux attach -t "$session"
    else
      wezterm cli spawn -- tmux attach -t "$session"
    fi
    echo "Spawned tab: $session ($cwd)"
  done <<< "$sessions"
}

export FZF_DEFAULT_COMMAND='fd --type f --hidden --follow --exclude .git'
export FZF_CTRL_T_COMMAND="$FZF_DEFAULT_COMMAND"
export FZF_ALT_C_COMMAND='fd --type d --hidden --follow --exclude .git'


autoload -Uz chpwd_recent_dirs cdr add-zsh-hook
add-zsh-hook chpwd chpwd_recent_dirs

# WSL: WezTerm が新規タブ・分割で現在のディレクトリを引き継げるよう、プロンプトごとに OSC 7 で通知する。
# 通知が無いと Windows 側のディレクトリ (/mnt/c/...) で開き、starship の走査もタイムアウトする。
# ホスト名は localhost にする ($(hostname) では WSL のパスとして解釈されず / で開いた)
if [[ -n "$WSL_DISTRO_NAME" ]]; then
  function report-cwd-via-osc7() {
    # shellcheck disable=SC1003
    printf '\033]7;file://localhost%s\033\\' "${PWD// /%20}"
  }
  add-zsh-hook precmd report-cwd-via-osc7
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

setopt EXTENDED_HISTORY
setopt hist_ignore_all_dups
setopt hist_ignore_space
setopt hist_verify
setopt hist_reduce_blanks
setopt hist_save_no_dups
setopt hist_no_store
setopt hist_expand
setopt share_history

export LISTMAX=50
unsetopt bg_nice
setopt list_packed
setopt no_beep
unsetopt list_types

# shellcheck disable=SC1090
[[ "$TERM_PROGRAM" == "kiro" ]] && . "$(kiro --locate-shell-integration-path zsh)"

# shellcheck disable=SC1090,SC1091
[ -f "$HOME/.zshrc.local" ] && source "$HOME/.zshrc.local"

# shellcheck disable=SC1091
[ -f "${HOME}/.config/vite-plus/env" ] && . "${HOME}/.config/vite-plus/env"
