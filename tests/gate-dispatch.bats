#!/usr/bin/env bats
# 全リポジトリ共通ゲート (git/hooks/ と git/gate.gitconfig) のテスト
# - 実際の git 設定に触れないよう、HOME と GIT_CONFIG_GLOBAL をテスト用の一時ディレクトリに向ける
# - 本番と同じく ~/.config/git/{hooks,gate.gitconfig} へのリンクと include で core.hooksPath を有効にする。
#   gate-dispatch.sh の実行権限や hook 名のリンクが欠けていてもテスト失敗として検出できる
# - PATH にスタブ (pre-commit / typos / shellcheck) を置き、呼び出しをログファイルで検証する。
#   最後のテストだけは実物の pre-commit などを使う (無ければ skip)
# - hook は shebang のとおり /bin/bash で動く (macOS では bash 3.2)。bats 自体は bash 3.2 だと
#   日本語のテスト名を扱えないため、PATH 上の別の bash で動かす
# hook の本文は hook の実行時に展開させるため、単一引用符で渡している
# 各テストは別のサブシェルで動くため、テストごとの export を「失われる変更」とする指摘は当たらない
# shellcheck disable=SC2016,SC2030,SC2031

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
  # 既定のブランチは保護対象 (main / master) 以外にして、保護と関係ないテストの commit が止まらないようにする
  cat >"$GIT_CONFIG_GLOBAL" <<'EOF'
[include]
	path = ~/.config/git/gate.gitconfig
[user]
	name = test
	email = test@example.com
[init]
	defaultBranch = work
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
  export PATH="$STUB_BIN:$PATH"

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
  # bash はスタブ (#!/usr/bin/env bash) が使う
  for cmd in bash git basename dirname readlink sed grep; do
    ln -sf "$(command -v "$cmd")" "$dir/$cmd"
  done
  for cmd in "$@"; do
    ln -sf "$STUB_BIN/$cmd" "$dir/$cmd"
  done
  echo "$dir"
}

# bare リポジトリをリモートとして追加する (第 1 引数はリモート名。既定は origin)
add_remote() {
  local name="${1:-origin}"
  git init -q --bare "$TMP/$name.git"
  git remote add "$name" "$TMP/$name.git"
}

# リモート (bare リポジトリ) の ref が指す sha を出力する (無ければ何も出力しない)
remote_sha() {
  local ref="$1" name="${2:-origin}"
  git -C "$TMP/$name.git" rev-parse -q --verify "$ref" || true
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

@test "opt-out でも、リポジトリ設定の代わりの実行は続ける" {
  printf 'repos: []\n' >.pre-commit-config.yaml
  git add .pre-commit-config.yaml
  git config gate.skip true
  stage_change
  run "$HOOKS/pre-commit"
  [ "$status" -eq 0 ]
  grep -qx "pre-commit run" "$GATE_STUB_LOG"
  run ! grep -q "pre-commit run --config" "$GATE_STUB_LOG"
}

@test "リポジトリ設定が共通 suite と同じ hook を含んでいても、共通 suite も実行する" {
  cp "$GATE_DIR/pre-commit-global.yaml" .pre-commit-config.yaml
  git add .pre-commit-config.yaml
  stage_change
  run "$HOOKS/pre-commit"
  [ "$status" -eq 0 ]
  grep -qx "pre-commit run" "$GATE_STUB_LOG"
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
  line="refs/heads/work $(git rev-parse HEAD) refs/heads/work $(printf '%040d' 0)"
  run bash -c 'echo "$2" | "$1/pre-push" origin url' _ "$HOOKS" "$line"
  [ "$status" -eq 0 ]
  grep -qx "local-pre-push origin url $line" "$GATE_STUB_LOG"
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
  # clone 直後のブランチは origin/HEAD が指す保護ブランチのため、作業ブランチを作る
  git switch -q -c sub-work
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

@test "main / master での commit は、大文字小文字の表記ゆれも含めて止まり、連鎖も共通 suite も行わない" {
  add_remote
  make_local_hook pre-commit 'echo "local-pre-commit" >>"$GATE_STUB_LOG"'
  stage_change
  # 大文字小文字を区別しないファイルシステムで同じ ref になる名前を順に試すため、1 つずつ作って消す
  for branch in main master Main MAIN mAsTeR; do
    git switch -q -c "$branch"
    before=$(git rev-parse HEAD)
    run git commit -qm "on $branch"
    [ "$status" -ne 0 ]
    [[ "$output" == *"保護ブランチ ($branch)"*"git switch -c fix-"* ]]
    [ "$(git rev-parse HEAD)" = "$before" ]
    git switch -q work
    git branch -q -D "$branch"
  done
  # HEAD が refs/heads/ の表記ゆれを指す場合もブランチとして扱う
  git update-ref refs/HEADS/main HEAD
  git symbolic-ref HEAD refs/HEADS/main
  run git commit -qm heads-variant
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main)"* ]]
  [ ! -s "$GATE_STUB_LOG" ]
}

@test "origin/HEAD が指すブランチでの commit は (表記ゆれも) 止まり、作業ブランチでは通る" {
  add_remote
  git update-ref refs/remotes/origin/develop HEAD
  git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/develop
  git switch -q -c develop
  stage_change
  run git commit -qm develop
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (develop)"* ]]
  git switch -q work
  git branch -q -D develop

  git switch -q -c Develop
  run git commit -qm Develop
  [ "$status" -ne 0 ]

  git switch -q -c feature
  run git commit -qm feature
  [ "$status" -eq 0 ]
}

@test "リモートが 1 つも無いリポジトリでは、main への commit を止めない" {
  git switch -q -c main
  for i in 1 2; do
    stage_change
    run git commit -qm "local $i"
    [ "$status" -eq 0 ]
  done
  add_remote
  stage_change
  run git commit -qm "with remote"
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main)"* ]]
}

