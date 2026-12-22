#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

repo_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
fixture=$(mktemp -d /tmp/dotfiles-install-catalog.XXXXXX)
trap 'rm -rf "$fixture"' EXIT

for os in macos ubuntu debian arch; do
    "$repo_dir/lib/install-plan" prepare --mode full --os "$os" \
        --output "$fixture/$os.plan" >"$fixture/$os.out"
    [[ "$(grep -c $'^group\t' "$fixture/$os.plan")" == 17 ]]
    for required in foundation.bootstrap foundation.git foundation.locale languages.bun languages.node languages.rust; do
        grep -Fq $'app\t'"$required"$'\ton\trequired\t' "$fixture/$os.plan"
    done
    grep -Fxq $'group\tai-skills\ton\t135\tAI skills\tavailable' "$fixture/$os.plan"
    grep -Fxq $'app\tai-skills.unslop\ton\toptional\tai-skills\tAI skill: unslop' "$fixture/$os.plan"
    grep -Fxq $'dependency\tai-skills.unslop\tlanguages.node' "$fixture/$os.plan"
    grep -Fxq $'action\tai-skills.unslop\tai-skill\thttps://github.com/petalas/skills.git\tunslop' "$fixture/$os.plan"
    [[ "$(grep -c $'^action\tai-skills\..*\tai-skill\thttps://github.com/petalas/skills.git\t' "$fixture/$os.plan")" == 65 ]]
    grep -Fxq $'action\tai-skills.avoid-ai-writing\tai-skill\thttps://github.com/conorbronsdon/avoid-ai-writing.git\tavoid-ai-writing' "$fixture/$os.plan"
    for skill in gpt-image-2-5 power-of-ten principle-attack-the-premise principle-test-behavior-not-implementation \
        principle-explain-the-number benchmark-checklist correct ketchup sharpen in-your-own-words knowledge-audit knowledge-migrate-all \
        no-prose reframe; do
        grep -Fxq $'action\tai-skills.'"$skill"$'\tai-skill\thttps://github.com/petalas/skills.git\t'"$skill" "$fixture/$os.plan"
    done
    [[ "$(grep -c $'^action\tai-skills\..*\tai-skill\thttps://github.com/mattpocock/skills.git\t' "$fixture/$os.plan")" == 27 ]]
    for skill in grill-me setup-matt-pocock-skills tdd wayfinder writing-for-agents; do
        grep -Fxq $'action\tai-skills.'"$skill"$'\tai-skill\thttps://github.com/mattpocock/skills.git\t'"$skill" "$fixture/$os.plan"
    done
    if grep -Eq $'^action\tai-skills\..*\tai-skill\thttps://github.com/(agentspace-so/agent-skills|cursor/plugins)\.git\t' "$fixture/$os.plan"; then
        echo "The AI skill plan contains a retired source on $os." >&2
        exit 1
    fi
    grep -Fxq $'action\tlanguages.node\tinstaller\tnode\t' "$fixture/$os.plan"
    grep -Fxq $'action\tlanguages.rust\tinstaller\trust\t' "$fixture/$os.plan"
    grep -Fxq $'app\tai.pi\ton\toptional\tai\tPi' "$fixture/$os.plan"
    "$repo_dir/lib/install-plan" prepare --mode defaults --os "$os" \
        --output "$fixture/$os.defaults.plan" >/dev/null
    grep -Fxq $'app\tai.pi\ton\toptional\tai\tPi' "$fixture/$os.defaults.plan"
    if grep -Fq $'\tai.omp\t' "$fixture/$os.plan" "$fixture/$os.defaults.plan"; then
        echo "Retired OMP application is still in the plan on $os." >&2
        exit 1
    fi
    for sdkman_candidate in java gradle kotlin maven; do
        grep -Fxq $'action\tlanguages.'"$sdkman_candidate"$'\tinstaller\t'"$sdkman_candidate"$'\t' "$fixture/$os.plan"
    done
    if grep -Eq $'^action\tlanguages\.(node|rust|java|gradle|kotlin|maven)\t(apt-package|pacman-package|brew-formula)\t' "$fixture/$os.plan"; then
        echo "Native package unexpectedly owns a managed toolchain on $os." >&2
        exit 1
    fi
done

# A saved OMP selection cannot reinstall the retired application.
printf 'format=1\napp.ai.omp=on\n' >"$fixture/omp-selection"
"$repo_dir/lib/install-plan" prepare --mode record --record "$fixture/omp-selection" \
    --os macos --output "$fixture/omp.plan" >"$fixture/omp.out"
grep -Fxq 'Warning: ignoring stale application ai.omp' "$fixture/omp.out"
grep -Fxq $'app\tai.pi\ton\toptional\tai\tPi' "$fixture/omp.plan"
if grep -Fq $'\tai.omp\t' "$fixture/omp.plan"; then
    echo "A saved selection restored retired OMP." >&2
    exit 1
