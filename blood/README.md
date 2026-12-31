# git-where in Blood

A port of `src/main.rs` to [Blood](https://github.com/anomalyco/blood). It takes the same commands, reads the same `git config` keys and shares the same history file, so either binary can be the `git-where` on your `PATH`.

Blood is pre-alpha and its ownership checker has [known gaps](https://github.com/anomalyco/blood/blob/v0.0.28/.github/SECURITY.md#what-blood-does-and-doesnt-protect), so releases still ship the Rust version. `package.blood` pins the compiler to 0.0.28, because later versions may not build this code.

## Build and test

You need Clang 16+ (on a Mac, the Xcode Command Line Tools). Run these from this directory:

```sh
curl -fsSL https://raw.githubusercontent.com/anomalyco/blood/v0.0.28/tools/install/install.sh | sh -s -- --version 0.0.28
export PATH="$HOME/.blood/bin:$PATH"

blood test
blood build -o git-where
```

`compare.sh` runs the Rust and Blood binaries through the same commands in scratch repos and compares their output, exit status and files. From the repo root:

```sh
cargo build --release
blood/compare.sh target/release/git-where blood/git-where
```

## Differences from the Rust version

- Usage errors have the same first line and exit status, but not clap's "a similar argument exists" tips.
- A few operating system errors are worded differently.
- With `HOME` unset, it prints an error and exits 1 instead of panicking.
- If you pick a match before `fzf` has read the whole list, it uses your choice instead of failing with a broken pipe.

## Files

| File | Holds |
|---|---|
| `main.blood` | The commands |
| `args.blood`, `text.blood` | Command-line parsing, help pages and shell functions |
| `git.blood` | Running `git` and reading its output |
| `select.blood` | Query matching and `fzf` |
| `history.blood` | Frecency scores |
| `template.blood` | Worktree path and command templates |