@test "unborn HEAD の最初の commit は main でも通り、2 回目からは止まる" {
  git init -q -b main "$TMP/new"
  cd "$TMP/new" || return 1
  add_remote
  echo "a" >a.txt
  git add a.txt
  run git commit -qm first
  [ "$status" -eq 0 ]
  echo "b" >>a.txt
  git add a.txt
  run git commit -qm second
  [ "$status" -ne 0 ]
}

@test "detached HEAD では commit できる" {
  add_remote
  git switch -q -c main
  git switch -q --detach
  stage_change
  run git commit -qm detached
  [ "$status" -eq 0 ]
}

@test "main 上の merge commit (git merge --no-ff) と git am は止まり、作業ブランチでは通る" {
  add_remote
  git branch main
  git switch -q -c feature
  stage_change
  git commit -qm feature
  patch=$(git format-patch -1 -o "$TMP/patches" HEAD)

  git switch -q main
  before=$(git rev-parse HEAD)
  run git merge --no-ff -m merge feature
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main)"* ]]
  [ "$(git rev-parse HEAD)" = "$before" ]
  git merge --abort

  run git am "$patch"
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main)"* ]]
  [ "$(git rev-parse HEAD)" = "$before" ]
  git am --abort

  git switch -q work
  run git merge --no-ff -m merge feature
  [ "$status" -eq 0 ]
  git switch -q -c applied main
  run git am "$patch"
  [ "$status" -eq 0 ]
}

@test "origin/HEAD が壊れていると、判定できないので止め、直し方を示す" {
  add_remote
  mkdir -p .git/refs/remotes/origin
  printf 'garbage\n' >.git/refs/remotes/origin/HEAD
  stage_change
  run git commit -qm broken
  [ "$status" -ne 0 ]
  [[ "$output" == *"git remote set-head origin -a"* ]]
  run "$HOOKS/pre-push" origin url </dev/null
  [ "$status" -ne 0 ]
  [[ "$output" == *"git remote set-head origin -a"* ]]
}

