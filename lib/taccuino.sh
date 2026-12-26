# Copyright (C) 2026 Alvise Vitturi
# SPDX-License-Identifier: LGPL-3.0-or-later
#
# The skills of a repository, on the disk. What to take is decided in flake.nix; here it is
# looked at, written, and compared.
#
#   taccuino take  NAME SRC FIELDS OUT     a skill of someone else, looked at, copied in OUT/NAME
#   taccuino write EXTERNAL [LINKS…]       the skills of EXTERNAL, in the repository one is in
#   taccuino check ROOT EXTERNAL [LINKS…]  that ROOT has them as they are, and its own hold
#
# EXTERNAL has a folder for each skill. FIELDS is a JSON list of the fields a skill may have
# beside the plain ones. LINKS are other folders where skills are looked for, each with a link to
# every skill.
#
# The list, .agents/external-skills, has a line for each external skill: its name, and the seal of
# the copy that was written. By the seal a copy that was changed here is told from one that
# flake.lock has moved on from, and nothing is removed that is not that copy.

shopt -s nullglob

skills=.agents/skills
list=.agents/external-skills

die() {
  printf 'taccuino: %s\n' "$@" >&2
  exit 1
}

# The names of the folders in $1, a line each.
names() {
  local at
  for at in "$1"/*/; do basename "$at"; done
}

# Whether $1 is the name of a skill.
named() {
  [[ $1 =~ ^[a-z0-9]+(-[a-z0-9]+)*$ && ${#1} -le 64 ]]
}

# The lines of the list.
lines() {
  [ ! -f "$list" ] || grep -v '^#' "$list" || true
}

# The skills this repository wrote down as external, a line each.
listed() {
  lines | cut -d' ' -f1
}

# The seal the list has of the skill $1, or nothing.
sealed() {
  lines | grep "^$1 " | cut -d' ' -f2- || true
}

# What git keeps of the folder $1, a line each: its files with what they hold, those that can be
# run, its links. Not its folders: an empty one is not kept.
kept() {
  [ -d "$1" ] || return 0
  (cd "$1" &&
    find . -type f -exec sha256sum {} + &&
    find . -type f -perm -u+x -printf 'x  %p\n' &&
    find . -type l -printf '%l  %p\n') | LC_ALL=C sort
}

# The seal of the folder $1: one line that says all that is kept of it. Of no folder, nothing.
seal() {
  [ ! -d "$1" ] || kept "$1" | sha256sum | cut -d' ' -f1
}

# The files that are not the same in the folders $1 and $2, on a line.
changed() {
  LC_ALL=C comm -3 <(kept "$1") <(kept "$2") | awk '{ sub(/^\t?[^ ]*  \.\//, ""); print }' | LC_ALL=C sort -u | paste -sd' '
}

# Whether $1 is one of the others.
among() {
  local name=$1 other
  shift
  for other; do [ "$name" != "$other" ] || return 0; done
  return 1
}

# Where the link to the skill $2 in the folder $1 goes.
target() {
  realpath -ms --relative-to="$1" "$skills/$2"
}

# What does not hold of the skill $2 in the folder $1, a line each: the specification of Agent
# Skills, and no field that $3 does not let; $3 is null for one of ours, that has what it wants.
# A description that is too long is a problem of who wrote it: of ours it is said here, and of
# the others by `take', which goes on.
problems() {
  local file=$1/SKILL.md front
  named "$2" || echo "$2: a skill is named with small letters, numbers and single hyphens, 64 at most"
  if [ ! -f "$file" ]; then
    echo "$2: no SKILL.md"
  elif ! front=$(awk 'NR == 1 { if ($0 != "---") exit 1; next }
                      $0 == "---" { closed = 1; exit }
                      { print }
                      END { if (!closed) exit 1 }' "$file"); then
    echo "$2: SKILL.md does not begin with a frontmatter, between two lines ---"
  elif ! front=$(yq -c . <<<"$front" 2>/dev/null); then
    echo "$2: its frontmatter is no YAML"
  else
    jq -r --arg name "$2" --argjson fields "$3" '
      def plain: ["name", "description", "license", "compatibility", "metadata"];
      def long: "its description is of \(.description | length) characters: 1024 at most";
      if type != "object" then "its frontmatter is no mapping"
      else
        (if .name != $name then "its name is \(.name | tojson): it is that of its folder" else empty end),
        (if (.description | type) != "string" or (.description | test("^\\s*$"))
         then "it has no description"
         elif $fields == null and (.description | length) > 1024 then long
         else empty end),
        (if $fields == null then empty
         else (keys - plain - $fields)[]
           | "it has the field \(.): say it in fields, in flake.nix, if you want it"
         end)
      end | "\($name): \(.)"' <<<"$front"
  fi
}

take() {
  local name=$1 src=$2 fields=$3 out=$4 wrong
  jq -e 'type == "array"' <<<"$fields" >/dev/null || die "$name: fields is a list, of the fields you let it have"
  wrong=$(problems "$src" "$name" "$fields")
  [ -z "$wrong" ] || die "$wrong"
  # A link of someone else can go anywhere.
  wrong=$(find "$src/" -type l)
  [ -z "$wrong" ] || die "$name: it has links, and is not taken: $wrong"
  wrong=$(problems "$src" "$name" null)
  [ -z "$wrong" ] || printf 'taccuino: %s (taken all the same)\n' "$wrong" >&2
  mkdir -p "$out"
  cp -R "$src" "$out/$name"
  chmod -R u+w "$out/$name"
}

write() {
  local external=$1 name dir at is
  local -a new old own all
  shift
  [ -f flake.nix ] || die "there is no flake.nix here: run it where it is"
  mapfile -t new < <(names "$external")
  mapfile -t old < <(listed)
  mapfile -t own < <(names "$skills" | grep -vxF -f <(listed) || true)
  all=("${own[@]}" "${new[@]}")

  # First it is looked at, then written: what is refused leaves everything as it was.
  for name in "${old[@]}"; do
    named "$name" || die "$list: $name is no name of a skill"
    # What is removed is the copy that was written, or the one that is written now: nothing else.
    is=$(seal "$skills/$name")
    [ -z "$is" ] || [ "$is" = "$(sealed "$name")" ] || [ "$is" = "$(seal "$external/$name")" ] ||
      die "$skills/$name is not the copy that was written here: $list says another." \
        "If what changed is not to keep, remove the folder; if it is yours, take its line off $list."
  done
  for name in "${new[@]}"; do
    ! among "$name" "${own[@]}" ||
      die "$skills/$name is yours, and flake.nix takes another of that name: change one"
  done
  for dir; do
    for name in "${all[@]}"; do
      at=$dir/$name
      if [ -L "$at" ]; then
        [ "$(readlink "$at")" = "$(target "$dir" "$name")" ] || die "$at is a link of yours, elsewhere"
      else
        [ ! -e "$at" ] || die "$at is yours: skills are in $skills, and there is a link to them"
      fi
    done
  done

  for name in "${old[@]}"; do rm -rf "${skills:?}/$name"; done
  for name in "${new[@]}"; do
    mkdir -p "$skills"
    cp -R "$external/$name" "$skills/$name"
    chmod -R u+w "$skills/$name"
  done
  if [ ${#new[@]} -gt 0 ]; then
    { echo "# Written by nix run .#skills, from flake.nix and flake.lock: do not edit."
      for name in "${new[@]}"; do echo "$name $(seal "$skills/$name")"; done; } >"$list"
  else
    rm -f "$list"
  fi
  for dir; do
    for at in "$dir"/*; do
      name=$(basename "$at")
      if [ -L "$at" ] && [ "$(readlink "$at")" = "$(target "$dir" "$name")" ] && ! among "$name" "${all[@]}"; then
        rm "$at"
      fi
    done
    for name in "${all[@]}"; do
      mkdir -p "$dir"
      [ -L "$dir/$name" ] || ln -s "$(target "$dir" "$name")" "$dir/$name"
    done
  done
  echo "own: ${own[*]:-none}; external: ${new[*]:-none}. Look at the diff, then git add."
}

# What does not hold in the repository one is in, a line each.
differences() {
  local external=$1 name dir at is was now files
  local -a new old own all
  shift
  mapfile -t new < <(names "$external")
  mapfile -t old < <(listed)
  mapfile -t own < <(names "$skills" | grep -vxF -f <(listed) || true)
  all=("${own[@]}" "${new[@]}")
  for name in "${own[@]}"; do
    problems "$skills/$name" "$name" null
    ! among "$name" "${new[@]}" || echo "$name: it is yours, and flake.nix takes another of that name"
  done
  for name in "${new[@]}"; do
    if among "$name" "${old[@]}"; then
      is=$(seal "$skills/$name") was=$(sealed "$name") now=$(seal "$external/$name")
      if [ -z "$was" ]; then
        echo "$name: $list has no seal of it"
      elif [ "$is" != "$was" ]; then
        # Against the one of flake.lock, if that is the one that was written.
        files=
        [ "$was" != "$now" ] || files=$(changed "$external/$name" "$skills/$name")
        echo "$name: it is not the copy that was written here${files:+: $files}"
      elif [ "$was" != "$now" ]; then
        echo "$name: flake.lock says another one"
      fi
    elif ! among "$name" "${own[@]}"; then
      echo "$name: flake.nix takes it, and it is not here"
    fi
  done
  for name in "${old[@]}"; do
    among "$name" "${new[@]}" || echo "$name: it is here as external, and flake.nix does not take it"
  done
  for dir; do
    for name in "${all[@]}"; do
      at=$dir/$name
      [ -L "$at" ] && [ "$(readlink "$at")" = "$(target "$dir" "$name")" ] || echo "$at: no link to the skill"
    done
    for at in "$dir"/*; do
      name=$(basename "$at")
      among "$name" "${all[@]}" || [ ! -L "$at" ] || [ "$(readlink "$at")" != "$(target "$dir" "$name")" ] ||
        echo "$at: a link to a skill that is not there"
    done
  done
}

check() {
  local wrong
  cd "$1"
  shift
  wrong=$(differences "$@")
  [ -z "$wrong" ] || die "$wrong" "What is not as flake.nix says, nix run .#skills writes: then git add."
}

command=${1:-}
case $command in
take | write | check)
  shift
  "$command" "$@"
  ;;
*) die "take, write or check" ;;
esac
