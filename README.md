# dotfiles

Personal dotfiles and machine setup for macOS and Linux (Ubuntu / Debian / Arch).

## Fresh machine — one line

```sh
curl -fsSL https://raw.githubusercontent.com/petalas/dotfiles/main/bootstrap.sh | bash
```

Installs Git if missing, clones this repo to `~/git/dotfiles` (override with `$DOTFILES_DIR`), inspects application state, then opens the state-aware visual installation plan. A persistent **Plan → Review → Run** stepper and **Ensure present**, **Leave unchanged**, and **Remove** outcome counts show where you are and what will happen. Compact mode is the default: each colored application row shows any safely detected installed version and its current state, adds `(installed -> latest)` when package metadata reports an available update, and adds `-> desired` only when the run would change its presence. Press `v` to show/hide custody and evidence. The planning tree has dependency groups as collapsible roots and applications as leaves: use up/down to navigate, left/right to collapse/expand, `[`/`]` to filter groups, and `e`/`u`/`r` to change the selected leaf or entire selected group subtree. `Shift+E/U/R` applies an outcome to the current leaf's parent group. Disabled reasons appear only after a rejected action. Enter opens review; Enter again approves exactly what is displayed. Execution is then fully unattended and shows overall plus active-operation progress. The run count expands package-manager entries and multi-phase toolchain installers separately, so batched packages, nvm/Node, and rustup/the Rust toolchain remain visible as distinct work.

For an unattended full installation with every available item selected:

```sh
curl -fsSL https://raw.githubusercontent.com/petalas/dotfiles/main/bootstrap.sh |
  bash -s -- --unattended
```

## Already cloned

Build and run an installation plan visually:

```sh
cd ~/git/dotfiles && ./easy-install.sh
```

Replay a saved plan without prompting, or explicitly install everything:

```sh
./easy-install.sh --plan ~/.local/state/dotfiles/installation-plan
./easy-install.sh --unattended
```

The most recently confirmed visual selection is saved under `${XDG_STATE_HOME:-~/.local/state}/dotfiles/installation-plan` and becomes the next visual run's defaults. Missing or invalid saved defaults safely fall back to repository defaults. The **AI skills** group lists curated global agent skills individually, so each skill can be ensured, left unchanged, or removed with the same `e`/`u`/`r` controls as applications.

After a pull, relink managed files without downloads or package/plugin installation:

```sh
cd ~/git/dotfiles
git pull --ff-only
./link-dotfiles.sh
```

The linker is local-only, idempotent, and preserves any replaced file, directory, or symlink as `<path>.old`. To restore generated repositories, plugins, and caches separately, run `./setup-tools.sh`. When GitHub CLI authentication is available, generated tool setup also clones the private notes vault at `~/git/notes` when it is missing; an existing checkout is left untouched. Without authentication, setup prints the required `gh auth login` command and safely skips that repository.

Obsidian settings are managed per vault. When `~/git/notes` exists, the linker installs `dot/.config/obsidian/app.json` as its `.obsidian/app.json`; with the default vault selection, generated tool setup also installs it immediately after cloning a missing notes vault. Set `OBSIDIAN_VAULT_DIR` when using a different vault path. A selected vault that does not exist is skipped rather than cloned automatically.

## Per-machine intent and safe removal

The selector exposes the same dependency groups on every supported OS and reports each application's current presence/custody beside its desired post-run outcome. Foundation and the Bun, Node, and Rust applications are required and cannot be removed. Group actions only edit the reviewed desired-outcome plan; they never cross the destructive confirmation boundary or initiate execution.

**Remove** immediately cancels a pending installation when the application is already absent. Otherwise it prefers the exact package-manager registration or matching installation receipt; if exact custody is unavailable, it automatically uses the application's catalog-reviewed cleanup recipe and discloses that fallback in the confirming review. Retained dependents block prerequisite removal; package-manager dependency checks are never bypassed. Removal never deletes package-manager orphans, shared prerequisites, projects, profiles, vaults, sessions, editor configuration, browser data, Docker data, or other user data. Changed support files are retained rather than deleted.