@test "BASH_ENV や環境から渡した関数では、hook を素通りさせられない" {
  add_remote
  git push -q --no-verify origin work:main
  stage_change
  git commit -qm second
  printf 'exit 0\n' >"$TMP/exit0.sh"
  BASH_ENV="$TMP/exit0.sh" run git push origin work:main
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main) への push"* ]]
  # exit を、常に 0 で終わる関数に差し替える (関数は builtin より先に探される)
  run env 'BASH_FUNC_exit%%=() { builtin exit 0; }' git push origin work:main
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main) への push"* ]]

  git switch -q -c main
  stage_change
  BASH_ENV="$TMP/exit0.sh" run git commit -qm main
  [ "$status" -ne 0 ]
}

@test "共通チェックの opt-out では main への commit は止まったままで、--no-verify なら通る" {
  add_remote
  git switch -q -c main
  stage_change
  GLOBAL_GATE_SKIP=1 run git commit -qm skip-env
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main)"* ]]

  git config gate.skip true
  run git commit -qm skip-config
  [ "$status" -ne 0 ]
  git config --unset gate.skip

  touch .git/GATE_DISABLED
  run git commit -qm skip-file
  [ "$status" -ne 0 ]
  [ ! -s "$GATE_STUB_LOG" ]

  run git commit --no-verify -qm no-verify
  [ "$status" -eq 0 ]
}

@test "作業ブランチの最初の push と fast-forward の push は通る" {
  add_remote
  run git push -q -u origin work
  [ "$status" -eq 0 ]
  stage_change
  git commit -qm second
  run git push -q
  [ "$status" -eq 0 ]
  [ "$(remote_sha refs/heads/work)" = "$(git rev-parse HEAD)" ]
}

@test "リモートに既にある main / master への push と削除は止まり、ローカル hook へ連鎖しない" {
  add_remote
  make_local_hook pre-push 'echo "local-pre-push" >>"$GATE_STUB_LOG"'
  git push -q --no-verify origin work:main work:master
  stage_change
  git commit -qm second
  for branch in main master; do
    before=$(remote_sha "refs/heads/$branch")
    run git push origin "work:$branch"
    [ "$status" -ne 0 ]
    [[ "$output" == *"保護ブランチ ($branch) への push"* ]]
    run git push origin --delete "$branch"
    [ "$status" -ne 0 ]
    [ "$(remote_sha "refs/heads/$branch")" = "$before" ]
  done
  run ! grep -q "local-pre-push" "$GATE_STUB_LOG"
}

@test "push 先のリモートの HEAD が指すブランチへの push は (表記ゆれも) 止まる" {
  add_remote upstream
  git push -q --no-verify upstream work:develop
  git symbolic-ref refs/remotes/upstream/HEAD refs/remotes/upstream/develop
  stage_change
  git commit -qm second
  run git push upstream work:develop
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (develop) への push"* ]]
  run git push upstream work:Develop
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (Develop) への push"* ]]
  # 別のリモートの HEAD は見ない
  add_remote
  git push -q --no-verify origin work~1:refs/heads/develop
  run git push -q origin work:develop
  [ "$status" -eq 0 ]
}

@test "保護ブランチの表記ゆれ (Main / MAIN / mAsTeR / refs/HEADS/main) への push は、リモートに無くても止まる" {
  add_remote
  git push -q --no-verify origin work:main
  before=$(remote_sha refs/heads/main)
  stage_change
  git commit -qm second
  for dst in Main refs/heads/MAIN mAsTeR refs/HEADS/main; do
    run git push --force origin "work:$dst"
    [ "$status" -ne 0 ]
    [[ "$output" == *"保護ブランチ ("*") への push"* ]]
  done
  [ "$(remote_sha refs/heads/main)" = "$before" ]
}

@test "URL を直接指定した push でも main は止まり、作業ブランチは通る" {
  add_remote
  git push -q --no-verify origin work:main
  stage_change
  git commit -qm second
  run git push "$TMP/origin.git" work:main
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main) への push"* ]]
  run git push -q "$TMP/origin.git" work:feature
  [ "$status" -eq 0 ]
}

@test "保護ブランチを含む --all / --mirror の push は止まる" {
  add_remote
  git push -q --no-verify origin work:main
  before=$(remote_sha refs/heads/main)
  stage_change
  git commit -qm second
  git branch main
  run git push --all origin
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main) への push"* ]]
  run git push --mirror origin
  [ "$status" -ne 0 ]
  [ "$(remote_sha refs/heads/main)" = "$before" ]
}

