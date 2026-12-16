#!/usr/bin/env bats
# 全リポジトリ共通ゲート (git/hooks/ と git/gate.gitconfig) のテスト
# - 実際の git 設定に触れないよう、HOME と GIT_CONFIG_GLOBAL をテスト用の一時ディレクトリに向ける
# - 本番と同じく ~/.config/git/{hooks,gate.gitconfig} へのリンクと include で core.hooksPath を有効にする。
#   gate-dispatch.sh の実行権限や hook 名のリンクが欠けていてもテスト失敗として検出できる
# - PATH にスタブ (pre-commit / typos / shellcheck) を置き、呼び出しをログファイルで検証する。
#   最後のテストだけは実物の pre-commit などを使う (無ければ skip)
# - GATE_TEST_BASH=/bin/bash のように指定すると、hook とスタブをその bash で動かす (macOS の bash 3.2 での確認用。
#   bats 自体は bash 3.2 だと日本語のテスト名を扱えないため、bats は別の bash で動かす)
# hook の本文は hook の実行時に展開させるため、単一引用符で渡している
# shellcheck disable=SC2016

bats_require_minimum_version 1.5.0

setup() {
  ORIG_PATH=$PATH
  ORIG_HOME=$HOME
  # macOS の一時ディレクトリはリンク (/var -> /private/var) 配下のため、実パスにそろえる
  TMP=$(cd -P "$BATS_TEST_TMPDIR" && pwd -P)
  GATE_DIR="$TMP/gate"
  STUB_BIN="$TMP/stubbin"
  REPO="$TMP/repo"
  export GATE_STUB_LOG="$TMP/stub.log"
  export GATE_STUB_ENV_LOG="$TMP/stub-env.log"

  # dotfiles の git/ と同じ配置 (hooks/ の親に設定ファイルがある) を再現する
  mkdir -p "$GATE_DIR" "$STUB_BIN"
  cp -Rp "$BATS_TEST_DIRNAME/../git/hooks" "$GATE_DIR/"
  cp "$BATS_TEST_DIRNAME/../git/gate.gitconfig" "$BATS_TEST_DIRNAME/../git/pre-commit-global.yaml" \
    "$BATS_TEST_DIRNAME/../git/typos-global.toml" "$GATE_DIR/"

  # mise run link と同じリンクを張り、~/.gitconfig から include する
  export HOME="$TMP/home"
  export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
  export GIT_CONFIG_NOSYSTEM=1
  mkdir -p "$HOME/.config/git"
  ln -s "$GATE_DIR/hooks" "$HOME/.config/git/hooks"
  ln -s "$GATE_DIR/gate.gitconfig" "$HOME/.config/git/gate.gitconfig"
  HOOKS="$HOME/.config/git/hooks"
  cat >"$GIT_CONFIG_GLOBAL" <<'EOF'
[include]
	path = ~/.config/git/gate.gitconfig
[user]
	name = test
	email = test@example.com
[init]
	defaultBranch = main
[protocol "file"]
	allow = always
EOF

  # スタブ: 呼び出し (引数) と環境 (SKIP / GLOBAL_GATE_HOME / 作業ディレクトリ) をログに残して成功する
  for tool in pre-commit typos shellcheck; do
    cat >"$STUB_BIN/$tool" <<'EOS'
#!/usr/bin/env bash
echo "$(basename "$0") $*" >>"$GATE_STUB_LOG"
echo "$(basename "$0") SKIP=${SKIP:-} GLOBAL_GATE_HOME=${GLOBAL_GATE_HOME:-} PWD=$PWD" >>"$GATE_STUB_ENV_LOG"
EOS
    chmod +x "$STUB_BIN/$tool"
  done
  : >"$GATE_STUB_LOG"
  : >"$GATE_STUB_ENV_LOG"
  BASH_BIN="$TMP/bashbin"
  mkdir -p "$BASH_BIN"
  if [ -n "${GATE_TEST_BASH:-}" ]; then
    ln -s "$GATE_TEST_BASH" "$BASH_BIN/bash"
  fi
  export PATH="$STUB_BIN:$BASH_BIN:$PATH"

  # テスト用リポジトリ (初期コミットは pre-commit を介さずに作る)
  git init -q "$REPO"
  echo "hello" >"$REPO/README.md"
  git -C "$REPO" add README.md
  git -C "$REPO" commit --no-verify -qm "init"
  cd "$REPO" || return 1
}

