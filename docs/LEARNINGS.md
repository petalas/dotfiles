# Learnings

Gotchas and insights discovered while maintaining these dotfiles.

---

## Running Terminal profiles must be imported through Terminal.app

- Terminal stores profile fonts and colors as native keyed archives inside the `com.apple.Terminal` preference domain. Keep the generated `dot/terminal/SeaShells.terminal` and `dot/terminal/Seashells-Light.terminal` exports as the native artifacts, and derive them from the corresponding Ghostty themes with `tools/generate-macos-terminal-profile.js`.
- The canonical dark and light SeaShells palettes are pinned to [`odysseyalive/omarchy-seashells-theme@00dca31`](https://github.com/odysseyalive/omarchy-seashells-theme/tree/00dca31761374d5526790dd8a10271edbc6f9ec8/omarchy/themes). Palette changes must update Ghostty, Kitty, Pi, the Powerlevel10k literal-color allowlists, and both generated Terminal profiles together; `tests/test-seashells-palette.sh` guards that contract. Shell and Powerlevel10k numeric mappings use ANSI indexes and do not need remapping when slot colors change.
- The `defaults` manual warns that a running application can ignore or overwrite external preference changes. A polling launchd job also misses short quit/relaunch gaps, leaving the profile unapplied indefinitely. When Terminal is running, open the native `.terminal` exports through Terminal itself, set the dark profile as its default and startup setting through Terminal's scripting interface, and assign it to every existing tab. Terminal always opens an import window and its scripting API cannot dismiss the shell-confirmation sheet non-interactively, so terminate that throwaway shell and hide its window. This changes the installer tab immediately without touching the live preference domain externally. Direct preference reconciliation remains safe when Terminal is not running.
- Reconcile only `Window Settings.Seashells`, `Window Settings.Seashells Light`, `Default Window Settings`, and `Startup Window Settings`. Preserve every other Terminal profile and top-level preference. Keep a fixture-plist mode in the apply helper so tests never write the host's Terminal preferences.
- JXA can expose a nested `NSUserDefaults` dictionary as an Objective-C bridge, a plain JavaScript object, a proxy without `isKindOfClass`, or an object with a nonstandard type tag. Do not infer whether it is a dictionary from JXA methods or JavaScript type tags. Pass the value to `NSMutableDictionary.dictionaryWithDictionary`; Foundation accepts dictionary representations and rejects arrays, functions, and scalar values. Native tests must exercise each shape because plist fixtures expose only the ordinary bridge on the test host.
- On a first macOS install, run the selected font step immediately after the user confirms the plan. The ordinary catalog step still runs later as an idempotent reconciliation, while the early pass lets the user see the managed font and palette during the longer application phase.

---

## Updater integration tests must follow the host's shell and OS branch

- macOS provides Zsh at `/bin/zsh`, while Linux distributions may use `/usr/bin/zsh`. Tests must resolve it with `command -v zsh` rather than hard-coding either path.
- Mocking `dotfiles_os` controls installation-plan resolution but does not change Zsh's `OSTYPE`. `update-dotfiles` chooses its system-package upgrade branch from the real host, so assertions for `linux_packages_upgrade` must remain conditional on a Linux test host.
- A restricted updater test `PATH` still needs `/usr/bin` on macOS for system commands such as `mktemp`. Stub `npm` and `tldr` ahead of it to prevent live global updates and cache downloads on Linux. The fake `lib/packages.sh` needs both `linux_packages_versions` and `linux_packages_upgrade`: a missing snapshot function fails the step before the upgrade runs.

---

## Updater diagnostics and GitHub-backed upgrades need explicit process boundaries

- Start `${XDG_STATE_HOME:-~/.local/state}/dotfiles/latest-update.log` before `git pull` and preserve its redirections across the post-pull `exec`; starting it afterward loses the command that can replace the updater itself. Keep the state directory mode 0700 and the log mode 0600, mirror stdout and stderr without merging their terminal channels, and repeat the path beside a failed summary.
- GitHub CLI credentials stored in the keychain are not environment variables, so Bun's self-updater and release-metadata requests otherwise use GitHub's anonymous API and can exhaust the shared 60-request hourly allowance. Give only the Bun child a process-scoped token. For `api.github.com`, add the authorization header only to that host. Prefer existing GitHub token variables and then `gh auth token --hostname github.com`; never expose the token in logs or send it to release-asset hosts. If no credential exists, skip Bun with login guidance rather than making an anonymous request or switching automatically to Bun's remote installer.
- The updater keeps the original terminal on descriptor 3 (`DOTFILES_UPDATE_TERMINAL_FD`) and sends stdout and stderr only to the log. Result lines go through `lib/update-report.sh`, which writes each line to both. Zsh keeps descriptor 3 across the post-pull `exec` and passes it to Bash children. Anything a person must read while a tool runs, such as the one-time code from `gh auth login --web`, must be redirected to that descriptor explicitly. Prompts from `sudo` and Git credentials use `/dev/tty` and still appear.
- Compare the machine lock's device and inode with those of inherited descriptor 8 by passing the descriptor to macOS `stat` on stdin. Bash's `-ef` check missed the inherited descriptor and treated reconciliation as a competing run. Redirect stderr on the group around the probe so Zsh keeps a closed-descriptor error quiet on initial startup. The regression test keeps the Zsh lock owner alive while the Bash installation-plan engine runs.
- Zsh-sourced helpers must not declare locals named `path`, `status`, or other Zsh specials. `local path` silently empties `PATH` (its tied array), so the next external command fails with `command not found`. Bash runs the same code without error.
- `IFS=$'\t' read` merges consecutive tabs because tab is IFS whitespace, so an empty middle field shifts later fields left. Result records with optional fields use the unit separator (`\037`) instead.
- Updater tests must set `SDKMAN_DIR` and `XDG_CONFIG_HOME` to their fixture. Replacing `HOME` alone does not override an inherited SDKMAN path and can make a supposedly isolated test update the host's real candidates. GitHub's Ubuntu runners export `XDG_CONFIG_HOME=/home/runner/.config`, so the updater then looked for the Neovim fixture outside the test home and the `nvim plugins` assertion failed only on Linux, silently. `tests/run.sh` now names the file, line, and command of any bare assertion that fails; reproduce Linux-only environment leaks on macOS with `XDG_CONFIG_HOME=/tmp/elsewhere ./tests/run.sh`.

---

## Zsh substitution replacements preserve unnecessary backslashes

- In zsh `${value//pattern/replacement}`, a backslash needed to quote the pattern is not also needed before an ordinary `%` in the replacement.
- Using `${value//\%244F/\%8F}` produced a literal `\%8F` in the Powerlevel10k frame. Use `${value//\%244F/%8F}` so the prompt receives `%8F` without a visible backslash.

---

## Pi Codex fast-mode benchmarks need visible-token timing and socket cleanup

- Codex's `fast` speed tier maps to request `service_tier: "priority"`; this is the correct mapping, not a reversed toggle. Match the current `openai-codex` model in context, request payloads, streamed messages, and status text rather than pinning a model ID. Other providers must remain unchanged and `/fast` must warn instead of claiming to enable unsupported priority processing.
- `/fast` remains default-on and session-wide across Codex model switches. Reset TPS comparisons and character/token calibration on model selection so measurements from different models do not mix. Keep these two fixed mode slots rather than accumulating per-model history.
- `bash tests/test-pi-fast-mode.sh` loads the actual extension with the installed Pi loader and checks request payloads, command notifications, footer rendering, and streamed TPS without provider calls. It skips when the Pi npm package is unavailable. The changed request boundary uses type narrowing instead of a payload cast; event messages already have discriminated types.
- Pi's `usage.output` includes hidden reasoning tokens. For the footer's user-visible TPS, subtract `usage.reasoning` and measure from the first `text_start` through the last `text_end`. Measuring all output from stream start mixes reasoning/prefill latency into TPS and can make a faster tier look slower.
- Short responses are noisy, and prompt-cache state can dominate comparisons. The first manual fast test after `/reload` had a full cache miss while the standard test immediately reused the prompt cache, so those two numbers were not comparable.
- Standalone Codex WebSocket benchmarks must call `closeOpenAICodexWebSocketSessions()` when finished; otherwise Pi's reusable connection timer keeps Node alive for several minutes and looks like a hung benchmark.

---

## Pi model choices are session-local unless explicitly persisted

- Pi 1.2.0 selects a `/model` result without persisting it when Enter is pressed. Ctrl+S saves the startup default. Removing a stale `defaultModel` alone therefore does not implement last-selected-model behavior.
- The linked `dot/.pi/agent/extensions/remember-model.ts` saves `model_select` events from terminal sessions, except `source: "restore"`. It does not save startup models or selections from RPC, JSON, or print invocations. No provider or model ID is pinned in the extension or linker.
- Use Pi's exported `SettingsManager.setDefaultModelAndProvider()` and await `flush()`. Its writer locks and merges modified fields, so model persistence does not overwrite preferences changed by another session. Drain and propagate its errors; malformed settings must remain untouched. Project defaults still take precedence and are not rewritten.
- `bash tests/test-pi-remember-model.sh` discovers the actual linked extensions in an isolated agent directory, emits selection events, and checks the next model through Pi's installed startup resolver without provider requests. It also checks restore/automation exclusions, preference preservation, and malformed JSON.
- Power of Ten deviations for this extension: rule 3 uses managed-runtime allocations for one short-lived Pi settings writer per selection, with no retained cache or background work; rules 8 and 9 use Pi's required registration and dispatch for one known event handler. Upstream owns settings-file size, allocations, and lock retries; this extension does not bound them. Loader/resolver tests and strict TypeScript checks verify the handler and error path. Reassess these dependencies if Pi adds a public persistence action or changes its settings writer.

---

## Retiring OMP preserves machine-local data

- Pi's `dot/.pi/agent/themes/seashells.json` and `seashells-light.json` already contain the same pinned palettes as the retired OMP copies. They use Pi's schema and omit OMP-only Python-mode and status-line tokens. Keep these Pi files as the agent-theme definitions; no YAML model-role settings belong in Pi's `settings.json`.
- The linker removes only the former default, work, deepseek, and free destinations when they are absolute symlinks to this checkout's retired OMP config/theme files or shared `dot/AGENTS.md`. Check `-L`, not `-e`, because deleted sources leave dangling links. Preserve profile directories, databases, sessions, backups, regular files, relative links, and links to other locations. `tests/test-link-dotfiles.sh` covers migration, repeated cleanup, foreign files/links, and a fresh home with no `.omp` directory.
- Remove OMP from applications, platform actions, removal recipes, the installer registry, frozen addon fixtures, and the updater together. Saved `app.ai.omp=on` selections are then ignored as stale rather than reinstalling it. `tests/test-install-catalog.sh` covers full/default/stale-record plans and installer listing; `tests/test-update-install-plan.sh` checks that an OMP command still present on a machine is not invoked.
- This machine had three Bun global roots: `@oh-my-pi/pi-coding-agent`, `@oh-my-pi/pi-natives`, and `@oh-my-pi/pi-natives-linux-x64`. Removing only the CLI leaves the separately registered native packages. Remove all three through Bun with `--global --offline --ignore-scripts`; other platforms can have a different native package name, so inspect the global manifest first.
- Bun 1.4.3 left a 644 MiB global `node_modules` tree after removing all three roots and deleting its empty lockfile. `bun pm ls --global` then fails with `missing lockfile`, which is not evidence of remaining registrations. Check the global `package.json` and executable path. This dependency tree was safe to remove only because its original roots were exclusively OMP and its final manifest was empty. Preserve shared global packages, Bun itself, the download cache, source checkouts, `~/.omp`, and `~/.agents/skills`.

---

## ChatGPT replaces the Codex desktop cask

- Homebrew deprecated `codex-app` on 2026-07-12 with `chatgpt` as its replacement. An existing `Codex.app` can update itself into the unified ChatGPT app while retaining its old bundle path. Installing `chatgpt` alongside it creates two copies with the same `com.openai.codex` identifier; Homebrew upgrading `ChatGPT.app` does not update `Codex.app`.
- The catalog ID is `ai.chatgpt` and uses the `chatgpt` cask for installation and removal. It was `ai.codex-app` until 2026-10-09; a saved selection under the old ID is ignored with a stale-application warning. The Codex CLI remains separate.
- Remove an existing duplicate with `brew uninstall --cask codex-app` after quitting the desktop app. Never add `--zap`: both copies share Codex settings, tasks, and support data. Reopen `/Applications/ChatGPT.app` afterward.

---

## The OpenCode desktop deb uses the CLI's names

- The release asset is `opencode-desktop-linux-<arch>.deb`, but the Debian package is named `opencode` and installs the GUI at `/usr/bin/opencode` (checked in 2.6.7). The CLI from `opencode.ai/v2/install` is `~/.opencode/bin/opencode`. A bare `command -v opencode` therefore cannot tell them apart: probe each absolute path, and ask dpkg for the desktop version.
- Arch names them separately: `opencode-desktop` installs `/usr/bin/opencode-desktop` and depends on the `opencode` CLI package, so selecting the app there also installs a second CLI at `/usr/bin/opencode`. `~/.opencode/bin` still comes first in the managed Zsh `PATH`.
- The stable desktop app keeps its profile in `rune-opencode.stable`, not in the CLI's `~/.config/opencode` or `~/.local/share/opencode`.

---

## Homebrew package name collisions

- `maestro` on Homebrew splits into two completely unrelated projects:
  - **Cask** `maestro` — Maestro AI agent command center from runmaestro.ai.
  - **Formula** `mobile-dev-inc/tap/maestro` — Mobile Dev Maestro CLI for mobile E2E tests (requires tapping `mobile-dev-inc/tap` first).
- Both can be installed side-by-side; the CLI binary lives at a different path from the cask app.
- The Mobile Dev CLI needs Java 17+, so install `temurin@17` alongside it on macOS.

---

## Apple Bash 3.2 differs at test process boundaries

- Under Apple Bash 3.2, expanding a declared but empty array such as `"${step_ids[@]}"` still raises `unbound variable` when `set -u` is active. This affects ordinary argument arrays too, including bootstrap's no-argument handoff. Branch on the array length before expansion. The live Homebrew adapter smoke reached the first catalog row and exposed the catalog form before any removal.
- A fake executable that relies on `set -e` after a compound `[[ ... && ... ]]` condition can continue under Apple Bash 3.2 even when that condition is false. Use an explicit `if` plus `exit 1` when the fake's status is the behavior under test.
- Restricted test paths must not call `sha256sum` directly. macOS may expose it under `/sbin`, outside the fixture path, while Linux puts it elsewhere. Call the installer's SHA-256 helper so tests exercise the same `sha256sum`/`shasum` fallback as production.
- Release fixtures must control `uname -m`; an x86_64 asset fixture otherwise fails on Apple Silicon before it tests installation. BSD `wc -l` also pads its count, so compare it numerically rather than as an exact string.
- Linux-only direct installers still run in deterministic tests on macOS. Avoid GNU-only mutations such as `sed -i`; write transformed output to a staged file so the same code works with BSD sed at the test boundary.
- `lib/install-plan` keeps errexit and pipefail but disables nounset only on Bash versions older than 4. External catalog/protocol fields remain explicitly validated. Keep the macOS live adapter job because Linux Bash cannot reproduce this shell-runtime boundary.

## Pacman removal does not accept the APT-style `--` separator

- The catalog already validates package names and invokes pacman without a shell, so an option separator is unnecessary. `pacman -R --noconfirm -- package` was interpreted incorrectly and reported the installed package as an unavailable target in the disposable Arch adapter smoke.
- Use `pacman -R --noconfirm package`. Keep the scheduled Arch container smoke because fake adapters cannot catch package-manager CLI grammar differences.

## Frozen catalog fixtures need a fixed collation locale

- Catalog parity fixtures are sorted text. `en_US.UTF-8` orders `python@3.14` before `python-setuptools`, while the GitHub runner's C locale orders the hyphen first; a silent `cmp` then fails only in CI.
- `tests/test-install-catalog.sh` exports `LC_ALL=C`, and every sorted frozen fixture must be generated under that same locale.

## Debian availability should use guest-native providers, not host assumptions

- Debian 13 carries many applications that were accidentally macOS-only in the catalog (`fastfetch`, `glab`, `git-delta`, `hyperfine`, Poppler tools, GIMP, VLC, OpenSCAD, and others). Treat absence of a platform row as a catalog gap, not evidence that upstream lacks Linux support.
- Prefer Debian package registrations when trixie owns the package. For `dust` and `bottom`, use the projects' documented Cargo packages and declare the Rust application prerequisite, preserving exact custody through Cargo. First-party direct providers are also valid when they have verified artifacts, same-run command activation, custody receipts, bounded cleanup, and deterministic tests; uv and Zed now establish that boundary.
- WSL2 supports Debian GUI packages through WSLg, but it does not make VPNs, emulators, hardware tools, game clients, or host desktop utilities safe guest defaults. Zed can be installed from its verified Linux release, but its Vulkan requirement remains a runtime capability rather than catalog availability. Keep the other hardware- or host-sensitive applications unavailable until a specific WSL policy and receipt-aware adapter exist. See `docs/research/debian-unavailable-applications.md`.

## Required language toolchains need managed providers and same-run activation

- Debian's `nodejs`/`npm` and `cargo`/`rustc` packages can satisfy a command-presence probe while being too old for the current npm and Cargo applications. This caused global npm permission failures under `/usr/local`, Pi's Node version rejection, and Cargo packages rejecting the system compiler.
- Node is owned by the pinned nvm installer and tracks nvm's `lts/*` alias for the latest LTS release. The installer sets `nvm alias default 'lts/*'` so new shells follow LTS too. Rust is owned by rustup and tracks the stable channel. Keep the native package rows out of every platform catalog so one application has one toolchain owner.
- Sourcing `nvm.sh` normally runs automatic version selection. If the inherited `PATH` contains a Node binary whose reported version does not match its nvm directory, that selection returns 3 and aborts the installer before it can repair Node. Load nvm with `--no-use`; the following managed operation explicitly installs and selects the quoted `'lts/*'` alias.
- `lib/install-plan` changes `PATH` only in its Bash process. After reconciliation, `update-dotfiles` must select the new nvm default before it runs npm or Pi. If a different application failed, the plan's `--report` still records whether `languages.node` succeeded. The `upd` function must also select the default in the calling Zsh. Sourcing `nvm.sh` alone preserves a version already on `PATH`.
- User-scoped installers must activate their bin directories in the current catalog process, not only modify a future login shell. The dependent npm/Cargo actions run immediately afterward. Keep nvm loading in `dot/zshrc`, Cargo's bin directory in `PATH`, and the Bun installer's same-run PATH refresh covered by `tests/test-managed-toolchains.sh`.
- JVM toolchains are likewise owned by SDKMAN rather than native packages: Java, Gradle, Kotlin, and Maven install their latest stable candidate and activate it in the current catalog process. Keep SDKMAN loading in `dot/zshrc`, expose the shared bootstrap and candidate install as progress operations, and remove only the selected candidate tree—not shared SDKMAN state. Keep those boundaries covered by `tests/test-managed-toolchains.sh` and `tests/test-install-catalog.sh`.
- SDKMAN does not move a candidate directory to the front when that exact directory already exists later in an inherited `PATH`. A fresh shell can therefore keep `/usr/bin/java` or Homebrew Gradle active even though SDKMAN reports a current version. Remove inherited SDKMAN candidate directories before sourcing its shell loader, and explicitly promote a candidate after installation in the current catalog process.
- SDKMAN's Bash loader and functions read unset internal variables, so sourcing or running them under `set -u` fails with errors such as `SDKMAN_CANDIDATES_API: unbound variable`. The shared installer suspends nounset only around SDKMAN initialization and candidate installation, then restores the caller's setting. Keep both halves of that boundary in the managed-toolchain test.

## Platform catalog schema changes must include language-addon readers

- `lib/install-plan` is not the only reader of `catalog/platforms/*.tsv`: `installers/install_node_deps.sh` and `installers/install_rust_deps.sh` read those rows directly to restore npm and Cargo add-ons.
- When provider and action-role columns were added, catalog parity and plan tests still passed while both addon installers silently selected zero packages. Keep `tests/test-language-deps.sh` in the full migration gate and search for direct platform-catalog readers before changing columns.
- `tests/test-language-deps.sh` executes the direct reader for the runner's detected OS. Expectations for Debian-only Cargo rows must be conditional; otherwise they pass in a Debian development VM and fail on the Ubuntu CI runner before exercising retries.

## Aggregate custody cannot authorize an exact removal method

- An application can have several possible providers (for example APT plus a direct installer). Reporting only `custody=managed` loses which mechanism actually established custody and can make preparation remove every candidate package identity.
- Inspection artifacts therefore include one aggregate `observation` plus exact `mechanism` rows. Remove prefers those exact mechanism rows and expands the broader cleanup recipe only when no exact mechanism is available. Do not prepare both sets speculatively: a package identity often appears in both the install action and cleanup recipe, and executing the duplicate removes it once then falsely fails on the second attempt.
- A direct-install receipt may be created only when the command was absent before a successful installer run or when an existing valid receipt is being refreshed. A successful no-op installer over a pre-existing unreceipted command must not claim custody.
- Receipt version discovery must not execute an arbitrary installed target. Bitwarden's Debian launcher prints display diagnostics and starts Electron for `--version`; piping that through `head` closes stdout after the first diagnostic and crashes Electron's logger with `write EPIPE`. Read versions from package metadata for packaged desktop applications, invoke `--version` only for explicitly known CLI installers, and capture complete CLI output before selecting its first line.
- Prepared-run application arrays contain only platform-available applications, while catalog arrays include unavailable entries. Their numeric indices diverge at the first unavailable application. Never pass a prepared-run index into catalog inspection; cross that boundary by stable application ID. Otherwise adapters can succeed but post-operation verification inspects neighboring applications, producing a false exit 1 and a shifted run report.

## Release helper hashes must disable Go VCS stamping

- `-trimpath` and an empty build ID are not enough for reproducible Go binaries when building inside a Git checkout. Go also embeds VCS revision and dirty-state metadata by default, so an artifact built before commit has a different SHA-256 after the same source is committed.
- Use the Go toolchain pinned in `.github/workflows/release-tui.yml` for `tests/test-tui-release-manifest.sh`. Go 1.24.2 from `go.mod` built the TUI but failed the Linux amd64 checksum on an unchanged checkout. The release toolchain, Go 1.26.6, matched all targets.
- Build release helpers and verify `catalog/tui-releases.tsv` with `go build -buildvcs=false -trimpath -ldflags='-s -w -buildid='`. The release-manifest test intentionally rebuilds every target after commit so this cannot silently recur.

## A terminal TUI must treat height and stage context as part of its interface

- Tracking only terminal width made the first state-aware selector render dozens of application-card lines below an 80×24 viewport. It also rendered all four lanes as columns until 90 cells, where labels and evidence were already unreadable.
- Every interactive view now consumes both dimensions, reserves fixed rows for the Plan/Review/Run stepper, all four outcome names, and controls, and windows the variable application/review content around the cursor. Tiny terminals show a bounded resize view rather than overflowing.
- The `choose` command must honor its own “Enter opens review” help text. Exiting directly from Plan made the separate prepared-run review feel like an unrelated second UI. Keep the state-transition and 80×24 bounds tests at the model seam.
- Successful interactive inspection uses the alternate screen and leaves no static “run settled” report behind before Plan opens. Redirected runs still print their final report for automation and diagnostics.
- Compact rows should carry state text independently of color: rich mode colors the application/current state and any changed desired state, while plain and ASCII modes retain the same `current -> desired` wording. Once rows contain ANSI styling, truncate with the ANSI-aware `x/ansi.Truncate`; rune slicing can cut an escape sequence and corrupt the rest of the terminal.
- Outcome buckets are summaries, not list-navigation surfaces. Moving an application into another filtered lane after `e/u/r` destroys spatial context just when the user needs to verify the new scheduled state. Keep one catalog-order, group-filtered planning tree; update the selected node and outcome counts in place.
- A pre-preparation choice review and a prepared-run review look like the same screen but require two Enter presses. Choice collection should leave Plan immediately; only the prepared artifact has exact/cleanup methods and blockers, so it is the sole meaningful review and confirmation boundary.
- The catalog's real tree is dependency-group root → application leaves. Application prerequisites form a graph with shared nodes and must not be presented as tree parentage. Emit canonical group labels in the TUI selection artifact; deriving labels from IDs loses names such as “Terminal & shell.”
- Persistent disabled-reason rows make the tree jump even before an action is attempted. Keep compact rows one line and replace the fixed summary/status line with the rejection reason only after an invalid `e/u/r` action.
- Exact removal and cleanup fallback are execution methods, not separate user intents. Expose one Remove outcome: prefer exact custody-backed mechanisms, automatically select a curated cleanup recipe only when exact removal is unavailable, and disclose fallback targets in the confirming review. `force` exists only as a prepared removal mode; `lib/install-plan` rejects it as a selection or prepared application outcome. The pinned TUI release still maps a legacy `force` outcome to Remove; drop `legacyForce` from `cmd/dotfiles-tui` with the next `tui-v*` release, since changing the source invalidates the pinned manifest hashes.
- The prepared review itself is the destructive confirmation boundary. Requiring application labels and `REMOVE <count>` after showing the digest-bound artifact adds friction without adding information or stronger binding; Enter approves exactly the displayed artifact, Esc cancels, and execution remains unattended.
- Removal capability gates apply only when machine state might actually be changed. An absent application already satisfies Remove: `r` must cancel `absent -> present` even though inspection correctly reports exact and cleanup capabilities as disabled, and preparation must emit no removal adapter for that no-op. Otherwise group counts can change while absent children incorrectly remain scheduled for installation.
- A trusted test plan skips live post-operation inspection; it does not suppress unrelated Ensure adapters in the same prepared run. Tests for absent-removal no-ops must assert that no `remove`/`force` adapter was invoked, not that the entire adapter log is absent.
- A few happy-path transition examples are insufficient because availability, four presence values, three desired outcomes, and two removal capabilities are independent axes. Keep a literal 24-row availability × presence × outcome matrix at the interactive render seam, plus a 16-case presence × exact/cleanup capability matrix and separate required/retained/group tests. Literal expected transitions avoid reproducing the implementation algorithm inside the test.

## CI shell lint and live smoke checks must be reproducible from one local entry point

- GitHub's Ubuntu runner ships ShellCheck 0.9.0 while Homebrew ships 0.11.0, and the older release still reports SC2120 for a function whose only in-file caller relies on a `${1:-default}` parameter. Pass the argument explicitly at every call site instead of defaulting inside the function. `tools/lint-shell` is the single lint entry point for CI, `.githooks/pre-commit`, and developers; set `SHELLCHECK=/path/to/shellcheck-v0.9.0/shellcheck` (a release tarball from koalaman/shellcheck) to reproduce the runner's verdict before pushing, or run `tools/run-act`, whose image also carries 0.9.0.
- The scheduled macOS inspection smoke must derive its expected application set from every catalog source the plan loads. It counted only `catalog/applications.tsv` rows and failed weekly, without diagnostics, once AI skills joined the inspection plan. `tests/live/test-macos-inspection.sh` now owns that check, prints the progress tail and the id diff on failure, and runs read-only on a developer Mac through the verified release binary.

## GitHub Action runtimes come from each action, not setup-node

- `actions/checkout@v4` declares `using: node20` in its own `action.yml`. GitHub-hosted runners may temporarily force that action onto Node 24, but emit a deprecation warning on every job.
- `actions/setup-node` would not change another action's internal runtime. Upgrade the action itself: `actions/checkout@v7` and the existing `actions/setup-go@v6` both declare Node 24. Major action refs intentionally receive compatible fixes within that major; the workflow does not need a separate project Node runtime.

## Bubble Tea progress needs consumed terminal replies and a dedicated event channel

- Bubble Tea v2 sends mode 2026/2027 capability queries even when `WithInput(nil)` disables the reader. Ghostty replies were left in canonical input, echoed as `^[[?2026;2$y`, and later appeared at the shell prompt. For progress-only views, pass Bubble Tea a conservative renderer environment with terminal-query triggers removed; the child command still receives the real environment. Keep the Python PTY emulator test, which answers the queries and detects unread replies exactly as a terminal does.
- Engine events cannot share stdout with adapter diagnostics. A command can emit a tab-separated line beginning with `event` and be mistaken for a malformed protocol record. The helper now gives the engine a dedicated inherited file descriptor 3; stdout and stderr are logs only. Direct engine callers retain stdout events when no descriptor is declared.
- Build each event as one shell string and write it once so a logical record cannot be split across writes. Initialize that shell string with ANSI-C quoting (`$'event\t1'`), not ordinary single quotes, which preserve `\t` literally. Rejected records include a safely quoted value in the error.
- The progress helper reads the event descriptor, stdout, and stderr concurrently. Sending the completion message as soon as `cmd.Wait()` returns can overtake queued scanner messages, leaving the final view at `0/N` even though execution settled. Wait for all three scanners before sending completion; the deterministic TUI test uses a fast command intentionally so this ordering regression remains visible.
- Closed stdin does not prevent an unattended child from reopening `/dev/tty`. A live run stalled in `yazi --version`: Yazi opened the progress pane's TTY, initialized terminal-query workers, and waited while Bubble Tea was also consuming replies. Start the engine in a new session with no controlling TTY and signal its process group for cancellation. The PTY regression child explicitly attempts to open `/dev/tty`.
- Do not mask terminal deadlocks with a guessed installer timeout, and do not generically retry arbitrary adapters after unknown partial effects. Preserve adapter exit codes and post-operation inspection; use the existing bounded retry/repair logic only where the package or language installer owns idempotent retry semantics.
- Progress keeps only five diagnostics on screen, which is insufficient for a live stall. Mirror timestamped event/stdout/stderr records into mode-0600 `latest-run.log` from process start, include start/finish records, and show the path in the progress view. Do not log the environment or authorization material.
- Application-level progress hides substantial work: one application can own several APT, Homebrew, npm, or Cargo entries, while direct toolchain installers can own several sequential phases. Build the operation registry before execution from every selected catalog action, declared installer phase, removal method, standalone setup step, and application verification. A shared package-manager batch may start and settle several registered operations together, but must not collapse them into one count. Direct installers that expose phases must execute them through `run_installer_operation` so the declared total and emitted lifecycle cannot drift.

## Brewfile environment gates are not a selection interface

- `brew bundle` evaluates the Brewfile as Ruby, but Homebrew sanitises arbitrary environment variables before evaluation. This made historical `SKIP_*` gates unreliable unless wrappers translated them to `HOMEBREW_*` names.
- Installation-plan records now own group and application selection on every platform. `Brewfile` is a generated full compatibility artifact, while catalog reconciliation materializes a selected temporary Brewfile.
- Do not reintroduce environment-variable selection gates in `Brewfile`; they create a second ownership surface and do not apply consistently to direct and wrapped Homebrew runs.

---

## Tap-qualified Homebrew registrations need canonical observation identities

- A catalog install identity is not always accepted as a `brew list` argument after installation. `wix-incubator/brew/applesimutils` installs into the short `applesimutils` rack, and Homebrew may report a tap alias from `brew list --full-name` while `brew info --json=v2` retains the canonical `full_name`.
- Snapshot `name`/`full_name` and `token`/`full_token` aliases from `brew info --json=v2 --installed`. Key the inventory by action kind as well as identity because a formula and cask can share one short name. For a direct post-operation check, first resolve a qualified identity through `brew info`, then verify its short registered rack or cask token.
- Keep both inspection and reconciliation postconditions in the regression test. Fixing only the version inventory makes the visual plan accurate while unattended reconciliation still exits 1 after a successful Homebrew batch.

---

## Homebrew 6 requires explicit third-party tap trust

- Symptom: `brew bundle` aborts with `Refusing to load formula ... from untrusted tap`, and `set -e` prevents every later installer from running.
- Cause: Homebrew 6 treats non-official taps as executable, untrusted code by default. A short formula name can resolve to an already-tapped third-party repository, but Homebrew will not evaluate it without explicit trust.
- Fix: declare formula-scoped trust in the Brewfile, e.g. `brew "wix-incubator/brew/applesimutils", trusted: true`. Do not disable tap trust globally or trust a whole tap when only one formula is needed.
- `brew-deps.sh` first runs one ordinary `brew bundle`. If reconciliation fails, `lib/homebrew.sh` retries active entries with one-entry Brewfiles copied exactly from the original, preserving options such as formula-scoped `trusted: true`. Homebrew itself is required, while individual non-Homebrew language tools remain best effort.
- Do not run `brew bundle cleanup` from unattended setup. Without `--force`, Homebrew 6 hard-codes a confirmation prompt when it finds drift; with `--force`, it actually uninstalls software. Keep cleanup as an explicit manual operation.

---

## Homebrew upgrades must isolate broken packages

- Symptom: `brew bundle` fetched several upgrades, then one cask checksum mismatch made the whole command fail and prevented `upd` from reaching `brew upgrade`. In July 2026, T3 Code 0.0.29's GitHub release asset had been replaced after the Homebrew cask recorded its SHA-256, so the downloaded file no longer matched Homebrew's expected checksum.
- Never bypass a checksum mismatch or patch the cask automatically. It can indicate either an unsafe download or an upstream release that was mutated; Homebrew or the vendor must publish corrected metadata.
- `brew bundle` upgrades declared entries by default. Use `--no-upgrade` to make it a reconciliation step, with a fallback that retries only missing entries individually if the batch fails. npm reconciliation follows the same missing-only rule; `upd` handles available global npm upgrades afterward, while Pi updates itself and its packages with `pi update --all`.
- The interactive `upd` shell function uses `lib/homebrew.sh` to isolate upgrades so one broken package does not hide later updates.
- Commands started inside a `while read` loop inherit the loop's stdin. A source build during `brew upgrade` consumed the remaining `brew outdated` package names, printed them inside the build log, and silently skipped those upgrades. Redirect every isolated upgrade's stdin from `/dev/null`.

---

## Conflicting Homebrew cask channels need an explicit migration

- Homebrew treats `claude-code` and `claude-code@latest` as conflicting casks. Changing the catalog declaration alone makes every reconciliation fail while the other channel remains registered.
- A channel switch therefore needs a one-time step: uninstall the old registration with `--force`, install the new cask with `--force`, and restore the old one if that fails. Claude settings under `~/.claude` and `~/.claude.json` remain retained user data. The `claude-code@latest` migration was removed on 2026-10-09 once every machine had switched.
- `t3-code` (Beta) and `t3-code@nightly` do not conflict: they install different app bundles. Changing the catalog alone would leave the Beta registration in place, and `brew bundle` fails on a machine where Nightly was installed by hand, because the app already exists. `_homebrew_migrate_t3_code_nightly` runs `brew install --cask --adopt t3-code@nightly`, which adopts an existing bundle or installs a fresh one, then `brew uninstall --cask --force t3-code`. Remove it once every machine has switched.

---

## Homebrew cask repairs may require macOS App Management permission

- A failed Google Chrome cask upgrade left a real app bundle at the old Caskroom staging path where Homebrew expected a symlink. Chrome's self-updated `/Applications/Google Chrome.app` was also root-owned, so even `sudo` could not repair or replace it without macOS App Management permission.
- Quit Chrome, grant the hosting terminal application App Management access in System Settings, then run `brew upgrade --cask --force google-chrome`. The force flag is a one-time repair for the stale cask state, not an updater default; unattended upgrades must not overwrite arbitrary conflicting applications automatically.
- Homebrew may lose the old app's quarantine approval while replacing it, so macOS can prompt once when Chrome next launches.
- Slack showed the same failure in September 2026. Preserve a conflicting real Caskroom app bundle in a private recovery directory before retrying a normal upgrade. If ownership changes then fail with `Operation not permitted`, stop and request App Management permission for the hosting application. Preserve any new backup created by the failed attempt too; do not make `--force` an unattended default.

---

## A self-renamed app leaves a stale Homebrew cask record

- Symptom: `upd` failed on `t3-code` with `It seems the App source '/Applications/T3 Code (Alpha).app' is not there.` The app had updated itself from the Alpha channel (0.0.45) to `T3 Code (Beta).app` (0.1.0), but Homebrew's install receipt still listed the Alpha bundle, so the upgrade could not remove the old version.
- Homebrew 7 already prevents downgrades of `auto_updates` casks. Without `--greedy`, it only reports one as outdated when the bundle at the current cask's app path is older than the cask version.
- One-time repair, no updater logic: `brew uninstall --cask --force <cask>` removes only the stale record because its app is already gone. Then `brew install --cask --adopt <cask>` registers the existing bundle without replacing it, which is safe while the app is running. Later upgrades go through the normal path, and the app's own updater keeps installing versions between cask releases.

---

## Docker Desktop cask upgrades delete its privileged helpers

- Symptom: after every `upd` that upgraded `docker-desktop`, macOS showed "Allow administrator access for a script started by Docker?" on the next Docker launch.
- Cause: the cask's `uninstall` stanza boots out `com.docker.vmnetd` and `com.docker.socket` and deletes their binaries from `/Library/PrivilegedHelperTools`. The new app then reinstalls them through a GUI admin prompt.
- Fix: after a successful upgrade, `homebrew_upgrade_individually` runs `sudo -n /Applications/Docker.app/Contents/MacOS/install config --user "$USER"`, Docker's headless installer for the helpers, `/var/run/docker.sock`, and `/usr/local/bin` symlinks. Without passwordless sudo it prints a note and Docker prompts as before.
- Race: since October 2026 Homebrew reopens every app it quit during `brew upgrade`, inside the upgrade command. A running Docker came back 3 seconds after the helpers were deleted and before `upd` restored them. It prompted for a password, then crashed with `repairing vmnetd configuration: configuring privileged port mapping: applescript error` because the restore had already reloaded vmnetd. Fix: if Docker is running, `upd` stops it with `docker desktop stop` before the upgrade, so Homebrew has nothing to reopen. It restores the helpers, then reopens Docker with `open -b com.docker.docker`. If Docker will not stop, its upgrade is skipped.
- Do not quit Docker with an Apple Event (`osascript -e 'quit app id "com.docker.docker"'`). During startup it kills the VM and Docker shows "the virtualization process exited without being asked to". `docker desktop stop` waits for a clean shutdown.
- Diagnose from `~/Library/Containers/com.docker.docker/Data/log/host/*.log`: grep for `vmnetd is not installed`, `applescript`, and `watchdog detected parent process disappeared`.

---

## Vite+ npm shims prompt on TTYs

- Vite+ places its `npm` shim before npm in `PATH`. After `npm install -g`, the shim checks whether each package binary is reachable and prompts once per invocation before linking it into `~/.vite-plus/bin`.
- The shim's non-interactive behavior is safe when stdin is closed, so global Node installs redirect stdin from `/dev/null`.
- npm 12 blocks unapproved lifecycle scripts, so a global package that needs its postinstall must be allowlisted with `--allow-scripts=<package>`. No current package needs it: Claude Code was the only one, and it now comes from the `claude-code` Homebrew cask on macOS and `install_claude_code` on Linux.
- Install the standalone global CLI through `install_vite_plus`, not a global npm `vite-plus` package, which is the project-local distribution. Pin the upstream installer to `VP_HOME=$HOME/.vite-plus` to match the existing Zsh loader and updater; fresh upstream installations otherwise use split XDG directories. Use `CI=true`, `VP_NODE_MANAGER=no`, and `VP_PM_MANAGER=no` for unattended setup without replacing nvm/Bun ownership. Confirm preferences in `~/.vite-plus/config.json`; there is no `vp env status` command.
- Probe the managed `~/.vite-plus/bin/vp` path, not any `vp` on `PATH`: a project-local Vite+ package also exposes `vp` but cannot satisfy the global installation or self-update contract.
- The tla2tools pin (version and SHA-256) must match `TLC_TOOL` in the `statechart` skill's `scripts/run.ts` in `petalas/skills`. Setting `TLA2TOOLS` makes that skill skip its own mise checksum, so the installer's check is the only integrity gate. Probe the `~/.local/bin/tla2tools` wrapper, not the jar: the catalog probes with `command -v`, and receipt discovery calls `--version`, which the wrapper answers without starting Java.
- openpyxl must import under `python3 -I`, which ignores the user site directory, so `pip install --user` does not satisfy it. Homebrew has no openpyxl formula and its Python is PEP 668 externally managed, so `install_openpyxl` uses `--break-system-packages` against the `python3` on `PATH`, not the catalog's pinned `python@` formula. A library has no executable for `command -v`, so `installer_python_module` in `lib/install-plan` observes presence and version through the isolated import. No receipt is written, because the site-packages path changes with each Python minor version. Custody therefore stays unverified and exact removal stays disabled, so macOS removes it by force through an `installer` row in `removals.tsv`: the engine sources the installers and calls `remove_<target>`. Targets must match `^[a-z0-9_]+$`.

---

## Bash/Zsh shared libraries must avoid Zsh readonly parameter names

- Symptom: sourcing `lib/nvim-sync.sh` from the zsh `upd` function failed with `_nvim_sync_prune_legacy_lazy_lock:14: read-only variable: status`.
- Cause: `status` is a readonly special parameter in zsh, so a Bash-style `local status` declaration fails when the shared file is sourced by zsh.
- Fix: avoid zsh special parameter names in files advertised as safe for Bash and Zsh; use specific names such as `lazy_lock_status` instead.

---

## `bun upgrade` re-appends its completions block to `~/.zshrc`

- Symptom: after `bun upgrade` (invoked via `upd`), `dot/zshrc` shows an unsolicited trailing block:
  ```
  # bun completions
  [ -s "/Users/nick/.bun/_bun" ] && source "/Users/nick/.bun/_bun"
  ```
- Cause: bun's `InstallCompletionsCommand` (Zig, `src/cli/install_completions_command.zig`) runs on every upgrade. It does a raw-text substring search over the rc file and appends unless it finds **either**:
  1. The absolute resolved path of `_bun` (e.g. `/Users/nick/.bun/_bun`) literally present, OR
  2. The exact string `# bun completions\n`.
- `$HOME/.bun/_bun` does **not** satisfy #1 — the search is on raw file text, no shell expansion.
- Fix: keep the literal `# bun completions` comment inside our `# bun` block in `dot/zshrc`. That sentinel is portable across machines; the absolute path isn't.

---

## Global AI skill installs should target owned runtimes

- `skills add --global --agent '*'` attempts every known target, including project-only agents without global skill directories. Mirroring the CLI's full supported-agent table also creates compatibility roots for products this repository does not install or configure.
- Keep the explicit target list limited to `claude-code` and `universal`. Do not add a `codex` or `pi` target: Codex reads user skills from `~/.agents/skills` (the universal store) per its docs; `~/.codex/skills` holds only Codex's bundled `.system` skills and its own installer output, and the `skills` CLI maps `--agent codex` to `~/.agents/skills` anyway, so a `~/.codex/skills` root would never be populated and `ai_skill_present` would report every skill as missing (2026-09-08). `universal` owns the canonical `~/.agents/skills` store used by Pi, Codex, Zed, and other Agent Skills-compatible consumers; only Claude Code requires its dedicated global root.
- Pi reads `~/.agents/skills` too (Pi 1.1.0 `docs/skills.md`), and `skills` 1.7.1 groups Pi under universal: `--agent pi` no longer links into `~/.pi/agent/skills`. Requiring that root made `ai_skill_present` report every newly added skill missing while Pi already loaded it (2026-10-09).
- Cover the exact list and the absence of wildcard, Eve, and PromptScript arguments in `tests/test-ai-skills.sh`. The list, each agent's global root, and every `skills` CLI call live in `installers/install_ai_skills.sh`; `lib/install-plan` and `tools/update-ai-skills` source that module rather than re-implementing catalog parsing or the runner.

---

## `skills remove` can leave dangling links in `~/.claude/skills`

- Symptom: Claude Code lists skills that were retired from `catalog/ai-skills.tsv` (e.g. `/tdd`, `/grill-me`), and `~/.claude/skills` holds broken symlinks into `~/.agents/skills` while `~/.pi/agent/skills` is clean.
- Cause: the CLI removes the store entry and the lock record but does not reliably remove every agent root's symlink, and the lock alone said "installed", so nothing noticed.
- Fix: `prune_ai_skill_links` removes dangling links that point into the store after every install, reconcile, removal, and `upd` skills step; `ai_skill_present` requires `SKILL.md` to be readable from each targeted root before a lock entry counts as installed. Links pointing anywhere else are never touched.
- Removal must not reuse the install shape. `skills remove --global --skill <name> --agent claude-code pi universal --yes` unlinks only those agents and keeps the store directory and the lock record, so the skill still looks installed; the next `upd` skills step or reconcile restores it. The unscoped `skills remove --global --skill <name> --yes` cleans every agent link, the store entry, and the lock record. `remove_ai_skill_global` therefore passes no `--agent`; `prune_ai_skill_links` still covers any link the CLI leaves behind (verified against `skills` 1.7.0, 2026-09-21).

---

## Global skills use one runner: `npx skills`

- `upd` used `bunx skills update --global` while installs used `npx`. `bunx` reuses per-package temp installs under `$TMPDIR/bunx-*`, and a partially extracted one fails with `ERR_MODULE_NOT_FOUND` (e.g. `yaml/dist/index.js`) until it is deleted.
- `tools/update-ai-skills` now updates through the same `npx --yes skills` wrapper as installation, so Node is the only prerequisite and the retry-after-`bunx-clean` workaround is gone. `dot/zshrc` keeps `bunx-clean` for other Bun tools.

## Global skill updates batch only changed installed skills

- `petalas/skills` contains skill definitions, not the `vercel-labs/skills` CLI. Changing its prompts cannot improve the CLI's update loop. CLI 1.5.24 checks repositories in groups but spawns one install per changed skill.
- `lib/ai-skill-updates.mjs` reads the global CLI lock, checks one GitHub tree per source/ref, and emits changed names for the shared installer wrapper. The catalog only owns desired installations; it must not limit maintenance of already installed skills. `./install ai_skills` unconditionally reinstalls the catalog and is not an update substitute.
- The CLI stores either a 40-character Git tree hash or a 64-character SHA-256 content hash, depending on whether it used the GitHub API or cloned during installation. Comparing these formats marks unchanged skills as outdated. Compare tree hashes for 40-character records; for 64-character records, fetch once and hash the skill's paths and file contents using the CLI's sorting and exclusions. The isolated real-CLI install test exposed this format switch, and its second run must report no changes.
- Include supporting files in hash comparisons. Use the repository tree hash for a root skill. Never compare a repository commit to a skill hash. Truncated API trees fall back to Git; failed checks fail the update instead of being reported as up to date. Moved paths, other source types, and unsupported hashes retain scoped CLI fallback behavior.
- Keep source batches sequential because installs share the CLI lock and store. The planner never writes the lock. The CLI owns installation and lock updates; `--full-depth` finds nested skills when installing from a repository root. `--check` performs no installs or link pruning.
- Resource bounds for this Node command: lock, subprocess output, and each content-hashed skill are limited to 32 MiB, locks to 10000 skills, trees and traversed skill folders to 200000 entries, and each lookup subprocess to 60 seconds. Managed-runtime allocations remain a Power of Ten rule 3 deviation, bounded by these inputs and sequential source processing. Temporary Git repositories are removed on success and failure. Git transfer size and the CLI's existing install lifetime remain outside these bounds; do not add concurrent writers or broaden this exception to a daemon.
- Run `tests/test-ai-skills.sh` for the installer contract and subprocess update cases. When verifying the real CLI, use an isolated HOME with stale hashes so a passing no-op check cannot hide a broken batch install.
- Catalog additions must update `tests/test-install-catalog.sh` too. The power-of-ten and two principle additions increased `petalas/skills` from 47 to 50 entries, but the old count assertion remained and broke the full suite. Check the newly added names as well as the count.

## Claude Code reads project AGENTS.md, but not the global one

- Since 2.1.277, Claude Code loads a project's `AGENTS.md` when the project has no `CLAUDE.md`, so repositories no longer need a `CLAUDE.md -> AGENTS.md` symlink.
- The fallback is project-scoped only. With `~/.claude/CLAUDE.md` moved aside, a headless `claude -p` session did not load `~/.claude/AGENTS.md` (verified on 2.1.284, 2026-09-29). Keep `dot/claude/CLAUDE.md` and its `@~/.claude/AGENTS.md` import.

## SDKMAN and pnpm updater diagnostics

- Our SDKMAN bootstrap uses `ci=true`, which disables `sdkman_selfupdate_feature`. `sdk selfupdate` then prints `Invalid command` but returns the help command's successful status. Respect the loaded setting and report an explicit skip; candidate metadata and upgrades remain independent.
- pnpm's global executables live under `PNPM_HOME/bin`, while its launcher can live directly under `PNPM_HOME`. Keep both paths in Zsh. `upd` must repair its child PATH too because relinking the shell configuration does not reload an already open shell. Report failed pnpm inventory commands rather than suppressing stderr and treating failure as an empty package list.

---

## gitconfig values containing `;` or `#` must be quoted

- Symptom: `git config -f dot/gitconfig core.pager` returned `if command -v delta >/dev/null 2>&1` — the value was silently truncated at the first `;`.
- Cause: in gitconfig syntax, unquoted `;` and `#` terminate the value as inline comments. An unquoted shell pipeline with semicolons is parsed as `value;  comment`.
- Fix: wrap any multi-statement shell expression in double quotes, e.g. `pager = "if ...; then delta; else less -R; fi"`. Applies to `core.pager`, `interactive.diffFilter`, and any other config key whose value is executed by `/bin/sh -c`.

---

## kitty `globinclude` rejects absolute / `$HOME` paths

- Symptom: kitty startup aborts with `Non-relative patterns are unsupported in line: globinclude $HOME/.config/...`.
- Cause: kitty's `globinclude` directive requires the pattern to be relative to the config file's directory (`~/.config/kitty/`). Absolute paths and `$HOME` expansion are rejected. `include` accepts absolute paths; `globinclude` does not.
- Why we use globinclude anyway: `include` on a missing file still logs a warning, whereas `globinclude` is silent when the pattern matches zero files — the right semantics for **optional** machine-specific configs (ml4w, pywal).
- Fix: write the pattern relative to `~/.config/kitty/`, e.g. `globinclude ../ml4w/settings/kitty-cursor-trail.conf` or `globinclude ../../.cache/wal/colors-kitty.conf`.

---

## kitty font families should use kitty syntax, not shell quotes

- Symptom: `kitty --debug-font-fallback` says a font is not found even though Font Book and `fc-match` can resolve it.
- Cause: shell-style single quotes in `kitty.conf` are not the right way to disambiguate a font family with spaces. Also, kitty may list only terminal-usable mono families, so a Font Book family like `Iosevka NF` can exist while kitty accepts `Iosevka Nerd Font Mono`.
- Fix: use kitty's documented font selector syntax, e.g. `font_family family="Iosevka Nerd Font Mono"`, and verify with `kitty --debug-font-fallback` or `kitten choose-fonts`.

---

## Managed nested Git checkouts need explicit parent allowances

- `~/.oh-my-zsh/themes/powerlevel10k` is a separate Git checkout inside the Oh My Zsh checkout. Oh My Zsh does not ignore that path, so its parent reports the valid nested repository as `?? themes/powerlevel10k/`.
- A blanket clean-worktree check therefore rejects a correctly configured machine. Do not weaken the check for arbitrary untracked files: `configure-zsh.sh` explicitly names the one allowed nested path and expected origin, and `lib/git-sync.sh` verifies that nested checkout is clean before updating the parent.
- Keep the tracked parent directory in test fixtures; otherwise Git collapses the status to `?? themes/` and the fixture does not reproduce the real state.

---

## The nvim config is a separate repo (cloned, not symlinked) — keep it pulled

- `~/.config/nvim` is **not** part of this dotfiles repo and is **not** symlinked. `setup-tools.sh` clones it from `petalas/nvim` (a kickstart.nvim fork); `link-dotfiles.sh` is deliberately local-only. Edit and commit nvim config **in that repo**, not under `dot/` — adding it to `dot/.config/nvim/` would duplicate a repo that manages itself.
- **Drift trap:** the clone used to be set up once and never updated, while `upd` kept updating the Neovim binary and plugins. A config left far behind the plugins it configures breaks when a plugin changes its API (this is how a Treesitter breakage happened).
- **Fork synchronization:** `setup-tools.sh` clones `petalas/nvim@custom`; `lib/nvim-sync.sh` then keeps the fork's `master` branch as a clean mirror of `nvim-lua/kickstart.nvim@master` and merges upstream into `custom`. Use ordinary merge commits rather than repeatedly rebasing and force-pushing: every machine can then fast-forward safely. The helper refuses dirty/diverged worktrees, aborts conflicts, smoke-tests clean merges, and pushes only successful merges. For the HTTPS fork remote, it verifies `gh` authentication and injects `gh auth git-credential` only into its network commands; an interactive run starts browser authentication when needed, while unattended runs fail with the exact login command instead of prompting for a GitHub username. Do not use `gh auth setup-git` here: `~/.gitconfig` is symlinked to the tracked `dot/gitconfig`, so that command dirties this repository and records a machine-specific `gh` path. `sync-nvim` explicitly integrates Kickstart. `upd` uses the config-only mode before plugin updates and reports pending upstream changes without attempting a merge.
- GitHub repository identity is host + owner + repository, not transport spelling. Managed-origin checks accept HTTPS, SCP-style SSH, and `ssh://git@github.com` for the same identity while still rejecting another owner/repository. Keep anonymous HTTPS as the no-prerequisite fresh-clone path; preserve existing SSH origins. GitHub account/SSH-key onboarding is a separate human action for writable operations and must not become a prerequisite for public bootstrap or start inside unattended execution.
- **Editor/config compatibility is one managed boundary.** Commit `b6e42f4` fixed a Kickstart API break by installing Neovim nightly and selecting it ahead of distro packages; the package-management refactor in `628fe67` accidentally removed both guarantees and restored Debian's stale `/usr/bin/nvim`. Native package presence is not sufficient because Kickstart master can adopt nightly APIs before apt, pacman, or stable Homebrew. Every platform now uses the official nightly archive at `~/.local/share/nvim-nightly`, verifies the SHA-256 digest published in GitHub's release-asset metadata, and atomically selects `~/.local/bin/nvim`. Keep native Neovim packages out of platform payload actions; legacy registrations remain removal mechanisms only.
- **Do not trust Neovim's process status for command-line Lua errors.** Neovim 0.10 returned exit 0 after `E5113`/`E5108`, causing plugin reconciliation to print “already up to date.” Sync resolves the managed nightly explicitly instead of relying on inherited `PATH`, preflights `vim.pack`/`PackChanged`, and wraps plugin Lua calls so failures execute `:cquit`. A successful direct installer may receive a custody receipt when the selected command path or digest demonstrably changes; an unchanged pre-existing command still must not receive one.
- **Plugin synchronization:** current Kickstart uses Neovim's built-in `vim.pack`, not lazy.nvim. `upd` force-updates managed plugins, waits for asynchronous Treesitter parser updates, then commits and pushes the resulting tracked `nvim-pack-lock.json`. This keeps plugin revisions reproducible across machines.
- **Headless Treesitter repairs must wait for the asynchronous task.** A command such as `nvim --headless '+TSUpdate diff' +qa` can exit after the download starts but before compilation and installation finish, leaving the old parser and errors such as `Invalid node type "special"`. For a scripted repair, wait explicitly: `nvim --headless '+lua require("nvim-treesitter").update({"diff"}):wait(300000)' +qa`.

---

## Numeric sudoers users must escape the leading hash

- A sudoers user ID is written as `#<uid>`, but at the beginning of a sudoers line an unescaped `#` is treated as a comment. `visudo -cf` still reports that file as valid because comments are valid syntax, so syntax validation alone does not catch the missing authorization rule.
- Write the identity as `\#<uid>`, invalidate the authentication timestamp with `sudo -k`, then verify `sudo -n true`. An immediate check can produce a false positive while the temporary sudo timestamp is active.
- Sudoers uses the last matching rule's tag. Name the managed include `zz-dotfiles-<uid>` so it sorts after ordinary per-user and cloud-init files; otherwise a later `PASSWD` rule can silently override `NOPASSWD`.
- macOS names UID 0's primary group `wheel` and has no group named `root`. Linux usually names GID 0 `root`. Use numeric owner and group IDs with `install -o 0 -g 0` when creating a root-owned sudoers file on both platforms.

---

## GitHub CLI needs its official APT repository to follow current releases

- Debian trixie's `gh` package remained at `2.46.0-3` while GitHub published `2.102.0`. `upd` did run upgrades, but APT correctly reported the distro package as its newest candidate. Keep the catalog's native `apt-package gh` ownership and removal mechanism; fix its repository rather than introducing a second binary installer.
- `lib/packages-github-cli.sh` configures only `keyrings/githubcli-archive-keyring.gpg` and `sources.list.d/github-cli.list` under `${DOTFILES_APT_ROOT:-/etc/apt}`. It accepts the official repository's amd64, arm64, armhf, and i386 architectures. Validate the entire keyring against the SHA-256 published in [GitHub's install docs](https://github.com/cli/cli/blob/trunk/docs/install_linux.md), not just the first fingerprint in a multi-key file. Keyring changes require a reviewed checksum update; package releases require no script change.
- Package installation prepares the repository and refreshes metadata when `gh` is requested. Before system upgrades, `update-dotfiles` prepares it for an already installed Debian/Ubuntu `gh` package regardless of saved selection. An absent, deselected CLI is not installed. Failed repository setup appears in the final summary while independent updates continue. macOS retains `brew update` and isolated formula upgrades.
- Verified cached keyrings are reused, changed or missing source files are reconciled, and per-call temporary directories are removed on success and failure. Downloads use the shared helper's optional byte limit of 65536 for this keyring. Older curl may retrieve an oversized unknown-length response before the helper rejects and deletes it; download deadlines still apply.
- The hash-fallback fixture in `tests/test-github-cli.sh` removes system directories from `PATH` to hide `sha256sum`. Supply `env` explicitly alongside the other fixture commands: this repository's `run_as_root` executes `env DEBIAN_FRONTEND=...` even with `DOTFILES_PACKAGE_NO_SUDO=1`. The absolute `/usr/bin/env` in fake-command shebangs does not make the bare `env` command available to that helper.
- `tests/test-script-contracts.sh` mocks curl instead of redefining `download_file`, so size validation and downloaded-script argument checks exercise the real shared helper. This also avoids ShellCheck's ambiguous function-order analysis when a sourced function is redefined later in the test.
- `tests/test-github-cli.sh` checks public package operations, trust failures, partial-write recovery, architecture checks, and Bash/Zsh compatibility without touching host APT files. `tests/test-update-install-plan.sh` checks migration ordering, absence, failure reporting, and the actual macOS branch with fake Homebrew. `tests/test-homebrew.sh` checks that an unrelated failed upgrade cannot hide `gh`.
- Power of Ten rule 3 deviation: Bash/Zsh and external commands allocate at runtime. This setup has fixed local state, one keyring capped at 64 KiB after download, one source line, and one temporary directory per call, with no retained model or package cache. Package-manager waits, installer argument batches, and curl's streaming internals remain existing external boundaries. Tests verify cleanup and byte-limit failures; reassess the bounds if this helper gains additional repositories or retained state.

---

## apt-fast must be configured before its package is installed

- `apt-fast` is not assumed to exist in Debian/Ubuntu's configured repositories. Add its signed Launchpad PPA through a deb822 source and install `apt-fast` with `aria2` in one bootstrap transaction; fall back to Nala or `apt-get` if that setup fails.
- Pipe `apt-fast/maxdownloads`, `apt-fast/dlflag`, and `apt-fast/aptmanager` into `debconf-set-selections` before the non-interactive install. Editing `/etc/apt-fast.conf` afterward does not answer the package's installation prompts.
- Package managers get the full package list first. After bounded retries, `run_resilient_batch` retries each item independently, which is intentionally less clever than recursive splitting and still prevents one unavailable package from blocking unrelated packages.

---

## Mirror selectors should rank mirrors, not replace source definitions

- `netselect-apt` emits a legacy one-suite `sources.list`, even on Debian releases that use deb822 `.sources` files. Installing that output directly duplicates repositories and can discard updates, security suites, components, and third-party sources.
- `lib/packages.sh` uses `netselect-apt` only to discover the fastest Debian archive URI, then rewrites that URI in the existing `.list` and `.sources` files. Security and third-party repositories remain untouched, and original files are backed up under `/etc/apt/.dotfiles-backups/`.
- Mirror ranking is cached because rerating on every idempotent setup is slow and can create needless source drift. Use `DOTFILES_REFRESH_MIRRORS=1` to force a new Debian `netselect-apt` or Arch Reflector/rankmirrors run.
- The package helper is shared with zsh. Keep it compatible with both Bash and Zsh, and avoid readonly zsh parameter names such as `status`.
- Package-manager tests must use local fake executables. Clean-container installs measure the current mirror and network conditions, not deterministic package-management behavior.
- Tests for root setup entry points must inject a fake catalog engine or run a copied fixture. Never invoke `setup-deps.sh` from a test before its execution seam is substituted: it immediately performs live package reconciliation on the host.

---

## Login-shell changes need a fresh terminal, not a reboot

- `chsh` updates the account database immediately, but a child installer cannot rewrite the parent shell or the `SHELL` exported by an already-running desktop login session. Waiting for a reboot only appeared to make the change itself take effect because rebooting created a fresh login environment.
- The catalog adapter must remain non-interactive because it runs in the detached execution phase. After a successful visual run, `easy-install.sh` re-reads the account's verified login shell and launches Ghostty with that Zsh path explicitly as a login shell. This avoids both the stale parent `SHELL` value and ambiguity in GUI-launcher environment propagation while opening the linked `.zshrc` in the configured terminal. Unattended and redirected runs must still terminate without launching a terminal.
- Linux installation runs use standard process-scoped inhibitors rather than changing global desktop settings or simulating input. The logind inhibitor protects against OS idle sleep; GNOME's session inhibitor additionally prevents its independent idle lock. A successful `--list` does not prove acquisition is authorized: WSL2 can run systemd without associating the shell with an active logind seat, causing acquisition to request a missing `pkttyagent` and fail. Quietly probe each exact lock with non-interactive authorization, use only the inhibitors whose probes succeed, and never block setup when these optional facilities are unavailable. Keep the final Ghostty launch in the outer entry-point process so child-scoped inhibitors are released before the terminal starts; otherwise they remain held for the entire terminal session.
- Debian 13's `gnome-session-inhibit` manually recognizes `--app-id`, `--reason`, and `--inhibit` only when each option and value are separate arguments. The GNU-style `--app-id=value` form is treated as the child command and fails with `Failed to execute --app-id=...`. Keep the fake inhibitor's parser strict enough to reject equals-form options; a `--list` probe alone does not exercise invocation grammar.
- A background `nohup` launched as the PTY-owning installer exits can lose a race with terminal teardown before the child starts. Use `setsid -f` for the Linux Ghostty launch when available. The portable fallback must fork a child that ignores `SIGHUP` and signal readiness only after installing that disposition; the parent waits for this handshake before it exits. Keep the PTY regression test polling the launch marker.
- PTY parents must continuously drain the master descriptor while waiting for a child. Linux happened to reap the visual-install test without doing so, while Darwin left the exited child unreaped until the master was read and produced a false ten-second launch hang.

---

## Mosh needs the client locale before `.zshrc` runs remotely

- Symptom: `mosh-server` reports that a client-supplied UTF-8 locale is unavailable, falls back to US-ASCII, and exits even though Mosh is installed on both machines.
- Cause: Mosh starts its server through a non-interactive SSH command, so changing the remote `.zshrc` alone is too late. Any locale forwarded by the client must already be generated on the server.
- Fix: `easy-install.sh` configures the locale before the general dependency phase. The locale setup installs/generates `en_US.UTF-8` and selects it as the system `LANG`; the targeted `./install locale` repair command also bootstraps Debian's `locales` package when necessary. `dot/zshrc` uses the same `LANG` when available, falls back to an installed locale during bootstrap, and clears `LC_ALL`/`LC_CTYPE` overrides so SSH and Mosh forward a valid locale.

---

## Sourced detection helpers must return success explicitly

- Symptom: every `./install NAME` command exits silently on Linux while working on macOS.
- Cause: `install` uses `set -euo pipefail` and sources `source_installers.sh`. `detect_os` both treated the optional `VERSION_CODENAME` field as mandatory and ended with an ArchARM normalization check joined by `&&`; either false status could trigger `set -e` before dispatch.
- Fix: optional `/etc/os-release` fields tolerate absence, and detection helpers explicitly `return 0` after identifying a supported OS. Do not let an optional lookup or final conditional determine a sourced setup file's status.
- Installer modules are not standalone executables. Source them through `installers/source_installers.sh` (or invoke the public `./install NAME` dispatcher) so the explicit platform, download, and package APIs are available. Focused tests must use the loader too; sourcing one installer directly recreates hidden dependencies.
- A helper called as `helper || return` executes in a conditional context where Bash can suppress `errexit` throughout the helper, including a subshell with `set -e`. Do not rely on an intermediate failing command to stop an installer transaction: join required operations with explicit `if ! command` checks (or `&&`) and test a late failure to prove the previous installation is restored.

---

## TPM's CLI uses state from the running tmux server

- Symptom: `bin/install_plugins` prints `unknown variable: TMUX_PLUGIN_MANAGER_PATH`, says TPM is not configured in `tmux.conf`, and aborts even though the linked config contains both `@plugin` declarations and the final TPM `run` line.
- Cause: TPM parses plugin declarations from the config file, but obtains its installation path from the tmux server's global environment. If `easy-install.sh` is run while an older tmux server is alive, that server may never have loaded the newly linked config and therefore lacks the variable.
- Fix: after linking the config and cloning TPM, `link-dotfiles.sh` starts or connects to the tmux server and sources `~/.tmux.conf` before invoking TPM's command-line installer. The second Docker integration pass deliberately removes the variable from a live server to cover this state.
- `tests/test-setup-tools.sh` must not inherit whether the host happens to provide tmux. Its fixture supplies a fake tmux command, linked config, and the TPM executable that a real clone would contain; otherwise the test skips locally when tmux is absent but fails on GitHub runners after entering an incomplete fake checkout.

---

## Yazi's `ya` and `yazi` binaries are a versioned pair

- Symptom: `easy-install.sh` reaches Yazi package restoration after TPM, then aborts with `error: unrecognized subcommand 'pkg'`.
- Cause: Yazi 25.4.8 exposes the legacy `ya pack` interface; `ya pkg` arrived in 25.5.28. The old Rust dependency installer treated the presence of any `yazi-fm` crate as sufficient, so rerunning setup preserved an incompatible `ya`/`yazi` pair after the managed config moved to `ya pkg` and `[mgr]` syntax.
- A later `yazi-build` 26.8.15 regression showed why a successful meta-installer exit is not sufficient. Its crates.io build script cloned the upstream `shipped` tag, which still pointed to 26.5.6; that older nested installer ignored its child Cargo exit status. The outer install therefore succeeded with only a `yazi-build` executable while both `ya` and `yazi` remained missing. In the detached execution session, the nested build-script diagnostics also fell back to Cargo's captured build output and were not visible in the run log.
- Fix: Yazi has its own ordered installer using the latest official GitHub release archive and the SHA-256 digest from GitHub's release metadata. It atomically selects the matching `ya`/`yazi` pair under `~/.local` and verifies equal versions and `ya pkg`.
- Current `[filetype].rules` match paths with `url`, not `name`; use `url = "*"` and `url = "*/"` for the file and directory fallbacks. The latest stable Yazi rejects the old `name` form and falls back to its preset theme.
- `dot/.config/yazi/package.toml` is canonical. Restore it with `ya pkg install`; do not re-add each dependency, which can rewrite the lockfile instead of installing its pinned revisions.
- The Docker profile intentionally skips language toolchains, so `tests/test-yazi.sh` provides the fast deterministic regression seam for legacy migration, release asset/digest validation, multiline version parsing, post-install verification, and lockfile restoration. `tests/test-yazi-config.sh` downloads the latest stable official binary as a scheduled/manual integration check and rejects config syntax that release no longer accepts.

---

## Yazi 26.9.1 probes need a terminal

- The real-release integration check installs packages twice. Yazi 26.9.1 removed `--debug` and requires a terminal even for `--help`. The probe uses `--help`, which loads configuration first, in a bounded PTY session.