Only wanted/not-wanted defaults are saved in `${XDG_STATE_HOME:-~/.local/state}/dotfiles/installation-plan`; Remove never persists or replays. The latest permission-restricted, non-replayable result is written to `${XDG_STATE_HOME:-~/.local/state}/dotfiles/latest-run-report`. Timestamped events and adapter stdout/stderr are captured from run start in the permission-restricted `${XDG_STATE_HOME:-~/.local/state}/dotfiles/latest-run.log`, whose path remains visible in progress.

## Run a single installer

```sh
./install rust         # install Rust toolchain
./install vite_plus    # install the global Vite+ CLI (vp)
./install tla2tools    # install the pinned TLA+ tools jar (TLC, SANY)
./install openpyxl     # make openpyxl importable by python3 -I (macOS)
./install opencode_desktop  # install/upgrade the OpenCode desktop app
./install yazi         # install/upgrade a compatible yazi + ya pair
./install docker       # install Docker (Linux)
./install locale       # repair/reconfigure UTF-8 locale manually
./install ssh_keys     # generate ed25519 key + copy pubkey to clipboard
./install ai_skills    # install every curated global AI agent skill
./install list         # show all available installers
```

Installer modules are internal; use the dispatcher rather than executing files under `installers/` directly.

## Update an existing machine

From Zsh, run `upd`, or invoke the underlying command directly:

```sh
~/git/dotfiles/update-dotfiles
```

It fast-forwards this repository, relinks managed files from the new revision, resolves the saved installation plan, reconciles selected missing software/state, then upgrades software already present, including deselected applications, installed Pi packages, and global AI agent skills. Deselection never suppresses maintenance or triggers uninstallation. Independent failures are collected and reported at the end.

The update runs this checkout's scripts, catalog, and installers, so it stops before pulling when any of them has uncommitted or untracked changes, and names those files. Edits under `dot/` (linked configuration that apps may write back to), `docs/`, and Markdown files never block it; `git pull --ff-only` still refuses to overwrite one that an incoming commit changes.

The installation plan uses nvm to install the latest Node.js LTS and sets `default` to `lts/*`. The updater activates that version before updating global Node tools. After a successful `upd`, your current Zsh session switches to it too. If you run `update-dotfiles` directly or have another terminal open, run `nvm use default` there and check `node -v`.

Before the macOS Homebrew upgrades, `upd` samples one pending formula bottle from the Tsinghua, USTC, and SJTUG mirrors. It ranks successful partial downloads by throughput for that run. Set `HOMEBREW_BOTTLE_DOMAIN` to choose a source explicitly. Homebrew can fall back to GitHub when no mirror qualifies or a mirror lacks a file. Casks use the download URLs in their definitions.

`upd` gives Homebrew one download queue for pending formulae and another for casks. The terminal shows how many packages are ready out of the total and identifies active transfers when their partial files can be matched. Unconfirmed or failed prefetches are reported separately. The updater then upgrades packages one at a time, and Homebrew resolves their installation dependencies. Individual upgrades retry failed prefetches. Set `HOMEBREW_DOWNLOAD_CONCURRENCY=1` in the environment to skip prefetching and have Homebrew download serially.

On configured Macs, `upd` refreshes Homebrew metadata before reconciliation and retries a failed refresh before upgrading. The installation plan skips exact registered Homebrew entries, while continuing to verify applications and run direct providers and managed effects. macOS installation-plan execution and `upd` share a lock in the dotfiles state directory. If a run is interrupted or fails, rerun `upd` to observe the machine again. The most recent run and its predecessor are available as `latest-update.log` and `previous-update.log`. The run log records elapsed time per phase, and the terminal summarizes the slowest phases.

The terminal shows one line per item, and a transient `Updating …` line while each item or batch runs:

```text
Upgraded discord 0.0.416 ==> 0.0.418
discord 0.0.418 ==> already latest
discord 0.0.416 ==> failed to update
```