# 変更を stage する
stage_change() {
  echo "change" >>README.md
  git add README.md
}

# ローカル hook (<git-dir>/hooks/<name>) を作る。第 3 引数で git-dir を指定できる (既定は $REPO/.git)
make_local_hook() {
  local name="$1" body="$2" git_dir="${3:-$REPO/.git}"
  mkdir -p "$git_dir/hooks"
  printf '#!/usr/bin/env bash\n%s\n' "$body" >"$git_dir/hooks/$name"
  chmod +x "$git_dir/hooks/$name"
}

# hook が使うコマンドと、指定したスタブだけを置いた PATH 用ディレクトリを作る
# (ランナーに入っている pre-commit / shellcheck 等の影響を受けないように)
make_min_path() {
  local dir="$TMP/minbin" cmd
  mkdir -p "$dir"
  # bash は GATE_TEST_BASH を反映するため、現在の PATH から探す
  for cmd in bash git basename dirname readlink sed grep; do
    ln -sf "$(command -v "$cmd")" "$dir/$cmd"
  done
  for cmd in "$@"; do
    ln -sf "$STUB_BIN/$cmd" "$dir/$cmd"
  done
  echo "$dir"
}

@test "素のリポジトリで共通 suite が呼ばれ、設定ファイルの場所が渡される" {
  stage_change
  run "$HOOKS/pre-commit"
  [ "$status" -eq 0 ]
  grep -qx "pre-commit run --config $GATE_DIR/pre-commit-global.yaml" "$GATE_STUB_LOG"
  grep -q "GLOBAL_GATE_HOME=$GATE_DIR " "$GATE_STUB_ENV_LOG"
  # typos / shellcheck は共通 suite (pre-commit) の中で呼ばれ、直接は呼ばれない
  run ! grep -q "^typos " "$GATE_STUB_LOG"
}

@test "git commit でローカル hook が連鎖実行され、共通 suite も呼ばれる" {
  make_local_hook pre-commit 'echo "local-pre-commit" >>"$GATE_STUB_LOG"'
  stage_change
  run git commit -qm test
  [ "$status" -eq 0 ]
  grep -qx "local-pre-commit" "$GATE_STUB_LOG"
  grep -q "^pre-commit run --config" "$GATE_STUB_LOG"
  # ローカル hook がある場合、リポジトリ設定の代わりの実行はしない
  run ! grep -qx "pre-commit run" "$GATE_STUB_LOG"
}

@test "ローカル hook が無くリポジトリ設定がある場合は、リポジトリ設定も実行する" {
  printf 'repos: []\n' >.pre-commit-config.yaml
  git add .pre-commit-config.yaml
  stage_change
  run "$HOOKS/pre-commit"
  [ "$status" -eq 0 ]
  grep -qx "pre-commit run" "$GATE_STUB_LOG"
  grep -q "^pre-commit run --config" "$GATE_STUB_LOG"
}

@test "gate.skip=true で共通 suite は呼ばれないが連鎖はされる" {
  git config gate.skip true
  make_local_hook pre-commit 'echo "local-pre-commit" >>"$GATE_STUB_LOG"'
  stage_change
  run git commit -qm test
  [ "$status" -eq 0 ]
  grep -qx "local-pre-commit" "$GATE_STUB_LOG"
  run ! grep -q "pre-commit run" "$GATE_STUB_LOG"
}

@test "GLOBAL_GATE_SKIP=1 で共通 suite は呼ばれない" {
  stage_change
  GLOBAL_GATE_SKIP=1 run git commit -qm test
  [ "$status" -eq 0 ]
  run ! grep -q "pre-commit run" "$GATE_STUB_LOG"
}

@test "共通 suite の hook をすべて含むリポジトリ設定があると、共通 suite は省略される" {
  cp "$GATE_DIR/pre-commit-global.yaml" .pre-commit-config.yaml
  git add .pre-commit-config.yaml
  stage_change
  run "$HOOKS/pre-commit"
  [ "$status" -eq 0 ]
  grep -qx "pre-commit run" "$GATE_STUB_LOG"
  run ! grep -q "pre-commit run --config" "$GATE_STUB_LOG"
}

