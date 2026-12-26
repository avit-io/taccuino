# Copyright (C) 2026 Alvise Vitturi
# SPDX-License-Identifier: LGPL-3.0-or-later
#
# The laws of docs/design.org, each a function of its name, on repositories made here.
#   bash test/laws.sh TACCUINO [LAW]     TACCUINO: the program, or a script that runs it
#
# Each law runs in a bash of its own, that stops at the first thing that does not hold: inside
# the condition of an if, bash would go on. For the same reason a line says one thing, and not
# two with && between them.

set -euo pipefail

laws=(written-is-checked writing-again-changes-nothing own-is-never-touched not-taken-goes-away
  same-name-is-refused every-change-is-seen changed-copy-is-not-written-over red-says-why
  list-of-before-gets-its-seals what-git-does-not-keep-does-not-count own-is-named-as-a-skill
  external-gives-itself-no-leave what-is-no-skill-is-not-taken too-long-is-said-and-taken)

taccuino=$1
if [ $# -eq 1 ]; then
  red=0
  for law in "${laws[@]}"; do
    if said=$(bash "$0" "$taccuino" "$law" 2>&1); then echo "green $law"; else
      printf 'RED   %s\n%s\n' "$law" "$said"
      red=1
    fi
  done
  exit $red
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

skill() { # FOLDER NAME [FIELD…]
  local folder=$1/$2 name=$2
  shift 2
  mkdir -p "$folder/scripts"
  { printf -- '---\nname: %s\ndescription: "What %s does: when to use it."\n' "$name" "$name"
    [ $# -eq 0 ] || printf '%s\n' "$@"
    printf -- '---\nDo it.\n'; } >"$folder/SKILL.md"
  printf '#!/bin/sh\necho %s\n' "$name" >"$folder/scripts/do"
  chmod +x "$folder/scripts/do"
}
write() { (cd "$1" && shift && "$taccuino" write "$@" .claude/skills); }
check() { "$taccuino" check "$1" "$2" .claude/skills; }
picture() { (cd "$1" && find . -printf '%P %y %l %m\n' | sort && find . -type f -exec sha256sum {} + | sort); }
no() { if "$@" >"$work/said" 2>&1; then return 1; fi; }
says() { grep -qF "$1" "$work/said"; }

# A repository with a skill of its own, and two to take.
begin() {
  rm -rf "$work/repo" "$work/ext"
  mkdir -p "$work/repo" "$work/ext"
  echo '{ }' >"$work/repo/flake.nix"
  skill "$work/repo/.agents/skills" mine
  skill "$work/ext" one
  skill "$work/ext" two
}

written-is-checked() {
  begin
  no check "$work/repo" "$work/ext"
  says "one: flake.nix takes it, and it is not here"
  write "$work/repo" "$work/ext"
  check "$work/repo" "$work/ext"
  [ "$(cd "$work/repo/.claude/skills" && ls)" = "$(printf 'mine\none\ntwo')" ]
  [ -f "$work/repo/.claude/skills/one/SKILL.md" ]
  [ -x "$work/repo/.agents/skills/one/scripts/do" ]
}

writing-again-changes-nothing() {
  begin
  write "$work/repo" "$work/ext"
  picture "$work/repo" >"$work/a"
  write "$work/repo" "$work/ext"
  picture "$work/repo" | cmp - "$work/a"
}

own-is-never-touched() {
  begin
  picture "$work/repo/.agents/skills/mine" >"$work/a"
  write "$work/repo" "$work/ext"
  mkdir "$work/none"
  write "$work/repo" "$work/none"
  picture "$work/repo/.agents/skills/mine" | cmp - "$work/a"
  rmdir "$work/none"
  # Nor when the list names it, by a line that was not written here.
  local line
  for line in mine "mine $(printf '0%.0s' {1..64})"; do
    begin
    write "$work/repo" "$work/ext"
    echo "$line" >>"$work/repo/.agents/external-skills"
    picture "$work/repo" >"$work/a"
    no write "$work/repo" "$work/ext"
    says ".agents/skills/mine is not the copy that was written here"
    picture "$work/repo" | cmp - "$work/a"
  done
}

not-taken-goes-away() {
  begin
  write "$work/repo" "$work/ext"
  rm -r "$work/ext/two"
  no check "$work/repo" "$work/ext"
  says "two: it is here as external, and flake.nix does not take it"
  write "$work/repo" "$work/ext"
  check "$work/repo" "$work/ext"
  [ ! -e "$work/repo/.agents/skills/two" ]
  [ ! -L "$work/repo/.claude/skills/two" ]
}

same-name-is-refused() {
  local where
  for where in own link folder; do
    begin
    case $where in
    own) skill "$work/repo/.agents/skills" one ;;
    link)
      mkdir -p "$work/repo/.claude/skills"
      ln -s /elsewhere "$work/repo/.claude/skills/one"
      ;;
    folder) skill "$work/repo/.claude/skills" one ;;
    esac
    picture "$work/repo" >"$work/a"
    no write "$work/repo" "$work/ext"
    picture "$work/repo" | cmp - "$work/a"
    no check "$work/repo" "$work/ext"
  done
}

