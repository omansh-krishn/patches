#!/usr/bin/env bash
# Usage: apply_patches.sh <android_root> <patches_dir> [--continue-on-error] [--dry-run]
# patches_dir/<project/path>/*.patch -> android_root/<project/path>, applied via git am, so patches must be generated with `git format-patch`

set -uo pipefail

[[ $# -ge 2 ]] || { echo "usage: $0 <android_root> <patches_dir> [--continue-on-error] [--dry-run]" >&2; exit 1; }
root=$1; patches=$2; shift 2
cont=0 dry=0
for a in "$@"; do case "$a" in
  --continue-on-error) cont=1 ;;
  --dry-run) dry=1 ;;
  *) echo "unknown option: $a" >&2; exit 1 ;;
esac; done

root=$(cd "$root" && pwd) || exit 1
patches=$(cd "$patches" && pwd) || exit 1
tty=0; [[ -t 2 ]] && tty=1
lbl=applying; ((dry)) && lbl="would apply"

status() { ((tty)) && printf '\r\033[K%s: %s' "$lbl" "$1" >&2 || printf '%s: %s\n' "$lbl" "$1" >&2; }
note()   { ((tty)) && printf '\r\033[K%s\n' "$1" >&2 || printf '%s\n' "$1" >&2; }

ok=0 fail=0 skip=0
declare -a failed=() skipped=()

while IFS= read -r dir; do
  rel=${dir#"$patches"/}
  target="$root/$rel"
  if [[ ! -d "$target" ]] || ! git -C "$target" rev-parse --is-inside-work-tree &>/dev/null; then
    skip=$((skip + 1)); skipped+=("$rel")
    note "skipped: $rel (not checked out)"
    continue
  fi
  while IFS= read -r p; do
    name=$(basename "$p")
    status "$rel/$name"
    if ((dry)); then ok=$((ok + 1)); continue; fi
    if out=$(git -C "$target" am "$p" 2>&1); then
      ok=$((ok + 1))
    else
      git -C "$target" am --abort &>/dev/null
      fail=$((fail + 1)); failed+=("$rel/$name:"$'\n'"$out")
      note "failed: $rel/$name"
      ((cont)) || break 2
    fi
  done < <(find "$dir" -maxdepth 1 -name '*.patch' | sort)
done < <(find "$patches" -name '*.patch' -exec dirname {} \; | sort -u)
((tty)) && printf '\r\033[K' >&2

echo "applied=$ok failed=$fail skipped=$skip"
((${#failed[@]}))  && { echo; echo "--- failed ---";  printf '%s\n\n' "${failed[@]}"; }
((${#skipped[@]})) && { echo "--- skipped ---"; printf '%s\n' "${skipped[@]}"; }
((fail)) && exit 1
exit 0
