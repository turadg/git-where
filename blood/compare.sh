#!/bin/bash
# Runs the same commands through two git-where binaries, each in its own copy of a scratch
# world, and compares exit status, stdout, stderr and what is left on disk.
#
#   blood/compare.sh target/release/git-where blood/git-where
#
# Usage errors are compared by status and first line only: the Rust version's come from clap,
# which adds tips the Blood version doesn't. Two cases that differ only in wording are left out:
# `--add-repo -- x`, and a worktree path whose parent is a file.
#
# Scores depend on the time in whole seconds, so the ranking scenario sleeps between choices.
set -u
[ $# -eq 2 ] || { echo "usage: $0 RUST_BINARY BLOOD_BINARY" >&2; exit 2; }
rust=$(realpath "$1"); blood=$(realpath "$2")
top=$(mktemp -d); trap 'rm -rf "$top"' EXIT
world=$top/world
failed=0; count=0

# Each binary gets a world at the same path, so that printed paths can be compared directly.
make_world() {
  rm -rf "$world"; mkdir -p "$world/home" "$world/bin" "$world/code"
  ln -s "$1" "$world/bin/git-where"
  # Stands in for fzf: records how it was called and picks line $PICK, or cancels.
  cat > "$world/bin/fzf" <<'F'
#!/bin/sh
printf '<%s>' "$@" >> "$HOME/fzf.log"; echo >> "$HOME/fzf.log"
tee -a "$HOME/fzf.log" > "$HOME/fzf.in"; echo >> "$HOME/fzf.log"
[ "${PICK:-1}" = cancel ] && exit 130
sed -n "${PICK:-1}p" "$HOME/fzf.in"
F
  chmod +x "$world/bin/fzf"
  export HOME=$world/home GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_DATE='2026-01-01T00:00:00Z' GIT_COMMITTER_DATE='2026-01-01T00:00:00Z'
  unset XDG_STATE_HOME XDG_CONFIG_HOME
  git config --global user.name t; git config --global user.email t@example.com
  git config --global init.defaultBranch main; git config --global advice.detachedHead false
  local r
  for r in portfolio-contract 'my.repo [x]' other; do
    git init -q "$world/code/$r"
    ( cd "$world/code/$r" && mkdir -p src/deep/er docs .hid && touch README.md src/Main.rs src/main-util.rs src/deep/er/main.txt "docs/a b.md" docs/é.md .hid/f &&
      git add -A && git commit -qm init && git branch "only-${r%%[!a-z]*}" && git branch shared ) || exit 1
  done
  git clone -q "$world/code/other" "$world/code/clone"
  git -C "$world/code/other" branch late/branch
}

# Hides what may differ between two runs: the times in the history file.
snapshot() {
  ( cd "$world" && find . -path '*/.git' -prune -o -path ./bin -prune -o -print | sort
    git config --global --list
    cat home/fzf.log 2>/dev/null
    find home -name history.json | while read -r f; do
      echo "$f"; python3 -c 'import json,sys
for p, (n, t) in sorted(json.load(open(sys.argv[1]))["entries"].items()): print(p, n, t > 1700000000 or t)' "$f"
    done ) 2>&1
}

scenario() {
  local say='run() { echo "\$ $*"; git-where "$@" >"$HOME/o" 2>"$HOME/e"; s=$?; echo "[$s]"; cat "$HOME/o"; if [ $s = 2 ]; then head -1 "$HOME/e"; else cat "$HOME/e"; fi; rm -f "$HOME/o" "$HOME/e"; }'
  local side
  for side in rust blood; do
    make_world "${!side}"
    ( cd "$world/code/portfolio-contract" && PATH="$world/bin:$PATH" bash -c "$say
$2" ) > "$top/$side" 2>&1 </dev/null
    snapshot >> "$top/$side"
  done
  count=$((count + 1))
  if diff -u "$top/rust" "$top/blood" > "$top/diff"; then echo "same  $1"
  else echo "DIFF  $1"; cat "$top/diff"; failed=1; fi
}

track='git-where --add-repo 2>/dev/null; git-where --add-repo "../my.repo [x]" 2>/dev/null; git-where --add-repo ../clone 2>/dev/null;'

scenario "help and env" 'run; run help; for c in checkout path dir repo env help; do run help $c; done; run env'
scenario "usage errors" 'run --help; run -h; run --version; run bogus; run ""; run help bogus; run help path extra; run path a b; run path -x; run checkout; run checkout --create; run checkout a b; run checkout --create --create a; run checkout --create=1 a; run env x; run --list-repos --list-repos; run --list-repos=1; run --add-repo a --add-repo b; run --add-repo -x; run -- path; run --list-repos bogus; run path a --list-repos; run --add-repo env x; run help --list-repos; run --list-repos path a b'
scenario "tracking repos" 'run --list-repos; run repo; run --add-repo; run --add-repo; run --add-repo "../my.repo [x]/src"; run --add-repo=../other; run --list-repos; run --remove-repo "../my.repo [x]"; run --remove-repo "../my.repo [x]"; run --remove-repo; run --list-repos; run --list-repos env; run --add-repo --list-repos; run --add-repo help path'
scenario "bad repo paths" 'run --add-repo /nope; run --add-repo /; run --add-repo README.md; cd /; run path; run dir; run --add-repo'
scenario "path" 'run path READ; run path readme; run path; run path main; run path m-u; run path zzz; run path ""; cd src/deep; run path main; run path -- -; run path -'
scenario "path ranking" 'PICK=3 run path; sleep 1.1; PICK=3 run path; sleep 1.1; PICK=3 run path main; sleep 1.1; run path; sleep 1.1; run path main; PICK=cancel run path; PICK=99 run path'
scenario "dir" 'run dir; run dir src; run dir DE; run dir d; run dir ""; run dir zzz; cd docs; run dir; run dir er'
scenario "history edge cases" 'export XDG_STATE_HOME=$HOME/st; mkdir -p $XDG_STATE_HOME/git-where; h=$XDG_STATE_HOME/git-where/history.json; echo garbage >$h; run path READ; echo "{\"entries\":{\"$PWD/src/Main.rs\":[5,5],\"$PWD/src/main-util.rs\":[5,6]},\"extra\":1}" >$h; run path main; echo "{\"entries\":{\"/p\":[1]}}" >$h; run path READ; export XDG_STATE_HOME=; run path READ'
scenario "unwritable history" 'touch $HOME/.local; run path READ'
scenario "repo" "$track"' run repo; run repo p-c; run repo PORT; run repo c; run repo zzz; run repo ""; PICK=2 run repo; PICK=cancel run repo; run repo my.repo'
scenario "checkout" "$track"' run checkout main; run checkout only-portfolio; run checkout --create only-portfolio; run checkout only-portfolio; run checkout --create only-portfolio; PICK=2 run checkout --create shared; run checkout --create only-my; PICK=cancel run checkout shared'
scenario "checkout fetches" "$track"' PICK=3 run checkout late/branch; run checkout --create late/branch; PICK=3 run checkout nope; PICK=1 run checkout nope; PICK=cancel run checkout nope'
scenario "checkout without repos" 'run checkout main'
scenario "worktree path template" "$track"' set_() { git config --global where.worktree-path "$1"; }; set_ "{repo_path}.worktrees/{branch}/./x/../y"; run checkout --create only-portfolio; set_ "{bad}"; run checkout only-my; set_ "{repo"; run checkout only-my; set_ "$HOME"; run checkout --create only-my'
scenario "worktree command template" "$track"' set_() { git config --global where.worktree-command "$1"; }; set_ "false"; run checkout --create only-portfolio; set_ "no-such-program {path}"; run checkout --create only-portfolio; set_ "{bad}"; run checkout --create only-portfolio; set_ "   "; run checkout --create only-portfolio; set_ "sh -c pwd>&2;echo\$0\$1>&2;echo\$1 {branch};x {path}"; run checkout --create only-portfolio; set_ "git  worktree add	-q {path} {branch}"; run checkout --create only-portfolio'
scenario "no fzf" "$track"' mkdir $HOME/nofzf; for t in git git-where cat head rm; do ln -s "$(command -v $t)" $HOME/nofzf/; done; PATH=$HOME/nofzf; run path; run repo; run checkout shared; run path READ'

echo "$count scenarios"
exit $failed