fi
"$repo_dir/install" list >"$fixture/installers.out"
grep -Fxq '    ai_skills' "$fixture/installers.out"
if grep -Fxq '    omp' "$fixture/installers.out"; then
    echo "Retired OMP installer is still listed." >&2
    exit 1
fi

for os in macos ubuntu debian; do
    grep -Fxq "$os"$'\tcli.yazi\tpath\t~/.local/bin/ya' "$repo_dir/catalog/removals.tsv"
    grep -Fxq "$os"$'\tcli.yazi\tpath\t~/.local/bin/yazi' "$repo_dir/catalog/removals.tsv"
    grep -Fxq "$os"$'\tcli.yazi\tpayload-tree\t~/.local/share/yazi-release' "$repo_dir/catalog/removals.tsv"
done
for os in macos ubuntu debian arch; do
    for sdkman_candidate in java gradle kotlin maven; do
        grep -Fxq "$os"$'\tlanguages.'"$sdkman_candidate"$'\tpayload-tree\t~/.sdkman/candidates/'"$sdkman_candidate" \
            "$repo_dir/catalog/removals.tsv"
    done
done
for os in ubuntu debian; do
    grep -Fxq "$os"$'\tlanguages.uv\tpath\t~/.local/bin/uv' "$repo_dir/catalog/removals.tsv"
    grep -Fxq "$os"$'\tlanguages.uv\tpath\t~/.local/bin/uvx' "$repo_dir/catalog/removals.tsv"
    grep -Fxq "$os"$'\teditors.zed\tpath\t~/.local/bin/zed' "$repo_dir/catalog/removals.tsv"
    grep -Fxq "$os"$'\teditors.zed\tpayload-tree\t~/.local/zed.app' "$repo_dir/catalog/removals.tsv"
done
if grep -Fq $'cli.yazi\tcargo-package\tyazi-build' "$repo_dir/catalog/removals.tsv"; then
    echo "The obsolete yazi-build meta-package still owns Yazi cleanup." >&2
    exit 1
fi

# Frozen pre-migration inventories independently protect package ownership.
awk -F '\t' '$4 == "apt-package" {print $5}' "$repo_dir/catalog/platforms/debian.tsv" |
    sort -u >"$fixture/debian-packages"
cmp -s "$repo_dir/tests/fixtures/catalog/debian-packages" "$fixture/debian-packages"
awk -F '\t' '$4 == "pacman-package" {print $5}' "$repo_dir/catalog/platforms/arch.tsv" |
    sort -u >"$fixture/arch-packages"
cmp -s "$repo_dir/tests/fixtures/catalog/arch-packages" "$fixture/arch-packages"
"$repo_dir/tools/generate-brewfile" |
    awk '/^(brew|cask|tap) / {print}' | sort >"$fixture/macos-brew.entries"
cmp -s "$repo_dir/tests/fixtures/catalog/macos-brew.entries" "$fixture/macos-brew.entries"
for os in macos debian arch; do
    awk -F '\t' '$4 == "installer" || $4 == "npm-package" || $4 == "cargo-package" {print}' \
        "$repo_dir/catalog/platforms/$os.tsv" | sort >"$fixture/$os-addon-actions"
    cmp -s "$repo_dir/tests/fixtures/catalog/$os-addon-actions" "$fixture/$os-addon-actions"
done

# Representative declarations protect each adapter ownership surface.
grep -Fxq $'action\tterminal.zsh\tprovided\tzsh\t' "$fixture/macos.plan"
grep -Fxq $'action\tcli.ripgrep\tcargo-package\tripgrep\tmissing-only' "$fixture/macos.plan"
grep -Fxq $'action\tgaming.steam\tbrew-cask\tsteam\t' "$fixture/macos.plan"
grep -Fxq $'action\tcontainers.utm\tbrew-cask\tutm\t' "$fixture/macos.plan"
grep -Fxq $'macos\tcontainers.utm\tbrew-cask\tutm' "$repo_dir/catalog/removals.tsv"
for os in ubuntu debian arch; do
    if grep -Fq $'app\tcontainers.utm\t' "$fixture/$os.plan"; then
        echo "UTM unexpectedly available on $os." >&2
        exit 1
    fi
done
grep -Fxq $'action\tcad.bambu-studio\tbrew-cask\tbambu-studio\t' "$fixture/macos.plan"
grep -Fxq $'action\tai.claude-code\tbrew-cask\tclaude-code@latest\t' "$fixture/macos.plan"
grep -Fxq $'macos\tai.claude-code\tbrew-cask\tclaude-code@latest' "$repo_dir/catalog/removals.tsv"
# The OpenCode desktop app is separate from the CLI on every platform.
grep -Fxq $'action\tai.opencode-desktop\tbrew-cask\topencode-desktop\t' "$fixture/macos.plan"
grep -Fxq $'action\tai.opencode-desktop\tpacman-package\topencode-desktop\t' "$fixture/arch.plan"
for os in ubuntu debian; do
    grep -Fxq $'action\tai.opencode-desktop\tinstaller\topencode_desktop\t' "$fixture/$os.plan"
    grep -Fxq "$os"$'\tai.opencode-desktop\tapt-package\topencode' "$repo_dir/catalog/removals.tsv"
