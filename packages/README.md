This is where I manage package installations across multiple machines. Run `~/packages/go` (from any directory) to install or update everything.

To upgrade only some things, pass names: `~/packages/go ruby python3`. This skips the full bundle sync and cleanup. Each name that's an installed brew package (formula or cask) is upgraded along with every installed skill from its source repo (matched via `~/.agents/.skill-lock.json`). Any other name updates installed skills matching it as a prefix, so `~/packages/go gws` updates all `gws-*` skills.

Agent skills from other repos are listed in `skills.txt` (name and source repo per line) and installed into `~/.agents/skills` as plain directories. The `skills` CLI deletes and recreates a skill directory on every install and update, and its lock file changes on every run, so those directories and `~/.agents/.skill-lock.json` are never tracked in dotfiles. To add a skill: `skills add OWNER/REPO -g -y -s NAME -a claude-code -a universal`, then add the line to `skills.txt`.

Hand-written skills live in dotfiles under `.agents/skills/NAME` (public or private) and dfm links each one into `~/.agents/skills/NAME`. `.claude/skills/NAME` in the repo is a symlink to it, so Claude Code finds the same skill. `~/.agents` and `~/.agents/skills` themselves must stay real directories: `go` refuses to run if either is a symlink. Never give a hand-written skill the name of one in `skills.txt`.

Everything is in `Brewfile`. `brew bundle` natively manages formulae, casks, Go tools, npm packages, and more. `brew bundle cleanup --force` removes anything not listed, including stale Go binaries from `$GOBIN`.

Keep sections sorted alphabetically with a one-line comment describing what each entry is.

To add a package:

```bash
brew bundle add NAME --install                       # formula
brew bundle add --cask NAME --install                # cask
brew bundle add --go  github.com/foo/bar --install   # go tool
brew bundle add --npm NAME --install                 # npm package
```

Or edit `Brewfile` directly and run `~/packages/go`.

When adding a Homebrew package, let Homebrew update itself and upgrade the other Brewfile packages as part of the install.  Use the full Brewfile for `brew bundle add --install`.

`go` uses `set -Eeuo pipefail`, so any error aborts the whole run before later packages install. If it dies on an untrusted tap, run `brew trust <tap>` for each flagged tap, then re-run.