every-change-is-seen() {
  local change long
  long=$(printf 'a%.0s' {1..1025})
  for change in 'echo x >>.agents/skills/one/SKILL.md' 'touch .agents/skills/one/more' \
    'rm .agents/skills/one/scripts/do' 'chmod -x .agents/skills/one/scripts/do' \
    'rm .claude/skills/one' 'rm .claude/skills/mine' 'rm -r .agents/skills/one' \
    'rm .agents/external-skills' 'echo three >>.agents/external-skills' \
    'ln -s /etc/passwd .agents/skills/one/data' 'sed -i /^one\ /s/.\$/-/ .agents/external-skills' \
    'rm -r .agents/skills/mine' 'sed -i s/^name:.*/name:\ other/ .agents/skills/mine/SKILL.md' \
    "sed -i s/^description:.*/description:\ $long/ .agents/skills/mine/SKILL.md"; do
    begin
    write "$work/repo" "$work/ext"
    check "$work/repo" "$work/ext"
    (cd "$work/repo" && eval "$change")
    echo "change: ${change:0:90}"
    no check "$work/repo" "$work/ext"
  done
}

# A copy with something of yours in it is not lost: neither when it is taken again, nor when it
# is no longer taken. Without the folder there is nothing to lose.
changed-copy-is-not-written-over() {
  local taken
  for taken in still no-more; do
    begin
    write "$work/repo" "$work/ext"
    echo "a note of mine" >>"$work/repo/.agents/skills/two/SKILL.md"
    [ $taken = still ] || rm -r "$work/ext/two"
    picture "$work/repo" >"$work/a"
    no write "$work/repo" "$work/ext"
    says ".agents/skills/two is not the copy that was written here"
    picture "$work/repo" | cmp - "$work/a"
    rm -r "$work/repo/.agents/skills/two"
    write "$work/repo" "$work/ext"
    check "$work/repo" "$work/ext"
  done
}

# The two reds of a copy are told apart, and the one of here names its files.
red-says-why() {
  begin
  write "$work/repo" "$work/ext"
  echo "of its source" >>"$work/ext/one/SKILL.md"
  no check "$work/repo" "$work/ext"
  says "one: flake.lock says another one"
  no says "written here"
  write "$work/repo" "$work/ext"
  check "$work/repo" "$work/ext"
  echo "of mine" >>"$work/repo/.agents/skills/one/SKILL.md"
  rm "$work/repo/.agents/skills/two/scripts/do"
  no check "$work/repo" "$work/ext"
  says "one: it is not the copy that was written here: SKILL.md"
  says "two: it is not the copy that was written here: scripts/do"
  no says "flake.lock says another one"
}

# A list of before has names and no seals: its copies are taken over, if they are those.
list-of-before-gets-its-seals() {
  begin
  write "$work/repo" "$work/ext"
  printf 'one\ntwo\n' >"$work/repo/.agents/external-skills"
  no check "$work/repo" "$work/ext"
  says "one: .agents/external-skills has no seal of it"
  write "$work/repo" "$work/ext"
  check "$work/repo" "$work/ext"
  grep -qE '^one [0-9a-f]{64}$' "$work/repo/.agents/external-skills"
}

# An empty folder is not in git: who clones does not have it, and the copy is the same.
what-git-does-not-keep-does-not-count() {
  begin
  mkdir "$work/ext/one/assets"
  write "$work/repo" "$work/ext"
  check "$work/repo" "$work/ext"
  rmdir "$work/repo/.agents/skills/one/assets"
  check "$work/repo" "$work/ext"
}

own-is-named-as-a-skill() {
  local name
  for name in My_Skill two--hyphens -first last- "$(printf 'a%.0s' {1..65})"; do
    begin
    skill "$work/repo/.agents/skills" "$name"
    write "$work/repo" "$work/ext"
    echo "name: ${name:0:20}"
    no check "$work/repo" "$work/ext"
    says "small letters, numbers and single hyphens, 64 at most"
  done
}

external-gives-itself-no-leave() {
  rm -rf "$work/src" "$work/out"
  skill "$work/src" plain 'license: MIT' 'metadata: {author: someone}'
  skill "$work/src" sly 'allowed-tools: Bash(rm:*)'
  "$taccuino" take plain "$work/src/plain" '[]' "$work/out"
  no "$taccuino" take sly "$work/src/sly" '[]' "$work/out"
  says "allowed-tools"
  [ ! -e "$work/out/sly" ]
  "$taccuino" take sly "$work/src/sly" '["allowed-tools"]' "$work/out"
  # Nor is there a way to let them all, without naming them.
  rm -r "$work/out/sly"
  no "$taccuino" take sly "$work/src/sly" null "$work/out"
  says "fields is a list"
  [ ! -e "$work/out/sly" ]
}

too-long-is-said-and-taken() {
  rm -rf "$work/src" "$work/out"
  skill "$work/src" one
  sed -i "s/^description:.*/description: $(printf 'a%.0s' {1..1025})/" "$work/src/one/SKILL.md"
  "$taccuino" take one "$work/src/one" '[]' "$work/out" 2>"$work/said"
  says "1024 at most"
  [ -f "$work/out/one/SKILL.md" ]
}

what-is-no-skill-is-not-taken() {
  local kind
  for kind in empty front yaml name description blank link; do
    rm -rf "$work/src" "$work/out"
    skill "$work/src" one
    local file=$work/src/one/SKILL.md
    case $kind in
    empty) rm "$file" ;;
    front) echo 'Do it.' >"$file" ;;
    yaml) printf -- '---\nname: one\ndescription: when: this\n---\n' >"$file" ;;
    name) sed -i 's/^name:.*/name: two/' "$file" ;;
    description) sed -i '/^description:/d' "$file" ;;
    blank) sed -i 's/^description:.*/description: "  "/' "$file" ;;
    link) ln -s /etc/passwd "$work/src/one/data" ;;
    esac
    echo "kind: $kind"
    no "$taccuino" take one "$work/src/one" '[]' "$work/out"
    says "one: "
    [ ! -e "$work/out/one" ]
  done
}

"$2"