@test "pre-push の入力が想定外の形 (欄の数・sha の形) なら止め、正しい形と空の入力は通す" {
  sha=$(git rev-parse HEAD)
  zero=$(printf '%040d' 0)
  for line in \
    "refs/heads/work $sha refs/heads/main" \
    "refs/heads/work $sha refs/heads/main 0" \
    "refs/heads/work abc refs/heads/feature $zero" \
    "refs/heads/work $sha refs/heads/feature $zero extra"; do
    printf '%s\n' "$line" >"$TMP/push-input"
    run "$HOOKS/pre-push" origin url <"$TMP/push-input"
    [ "$status" -ne 0 ]
    [[ "$output" == *"想定外の形"* ]]
  done
  printf 'refs/heads/work %s refs/heads/feature %s\n' "$sha" "$zero" >"$TMP/push-input"
  run "$HOOKS/pre-push" origin url <"$TMP/push-input"
  [ "$status" -eq 0 ]
  run "$HOOKS/pre-push" origin url </dev/null
  [ "$status" -eq 0 ]
}

@test "git コマンドが失敗したときは、判定できないので止める" {
  add_remote
  sha=$(git rev-parse HEAD)
  real_git=$(command -v git)
  mkdir -p "$TMP/fakegit"
  cat >"$TMP/fakegit/git" <<EOS
#!/bin/sh
for arg in "\$@"; do
  case \$arg in
    -*) continue ;;
  esac
  [ "\$arg" = "\${FAIL_GIT_CMD:-}" ] && exit 129
  break
done
exec "$real_git" "\$@"
EOS
  chmod +x "$TMP/fakegit/git"

  for cmd in symbolic-ref remote; do
    FAIL_GIT_CMD=$cmd PATH="$TMP/fakegit:$PATH" run "$HOOKS/pre-commit"
    [ "$status" -ne 0 ]
    [[ "$output" == *"判定に失敗"* ]]
  done

  printf 'refs/heads/work %s refs/heads/work %s\n' "$sha" "$sha" >"$TMP/push-input"
  FAIL_GIT_CMD=check-ref-format PATH="$TMP/fakegit:$PATH" run "$HOOKS/pre-push" origin url <"$TMP/push-input"
  [ "$status" -ne 0 ]
  [[ "$output" == *"git remote set-head origin -a"* ]]

  FAIL_GIT_CMD=merge-base PATH="$TMP/fakegit:$PATH" run "$HOOKS/pre-push" origin url <"$TMP/push-input"
  [ "$status" -ne 0 ]
  [[ "$output" == *"判定に失敗"* ]]
}

@test "remote sha が commit でないと、判定できないので止める" {
  sha=$(git rev-parse HEAD)
  blob=$(echo "blob" | git hash-object -w --stdin)
  printf 'refs/heads/work %s refs/heads/feature %s\n' "$sha" "$blob" >"$TMP/push-input"
  run "$HOOKS/pre-push" origin url <"$TMP/push-input"
  [ "$status" -ne 0 ]
  [[ "$output" == *"判定に失敗"* ]]
}

@test "pre-push は標準入力が閉じていても止める側で終わる" {
  # 終わらない場合に備えて、上限を付けて待つ (bats の出力用の fd 3 は渡さない)
  (
    rc=0
    "$HOOKS/pre-push" origin url <&- >"$TMP/closed.out" 2>&1 || rc=$?
    echo "$rc" >"$TMP/closed.status"
  ) 3>&- &
  pid=$!
  for _ in $(seq 50); do
    kill -0 "$pid" 2>/dev/null || break
    sleep 0.1
  done
  if kill -0 "$pid" 2>/dev/null; then
    kill "$pid"
    false
  fi
  [ "$(cat "$TMP/closed.status")" -ne 0 ]
  grep -q "標準入力が閉じている" "$TMP/closed.out"
}

