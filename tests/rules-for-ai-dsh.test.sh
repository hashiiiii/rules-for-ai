#!/bin/sh
set -eu

REPO=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
# shellcheck source=tests/rules-for-ai-test-lib.sh
. "$REPO/tests/rules-for-ai-test-lib.sh"

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
TMPDIR=$scratch
export TMPDIR
src=$(new_source_repo)
test_agents_home=''

run() {
    HOME="$test_home" CODEX_HOME="$test_home/.codex" DSH_AGENTS_HOME="$test_agents_home" \
        sh "$src/rules-for-ai.sh" "$@" > /dev/null
}

# Either user install can go first, and removing one must keep the other's skills.
for first in codex dsh; do
    case "$first" in codex) second=dsh ;; dsh) second=codex ;; esac
    test_home="$scratch/$first home"
    agents="$test_home/.agents"
    mkdir -p "$agents/skills/team-skill"
    printf '# Team skill\n' > "$agents/skills/team-skill/SKILL.md"
    run install "$first" user
    run install "$second" user
    cmp "$src/AGENTS.md" "$agents/AGENTS.md"
    cmp "$src/AGENTS.md" "$test_home/.codex/AGENTS.md"
    printf '# Updated rules\n' > "$src/AGENTS.md"
    printf '# Updated skill\n' > "$src/skills/hashiiiii-git/SKILL.md"
    run install dsh user
    cmp "$src/AGENTS.md" "$agents/AGENTS.md"
    cmp "$src/skills/hashiiiii-git/SKILL.md" "$agents/skills/hashiiiii-git/SKILL.md"
    run uninstall "$first" user
    test -f "$agents/skills/hashiiiii-git/SKILL.md"
    run uninstall "$second" user
    test ! -e "$agents/AGENTS.md"
    test ! -e "$test_home/.codex/AGENTS.md"
    test ! -e "$agents/skills/hashiiiii-git"
    test -f "$agents/skills/team-skill/SKILL.md"
done

# Existing dotfiles links must keep pointing to their original checkout.
test_home="$scratch/linked home"
test_agents_home="$test_home/agent configuration"
mkdir -p "$test_agents_home/skills"
ln -s "$src/AGENTS.md" "$test_agents_home/AGENTS.md"
ln -s "$src/skills/hashiiiii-git" "$test_agents_home/skills/hashiiiii-git"
run install dsh user
cmp "$src/skills/hashiiiii-locale/SKILL.md" "$test_agents_home/skills/hashiiiii-locale/SKILL.md"
run uninstall dsh user
test -L "$test_agents_home/AGENTS.md"
test -L "$test_agents_home/skills/hashiiiii-git"
test ! -e "$test_agents_home/skills/hashiiiii-locale"

# Local setup must exclude the same files that a project setup exposes to Git.
for scope in project local; do
    target=$(new_target_repo)
    run install dsh "$scope" "$target"
    cmp "$src/AGENTS.md" "$target/AGENTS.md"
    cmp "$src/skills/hashiiiii-git/SKILL.md" "$target/.agents/skills/hashiiiii-git/SKILL.md"
    if [ "$scope" = local ]; then
        test -z "$(git -C "$target" status --short)"
    else
        test -n "$(git -C "$target" status --short)"
    fi
    run uninstall dsh "$scope" "$target"
    test ! -e "$target/AGENTS.md"
    test ! -e "$target/.agents"
    test -z "$(git -C "$target" status --short)"
done

help=$(sh "$src/rules-for-ai.sh" --help)
assert_contains "$help" '<claude|codex|cursor|dsh> <user|project|local> [target-dir]' 'DSH uses the existing installer interface'
if run install shared user 2> /dev/null; then
    printf 'FAIL: shared is still accepted as a platform\n' >&2
    exit 1
fi
test "$failures" -eq 0
printf 'PASS: DSH uses the native rule and skill paths at every scope\n'