done
for os in macos ubuntu debian arch; do
    grep -Fxq $'app\tai.opencode\ton\toptional\tai\tOpenCode' "$fixture/$os.plan"
    grep -Fxq $'app\tai.opencode-desktop\ton\toptional\tai\tOpenCode (desktop app)' "$fixture/$os.plan"
done
grep -Fxq $'action\tmobile.maestro\tbrew-formula\tmobile-dev-inc/tap/maestro\ttrusted=true' "$fixture/macos.plan"
grep -Fxq $'dependency\tmobile.maestro\tmobile.java17' "$fixture/macos.plan"
grep -Fxq $'action\tfoundation.locale\tapt-package\tlocales\t' "$fixture/debian.plan"
grep -Fxq $'action\tcli.fd\tcommand-alias\tfd:fdfind\t' "$fixture/debian.plan"
grep -Fxq $'action\tcli.bat\tcommand-alias\tbat:batcat\t' "$fixture/debian.plan"
for declaration in \
    $'cli.bind\tapt-package\tbind9-dnsutils' \
    $'cli.fastfetch\tapt-package\tfastfetch' \
    $'cli.mtr\tapt-package\tmtr-tiny' \
    $'cli.sevenzip\tapt-package\t7zip' \
    $'cli.watch\tapt-package\tprocps' \
    $'development.glab\tapt-package\tglab' \
    $'development.git-delta\tapt-package\tgit-delta' \
    $'development.hyperfine\tapt-package\thyperfine' \
    $'languages.elixir\tapt-package\telixir' \
    $'languages.luarocks\tapt-package\tluarocks' \
    $'productivity.syncthing\tapt-package\tsyncthing' \
    $'media.poppler\tapt-package\tpoppler-utils' \
    $'media.yt-dlp\tapt-package\tyt-dlp' \
    $'creative.gimp\tapt-package\tgimp' \
    $'creative.qbittorrent\tapt-package\tqbittorrent' \
    $'creative.vlc\tapt-package\tvlc' \
    $'cad.openscad\tapt-package\topenscad'; do
    grep -Fxq $'action\t'"$declaration"$'\t' "$fixture/debian.plan"
done
grep -Fxq $'action\tcli.bottom\tcargo-package\tbottom\tmissing-only' "$fixture/debian.plan"
grep -Fxq $'action\tcli.dust\tcargo-package\tdu-dust\tmissing-only' "$fixture/debian.plan"
grep -Fxq $'dependency\tcli.bottom\tlanguages.rust' "$fixture/debian.plan"
grep -Fxq $'dependency\tcli.dust\tlanguages.rust' "$fixture/debian.plan"
grep -Fxq $'action\teditors.code\tinstaller\tcode\t' "$fixture/ubuntu.plan"
for os in ubuntu debian; do
    grep -Fxq $'action\tlanguages.uv\tinstaller\tuv\t' "$fixture/$os.plan"
    grep -Fxq $'dependency\tlanguages.uv\tlanguages.python' "$fixture/$os.plan"
    grep -Fxq $'action\teditors.zed\tinstaller\tzed\t' "$fixture/$os.plan"
done
for os in macos ubuntu debian arch; do
    grep -Fxq $'action\teditors.neovim\tinstaller\tneovim\t' "$fixture/$os.plan"
    if grep -Eq $'^action\teditors\.neovim\t(apt-package|pacman-package|brew-formula)\t' "$fixture/$os.plan"; then
        echo "Native package unexpectedly owns Neovim on $os." >&2
        exit 1
    fi
done
grep -Fxq $'action\tcontainers.docker\tpacman-package\tdocker\t' "$fixture/arch.plan"
grep -Fxq $'group\tgaming\ton\t160\tGaming & streaming\tunavailable' "$fixture/linux.plan" 2>/dev/null || \
    grep -Fxq $'group\tgaming\ton\t160\tGaming & streaming\tunavailable' "$fixture/debian.plan"

# The compatibility Brewfile is generated deterministically from the catalog.
"$repo_dir/tools/generate-brewfile" >"$fixture/Brewfile"
cmp -s "$fixture/Brewfile" "$repo_dir/Brewfile" || {
    echo "Generated Brewfile drifted" >&2
    diff -u "$repo_dir/Brewfile" "$fixture/Brewfile" >&2 || true
    exit 1
}
grep -Fxq 'brew "wix-incubator/brew/applesimutils", trusted: true' "$fixture/Brewfile"
grep -Fxq 'cask "claude-code@latest"' "$fixture/Brewfile"

printf 'Installation catalog parity tests passed.\n'