@test "リポジトリ外で呼ぶと、保護を判定する hook は止め、それ以外は何もしない" {
  mkdir "$TMP/norepo"
  cd "$TMP/norepo" || return 1
  export GIT_CEILING_DIRECTORIES="$TMP"
  for hook in pre-commit pre-merge-commit pre-applypatch; do
    run "$HOOKS/$hook"
    [ "$status" -eq 1 ]
  done
  run "$HOOKS/pre-push" origin url </dev/null
  [ "$status" -eq 1 ]
  run "$HOOKS/post-merge" 0
  [ "$status" -eq 0 ]
}

@test "空のリモートへの最初の git push -u origin main は通り、その後の main への push は止まる" {
  git init -q -b main "$TMP/new"
  cd "$TMP/new" || return 1
  echo "a" >a.txt
  git add a.txt
  git commit -qm first
  add_remote
  run git push -q -u origin main
  [ "$status" -eq 0 ]
  [ "$(remote_sha refs/heads/main)" = "$(git rev-parse HEAD)" ]

  echo "b" >>a.txt
  git commit --no-verify -qam second
  run git push origin main
  [ "$status" -ne 0 ]
}

@test "作業ブランチの force push は止まる (--force / +refspec / --force-with-lease)" {
  add_remote
  stage_change
  git commit -qm second
  git push -q -u origin work
  before=$(remote_sha refs/heads/work)
  git commit -q --amend -m amended
  for args in "--force origin work" "origin +work" "--force-with-lease origin work"; do
    # shellcheck disable=SC2086
    run git push $args
    [ "$status" -ne 0 ]
    [[ "$output" == *"fast-forward でない push (force push)"*"git merge origin/main"* ]]
  done
  [ "$(remote_sha refs/heads/work)" = "$before" ]
}

@test "git replace --graft で親子関係を偽装しても、force push は止まる" {
  add_remote
  stage_change
  git commit -qm second
  git push -q -u origin work
  before=$(remote_sha refs/heads/work)
  git commit -q --amend -m amended
  git replace --graft HEAD "$before"
  run git push --force origin work
  [ "$status" -ne 0 ]
  [[ "$output" == *"fast-forward でない push (force push)"* ]]
  [ "$(remote_sha refs/heads/work)" = "$before" ]
}

@test "作業ブランチの削除と、タグの push (fast-forward でない更新を含む) は通る" {
  add_remote
  git push -q origin work work:tmp
  run git push -q origin --delete tmp
  [ "$status" -eq 0 ]
  [ -z "$(remote_sha refs/heads/tmp)" ]

  git tag v1
  run git push -q origin v1
  [ "$status" -eq 0 ]
  other=$(git commit-tree -m other "HEAD^{tree}")
  git tag -f v1 "$other"
  run git push -q --force origin v1
  [ "$status" -eq 0 ]
  [ "$(remote_sha refs/tags/v1)" = "$other" ]
}

@test "リモートの object が手元に無い (他所で push された後に fetch していない) force push は止まる" {
  add_remote
  git push -q -u origin work
  git clone -q "$TMP/origin.git" "$TMP/other"
  echo "other" >>"$TMP/other/README.md"
  git -C "$TMP/other" commit --no-verify -qam other
  git -C "$TMP/other" push -q --no-verify origin work
  before=$(remote_sha refs/heads/work)

  stage_change
  git commit -qm local
  run git push --force origin work
  [ "$status" -ne 0 ]
  [[ "$output" == *"手元に無く"*"git fetch してから"* ]]
  [ "$(remote_sha refs/heads/work)" = "$before" ]
}

@test "リポジトリ自身の pre-push hook に、標準入力が同じ内容で渡る" {
  add_remote
  # 最後の行まで改行で終わっていないと read が読み落とすため、末尾の改行が保たれていることも確かめられる
  make_local_hook pre-push 'while read -r lref lsha rref rsha; do echo "local-pre-push $1 $lref $lsha $rref $rsha" >>"$GATE_STUB_LOG"; done'
  run git push -q origin work work:tmp
  [ "$status" -eq 0 ]
  sha=$(git rev-parse HEAD)
  zero=$(printf '%040d' 0)
  grep -qx "local-pre-push origin refs/heads/work $sha refs/heads/work $zero" "$GATE_STUB_LOG"
  grep -qx "local-pre-push origin refs/heads/work $sha refs/heads/tmp $zero" "$GATE_STUB_LOG"
}