@test "共通 suite の一部の hook しか含まないリポジトリ設定では、共通 suite も実行する" {
  # repo の URL はそろっているが、check-json などが無い
  cat >.pre-commit-config.yaml <<'EOF'
repos:
  - repo: https://github.com/gitleaks/gitleaks
    rev: v8.30.1
    hooks:
      - id: gitleaks
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v6.0.0
    hooks:
      - id: trailing-whitespace
EOF
  git add .pre-commit-config.yaml
  stage_change
  run "$HOOKS/pre-commit"
  [ "$status" -eq 0 ]
  grep -qx "pre-commit run" "$GATE_STUB_LOG"
  grep -q "^pre-commit run --config" "$GATE_STUB_LOG"
}

@test "コメントアウトされた hook は、リポジトリ設定に含まれるとみなさない" {
  sed 's/- id: check-json/# - id: check-json/' "$GATE_DIR/pre-commit-global.yaml" >.pre-commit-config.yaml
  git add .pre-commit-config.yaml
  stage_change
  run "$HOOKS/pre-commit"
  [ "$status" -eq 0 ]
  grep -q "^pre-commit run --config" "$GATE_STUB_LOG"
}

@test "pre-commit が PATH に無いと警告して 0 で終わる" {
  stage_change
  min_path=$(make_min_path)
  PATH=$min_path run "$HOOKS/pre-commit"
  [ "$status" -eq 0 ]
  [[ "$output" == *"pre-commit が見つからない"* ]]
}

@test "typos / shellcheck が PATH に無いと、その hook を SKIP に加える (既存の SKIP は残す)" {
  stage_change
  min_path=$(make_min_path pre-commit)
  SKIP=foo PATH=$min_path run "$HOOKS/pre-commit"
  [ "$status" -eq 0 ]
  grep -q "^pre-commit SKIP=foo,typos,shellcheck " "$GATE_STUB_ENV_LOG"
}

@test "ローカル hook が失敗すると全体が非ゼロになる" {
  make_local_hook pre-commit 'exit 1'
  stage_change
  run git commit -qm test
  [ "$status" -ne 0 ]
}

@test "post-merge は連鎖のみで suite は呼ばれない" {
  make_local_hook post-merge 'echo "local-post-merge $*" >>"$GATE_STUB_LOG"'
  run "$HOOKS/post-merge" 0
  [ "$status" -eq 0 ]
  grep -qx "local-post-merge 0" "$GATE_STUB_LOG"
  run ! grep -q "pre-commit" "$GATE_STUB_LOG"
}

@test "pre-commit 以外の hook も連鎖し、引数と標準入力を渡す" {
  make_local_hook commit-msg 'echo "local-commit-msg $(cat "$1")" >>"$GATE_STUB_LOG"'
  make_local_hook pre-push 'echo "local-pre-push $* $(cat)" >>"$GATE_STUB_LOG"'
  stage_change
  run git commit -qm "hello-msg"
  [ "$status" -eq 0 ]
  grep -qx "local-commit-msg hello-msg" "$GATE_STUB_LOG"
  run bash -c 'echo "refs/heads/main abc" | "$1/pre-push" origin url' _ "$HOOKS"
  [ "$status" -eq 0 ]
  grep -qx "local-pre-push origin url refs/heads/main abc" "$GATE_STUB_LOG"
}

@test "git worktree では本体の hook へ連鎖し、本体の GATE_DISABLED で共通 suite を止められる" {
  make_local_hook pre-commit 'echo "local-pre-commit" >>"$GATE_STUB_LOG"'
  git worktree add -q "$TMP/wt" -b wt
  cd "$TMP/wt" || return 1
  stage_change
  run git commit -qm wt
  [ "$status" -eq 0 ]
  grep -qx "local-pre-commit" "$GATE_STUB_LOG"
  # 共通 suite は worktree のルートで実行される
  grep -qx "pre-commit SKIP= GLOBAL_GATE_HOME=$GATE_DIR PWD=$TMP/wt" "$GATE_STUB_ENV_LOG"

  : >"$GATE_STUB_LOG"
  touch "$REPO/.git/GATE_DISABLED"
  stage_change
  run git commit -qm wt2
  [ "$status" -eq 0 ]
  grep -qx "local-pre-commit" "$GATE_STUB_LOG"
  run ! grep -q "pre-commit run" "$GATE_STUB_LOG"
}