Items are the dotfiles and Neovim config revisions, Homebrew formulae installed on request and all casks, explicitly installed APT/Pacman packages, npm and pnpm globals, Bun, Vite+, rustup and its toolchains, SDKMAN and its candidates, Pi and its packages, Neovim plugins, and global AI skills. Dependencies appear only when their version changes. Steps without versions, such as relinking or the tldr cache, appear only when they fail. During selected reconciliation the transient line is a progress bar with finished and total operation counts and the current operation. When a batch command fails, its changed items are still listed and the batch itself is reported as failed. Pinned formulae, and Bun without GitHub credentials, are reported as `skipped`. Tool output goes only to `${XDG_STATE_HOME:-~/.local/state}/dotfiles/latest-update.log` (mode 0600), together with every result line. The run ends with that path. Password prompts and GitHub browser login still reach the terminal.

GitHub CLI stays package-manager-owned. Debian and Ubuntu installs configure GitHub's official signed APT repository instead of relying on the older distro release. `upd` also configures that repository for an existing `gh` package even when GitHub CLI is deselected, then upgrades it with system packages. The signing keyring is checksum-verified; the `gh` version is not pinned. macOS installs and upgrades `gh` through Homebrew.

Global AI agent skills come from `catalog/ai-skills.tsv` (`source<TAB>skill`, sorted by source then skill; append `#<ref>` to a source to pin a branch, tag, or full commit). The `skills` CLI keeps the files in `~/.agents/skills` (the `universal` store shared by Pi, Codex, and Zed), symlinks them into `~/.claude/skills`, and records them in `~/.agents/.skill-lock.json`. A skill counts as installed only when the lock matches the catalog row and every root can read it; reconciliation, removal, and `upd` also prune links whose store entry no longer exists.

`upd` checks installed GitHub skills by source and ref, compares their folder hashes, and installs changed skills in one batch per source/ref. It uses `gh api` when available and falls back to Git for the tree lookup. Other source types and moved skill paths use the CLI's update behavior. Failed checks and installations fail the skills step while independent sources continue. Run `./tools/update-ai-skills --check` to preview the batches without installing or pruning links. `./install ai_skills` remains the full catalog install/repair command, including skills not currently installed.

Neovim updates sync the maintained `custom` branch and update its plugins. Pending Kickstart changes are recorded in the update log for review; run `sync-nvim` explicitly to merge them. A failed configuration sync skips plugin updates and logs the reason. Generated setup failures are also named in the final update summary.

Bun upgrades use an existing `GITHUB_TOKEN`, `GITHUB_ACCESS_TOKEN`, or `GH_TOKEN`, or a process-scoped token from an authenticated GitHub CLI. Without one, `upd` reports Bun as `skipped` and logs `gh auth login` guidance rather than consuming GitHub's anonymous API quota.