@test "git worktree でも保護ブランチへの commit と push は止まる" {
  add_remote
  git push -q --no-verify origin work:main
  git worktree add -q "$TMP/wt" -b main
  cd "$TMP/wt" || return 1
  stage_change
  run git commit -qm wt
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main)"* ]]
  git commit --no-verify -qm wt
  run git push origin main
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main) への push"* ]]
}

@test "submodule でも保護ブランチへの commit は止まる" {
  git init -q -b main "$TMP/subsrc"
  echo "sub" >"$TMP/subsrc/sub.txt"
  git -C "$TMP/subsrc" add sub.txt
  git -C "$TMP/subsrc" commit --no-verify -qm init
  git submodule add -q "$TMP/subsrc" sub
  cd sub || return 1
  git switch -q main
  echo "change" >>sub.txt
  git add sub.txt
  run git commit -qm sub
  [ "$status" -ne 0 ]
  [[ "$output" == *"保護ブランチ (main)"* ]]
}

@test "実物の pre-commit で、stage した内容を検査し、YAML は構文だけを見て、リポジトリの .typos.toml も効く" {
  for tool in pre-commit typos shellcheck; do
    PATH=$ORIG_PATH command -v "$tool" >/dev/null || skip "$tool が無い"
  done
  export PATH="$ORIG_PATH"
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

  # YAML は構文だけを見る (複数文書・独自タグは通し、構文エラーは止める)
  printf 'a: !Ref Foo\n---\nb: 2\n' >multi.yaml
  git add multi.yaml
  run git commit -qm multi-yaml
  [ "$status" -eq 0 ]
  printf 'a: [1, 2\n' >broken.yaml
  git add broken.yaml
  run git commit -qm broken-yaml
  [ "$status" -ne 0 ]
  [[ "$output" == *"check yaml"*"Failed"* ]]
  git rm -q --cached broken.yaml
  rm broken.yaml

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

@test "実物の pre-commit で、デバッガ呼び出しの消し忘れを止め、通常の出力は通す" {
  PATH=$ORIG_PATH command -v pre-commit >/dev/null || skip "pre-commit が無い"
  export PATH="$ORIG_PATH"
  export PRE_COMMIT_HOME="${PRE_COMMIT_HOME:-$ORIG_HOME/.cache/pre-commit}"
  export SKIP=gitleaks,typos,shellcheck

  # 出力やコメント・文字列の中の語は止めない
  printf 'puts "debugger を使わない"\n# binding.pry は消すこと\n' >ok.rb
  printf 'console.log("debugger");\n' >ok.js
  printf 'def f():\n    print("x")\n' >ok.py
  printf 'fn main() {\n    // dbg!(x);\n    println!("dbg!(x)");\n}\n' >ok.rs
  git add ok.rb ok.js ok.py ok.rs
  run git commit -qm ok
  [ "$status" -eq 0 ]

  # デバッガ呼び出しは言語ごとに止める
  check_blocked() { # ファイル名 内容 hook の表示名
    printf '%b' "$2" >"$1"
    git add "$1"
    run git commit -qm "debug $1"
    [ "$status" -ne 0 ]
    [[ "$output" == *"$3"*"Failed"* ]]
    git rm -q --cached "$1"
    rm "$1"
  }
  check_blocked ng1.rb 'def f\n  binding.pry\nend\n' "no debugger calls (ruby)"
  check_blocked ng2.rb 'byebug if x\n' "no debugger calls (ruby)"
  check_blocked ng.ts 'function f() {\n  debugger;\n}\n' "no debugger statements"
  check_blocked ng.rs 'fn main() { dbg!(1); }\n' "no dbg! macro"
  check_blocked ng2.rs 'fn main() { let s = "a"; dbg!(s); }\n' "no dbg! macro"
  check_blocked ng.py 'def f():\n    breakpoint()\n' "debug statements"
}