@test "submodule では submodule 自身の hook へ連鎖し、opt-out も submodule 単位で判定する" {
  git init -q "$TMP/subsrc"
  echo "sub" >"$TMP/subsrc/sub.txt"
  git -C "$TMP/subsrc" add sub.txt
  git -C "$TMP/subsrc" commit --no-verify -qm init
  git submodule add -q "$TMP/subsrc" sub
  sub_git_dir=$(git -C sub rev-parse --absolute-git-dir)
  make_local_hook pre-commit 'echo "super-pre-commit" >>"$GATE_STUB_LOG"'
  make_local_hook pre-commit 'echo "sub-pre-commit" >>"$GATE_STUB_LOG"' "$sub_git_dir"
  # superproject の opt-out は submodule には効かない
  git config gate.skip true

  cd sub || return 1
  echo "change" >>sub.txt
  git add sub.txt
  run git commit -qm sub
  [ "$status" -eq 0 ]
  grep -qx "sub-pre-commit" "$GATE_STUB_LOG"
  run ! grep -qx "super-pre-commit" "$GATE_STUB_LOG"
  grep -qx "pre-commit SKIP= GLOBAL_GATE_HOME=$GATE_DIR PWD=$REPO/sub" "$GATE_STUB_ENV_LOG"

  : >"$GATE_STUB_LOG"
  touch "$sub_git_dir/GATE_DISABLED"
  echo "change" >>sub.txt
  git add sub.txt
  run git commit -qm sub2
  [ "$status" -eq 0 ]
  grep -qx "sub-pre-commit" "$GATE_STUB_LOG"
  run ! grep -q "pre-commit run" "$GATE_STUB_LOG"
}

@test "リポジトリ側が core.hooksPath を設定している場合 (husky 等) は共通ゲートが呼ばれない" {
  mkdir .husky
  printf '#!/bin/sh\necho "husky-pre-commit" >>"$GATE_STUB_LOG"\n' >.husky/pre-commit
  chmod +x .husky/pre-commit
  git config core.hooksPath .husky
  stage_change
  run git commit -qm husky
  [ "$status" -eq 0 ]
  grep -qx "husky-pre-commit" "$GATE_STUB_LOG"
  run ! grep -q "pre-commit run" "$GATE_STUB_LOG"
}

@test "実物の pre-commit で、stage した内容を検査し、リポジトリの .typos.toml も効く" {
  for tool in pre-commit typos shellcheck; do
    PATH=$ORIG_PATH command -v "$tool" >/dev/null || skip "$tool が無い"
  done
  export PATH="$BASH_BIN:$ORIG_PATH"
  export PRE_COMMIT_HOME="${PRE_COMMIT_HOME:-$ORIG_HOME/.cache/pre-commit}"
  # gitleaks のビルドを避ける (gitleaks の設定は dotfiles 自身と同じで、CI の pre-commit ジョブで動いている)
  export SKIP=gitleaks

  # 構文エラーのまま stage し、作業ツリーだけ直してもコミットは止まる
  printf '#!/bin/bash\nif true; then\n  echo hi\n' >s.sh
  git add s.sh
  printf '#!/bin/bash\nif true; then\n  echo hi\nfi\n' >s.sh
  run git commit -qm broken
  [ "$status" -ne 0 ]
  [[ "$output" == *"shellcheck"*"Failed"* ]]
  # 未 stage の修正は残る
  grep -qx "fi" s.sh
  git add s.sh
  run git commit -qm fixed
  [ "$status" -eq 0 ]

  # リポジトリの .typos.toml の許可語は通り、それ以外の誤字は止まる
  # (このファイル自体が typos に掛かるため、誤字は実行時に組み立てる)
  allowed=$(printf 't%sh' e)
  misspelled=$(printf 'rec%sve' ie)
  printf '[default.extend-words]\n%s = "%s"\n' "$allowed" "$allowed" >.typos.toml
  echo "$allowed" >words.txt
  git add .typos.toml words.txt
  run git commit -qm allowed
  [ "$status" -eq 0 ]
  echo "$misspelled" >>words.txt
  git add words.txt
  run git commit -qm misspelled
  [ "$status" -ne 0 ]
  [[ "$output" == *"typos"*"Failed"* ]]
}
