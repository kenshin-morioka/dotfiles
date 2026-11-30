# shellcheck shell=bash
# Go (PATH で ${GOPATH}/bin を参照するため PATH より前に定義する)
export GOPATH="${HOME}/go"

# PATH (非対話シェルでも通す必要があるものはここに集約する)
export PATH="${HOME}/.local/bin:/usr/local/sbin:${GOPATH}/bin:${PATH}"
# WezTerm の CLI (macOS のみ。WSL では WezTerm は Windows 側で動く)
[[ "$OSTYPE" == darwin* ]] && export PATH="/Applications/WezTerm.app/Contents/MacOS:${PATH}"
export PATH="${HOME}/.cargo/bin:${PATH}"
# Lean (elan 公式インストーラが lean / lake のプロキシを置く)
export PATH="${HOME}/.elan/bin:${PATH}"
# 非対話シェルでは .zshrc の mise activate が走らないため shims で mise 管理ツールを通す
export PATH="${HOME}/.local/share/mise/shims:${PATH}"

# Locale
export LANG="en_US.UTF-8"
export LC_ALL="en_US.UTF-8"

# Editor
export EDITOR=nvim
export GIT_EDITOR="${EDITOR}"

# History
export HISTFILE="${XDG_STATE_HOME:-${HOME}/.local/state}/zsh/history"
[ -d "$(dirname "${HISTFILE}")" ] || mkdir -p "$(dirname "${HISTFILE}")"
export HISTSIZE=100000
export SAVEHIST=100000

# Vite+ bin (https://viteplus.dev)
# shellcheck disable=SC1091
[ -f "${HOME}/.config/vite-plus/env" ] && . "${HOME}/.config/vite-plus/env"