Vite+ installs its global `vp` CLI under `~/.vite-plus` using the [official installer](https://viteplus.dev/guide/global-cli). Fresh installs prefer the existing Node.js and package managers, leaving nvm and Bun as their owners. Existing installations at that location and their preferences are left unchanged. The managed Zsh config loads its environment, and `upd` runs `vp upgrade` for this installation even when Vite+ is deselected. Vite+ data is retained; use `vp implode` explicitly if you want to uninstall it.

The TLA+ tools install a checksum-pinned `tla2tools.jar` (TLC and SANY) under `~/.local/share/tla2tools` and a `tla2tools` wrapper in `~/.local/bin` that runs it with the SDKMAN-managed Java, for example `tla2tools tlc2.TLC Spec.tla`. The managed Zsh config exports `TLA2TOOLS` when the jar exists, which the `statechart` agent skill reads instead of installing TLC through mise. A rerun replaces any jar whose checksum no longer matches the pin.

openpyxl is installed so `python3 -I` can import it, because isolated mode ignores the user site directory. Linux uses the distribution package (`python3-openpyxl` or `python-openpyxl`). macOS has no Homebrew formula, so `install_openpyxl` runs `python3 -m pip install --break-system-packages` into the site-packages of the `python3` on `PATH`. It skips while the isolated import works and reinstalls after a Python minor upgrade empties site-packages. On macOS, removal is a force removal: the `installer` row in `catalog/removals.tsv` calls `remove_openpyxl`, which runs `python3 -m pip uninstall --yes --break-system-packages`. pip leaves the `et-xmlfile` dependency installed.

The OpenCode desktop app (`ai.opencode-desktop`) is selected separately from the OpenCode CLI (`ai.opencode`). macOS uses the `opencode-desktop` cask and Arch the `opencode-desktop` package. Debian and Ubuntu install the release `.deb` after checking it against the release's `SHA256SUMS`, and `upd` installs newer releases while the app is selected. The `.deb` puts the app at `/usr/bin/opencode`, the same command name as the CLI. The managed Zsh config puts `~/.opencode/bin` first, so `opencode` runs the CLI when both are installed and opens the app when only the app is.

### Pi and SeaShells

Pi is the default terminal coding agent. The linker installs the dark `seashells` and light `seashells-light` themes from `dot/.pi/agent/themes/` and selects `seashells` in `~/.pi/agent/settings.json`. Both use Pi's native theme format. Other Pi settings, authentication, and sessions stay machine-local. Select `seashells-light` through `/settings` for a light palette.

The linked `remember-model.ts` extension saves interactive `/model` selections and model cycling as the default for new sessions. It follows the last selected provider/model without pinning an ID. Restoring an older session and automated invocations do not change that default. Run `/reload` after first linking the extension into a running Pi session.

The former OMP default, work, deepseek, and free presets and their Zed ACP entries are retired. Relinking removes only their managed absolute config, theme, and instruction symlinks pointing into this checkout. It preserves profile directories, credentials, databases, sessions, backups, regular files, and unrelated symlinks.

OMP is no longer in the installation catalog or updater. Saved OMP selections are ignored with a stale-application warning, so they cannot reinstall it. Removing the program on an existing machine does not delete `~/.omp`, which contains login data and session history. Keep Bun and the shared AI skill store; other tools still use them.

The linker still manages Zed preferences through `dot/.config/zed/settings.json`. Existing settings are backed up as `settings.json.old` on first linking; other Zed state stays local.

## Notes

- Ordinary users need sudo administrator access. Before selection starts, setup may request the sudo password once, installs a validated `/etc/sudoers.d/zz-dotfiles-<uid>` entry granting that user passwordless sudo, and verifies `sudo -n`. Linux root runs avoid sudo. macOS setup must run as the target non-root user because Homebrew refuses root installs; Command Line Tools must still be provisioned outside the script. After visual confirmation, child processes receive closed stdin and non-interactive package-manager settings.
- Linux setup uses process-scoped systemd idle/sleep inhibition and, when a GNOME session is available, GNOME idle/suspend inhibition. Each optional lock is used only when it can be acquired without interactive authorization, so environments such as WSL2 continue without it. Locks are released automatically when setup exits.
- As the last action of a successful visual run on Linux or macOS, setup verifies that Zsh is the account's login shell, then opens a fresh Ghostty window running that Zsh login shell. By then the default plan has linked the managed `.zshrc` and Ghostty config, so Powerlevel10k can perform any first-run setup there. Unattended runs do not launch a terminal.
- On macOS, setup runs the selected font step immediately after plan confirmation, before application installation. It imports the generated `Seashells` and `Seashells Light` Terminal profiles with Hack Nerd Font Mono and the palettes under `dot/.config/ghostty/themes/`. Terminal cannot switch profiles with system appearance, so setup keeps `Seashells` as the default and startup profile and applies it to open tabs. Regenerate the tracked profiles with `/usr/bin/osascript -l JavaScript tools/generate-macos-terminal-profile.js dot/.config/ghostty/config.ghostty dot/.config/ghostty/themes/seashells Seashells >dot/terminal/SeaShells.terminal` and `/usr/bin/osascript -l JavaScript tools/generate-macos-terminal-profile.js dot/.config/ghostty/config.ghostty dot/.config/ghostty/themes/seashells-light 'Seashells Light' >dot/terminal/Seashells-Light.terminal`.
- Linux software comes from distro repositories whenever available. Debian/Ubuntu install `apt-fast` from its signed PPA, preconfigure it for 8 parallel downloads, and fall back to Nala or `apt-get`. Arch configures pacman for 8 parallel downloads. Official vendor APT repositories, `.deb` files, or native release binaries are fallbacks for applications absent from distro repositories. Flatpak is not used.
- Debian selects and caches its fastest archive mirror with `netselect-apt`; Arch ranks current HTTPS mirrors with Reflector (or `rankmirrors` on Arch ARM). Original source/mirror files are retained as `.dotfiles` backups. Set `DOTFILES_REFRESH_MIRRORS=1` for one setup run to rerank them.
- `catalog/` is the canonical inventory for installation steps, dependency groups, applications, prerequisites, ordered application providers, payload/support/effect actions, platform adapters, curated AI skills, and bounded cleanup recipes. `Brewfile` is a generated full compatibility artifact; regenerate it with `./tools/generate-brewfile >Brewfile`. Dependencies otherwise come from current Homebrew, npm, Cargo, GitHub releases, and official installer endpoints. There is no repository-maintained application version lockfile.
- Plan inspection snapshots each local package-manager inventory once and shows installed versions where they can be read safely. Available-update arrows use the current APT/Pacman/Homebrew metadata and a bounded npm registry check cached for six hours under `${XDG_STATE_HOME:-~/.local/state}/dotfiles/update-cache`; unsupported or failed upstream checks remain unmarked rather than being reported as current. Set `DOTFILES_UPDATE_CACHE_MINUTES` to adjust npm cache freshness and `DOTFILES_UPDATE_CHECK_TIMEOUT_TENTHS` to adjust its default three-second cold-check limit.
- Visual mode uses the repository-owned Bubble Tea/Bubbles/Lip Gloss helper. `tools/run-install-tui` downloads a pinned release binary only after matching its SHA-256 manifest entry. If acquisition fails, it builds from source only when a compatible Go toolchain already exists; it never installs Go. Set `DOTFILES_TUI_DISPLAY=rich|plain|ascii` to force an accessibility fallback; `NO_COLOR` selects plain rendering and `TERM=dumb` selects ASCII.
- Package lists are installed in batches. After bounded retries, a failed batch is retried one package at a time so an unavailable package does not block unrelated packages. Required failures stop setup after all entries have been attempted; individual applications and language add-ons are best effort.
- The required Foundation group configures `en_US.UTF-8` during dependency installation; `./install locale` is only needed for a manual repair.
- Linux writes Ghostty's `xdg-terminal-exec` preference under `XDG_CONFIG_HOME`; macOS leaves the default-terminal choice to the user.
- `./tests/run.sh` runs deterministic tests with local fake executables instead of live package repositories or mirrors. Latest-release Yazi compatibility is a separate scheduled/manual CI integration check.
- `./tools/run-act` replays the complete Linux GitHub Actions `checks` job through Docker against the current working tree. It cannot emulate the Apple Silicon/macOS smoke job; that boundary still requires GitHub's `macos-14` runner. See [`docs/research/act-local-actions.md`](docs/research/act-local-actions.md).
- `./tools/lint-shell` runs ShellCheck plus Bash/Zsh syntax validation over every tracked shell script, exactly as the `checks` job does; `.githooks/pre-commit` runs it over staged files and the linker activates the hook through `core.hooksPath`. `./tests/live/test-macos-inspection.sh` runs the read-only macOS inspection smoke locally through the verified release binary.
- See [`AGENTS.md`](AGENTS.md) for project structure and conventions, and [`docs/LEARNINGS.md`](docs/LEARNINGS.md) for repo-specific gotchas.
