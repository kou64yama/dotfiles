#!/usr/bin/env bash

set -eo pipefail

trap 'if [[ -n "$sandbox" ]]; then rm -rf "$sandbox"; fi' EXIT

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
sandbox=$(mktemp -d)
interactive=no
status=no
show_diff=no

file_mode() {
  if stat -L -f '%Lp' "$1" >/dev/null 2>&1; then
    stat -L -f '%Lp' "$1"
  else
    stat -L -c '%a' "$1"
  fi
}

while (($#)); do
  case $1 in
  -i) interactive=yes ;;
  --status) status=yes ;;
  --diff) show_diff=yes ;;
  *)
    echo "Usage: $0 [-i] | --status [--diff]" >&2
    exit 1
    ;;
  esac
  shift
done
if [[ ( "$status" = yes && "$interactive" = yes ) || ( "$show_diff" = yes && "$status" = no ) ]]; then
  echo "Usage: $0 [-i] | --status [--diff]" >&2
  exit 1
fi

if [[ "$status" = yes ]]; then
  if [[ ! -f "$HOME/.local/var/dotfiles.tgz" ]]; then
    echo "Not installed: no snapshot found."
    exit 0
  fi
  mkdir -p "$sandbox/a"
  tar -xpf "$HOME/.local/var/dotfiles.tgz" -C "$sandbox/a"
  (cd "$sandbox/a" && find . -type f -print) >"$sandbox/files"
  changed=no
  while IFS= read -r path; do
    path=${path#./}
    target="$HOME/$path"
    if [[ ! -e "$target" && ! -L "$target" ]]; then
      echo "Deleted: $path"
      target=/dev/null
    elif [[ ! -f "$target" ]]; then
      echo "Error: Not a regular file: $path" >&2
      exit 1
    else
      result=0
      diff -q "$sandbox/a/$path" "$target" >/dev/null || result=$?
      if [[ $result -eq 1 ]]; then
        echo "Modified: $path"
      elif [[ $result -ne 0 ]]; then
        exit "$result"
      fi
      old_mode=$(file_mode "$sandbox/a/$path")
      current_mode=$(file_mode "$target")
      if [[ "$old_mode" != "$current_mode" ]]; then
        echo "Permissions: $path ($old_mode -> $current_mode)"
        changed=yes
      fi
      if [[ $result -eq 0 ]]; then continue; fi
    fi
    changed=yes
    if [[ "$show_diff" = yes ]]; then
      result=0
      diff -u "$sandbox/a/$path" "$target" || result=$?
      if [[ $result -gt 1 ]]; then exit "$result"; fi
    fi
  done <"$sandbox/files"
  if [[ "$changed" = no ]]; then echo "No local changes."; fi
  exit 0
fi

while read -r line; do
  if [[ "$line" =~ ^# ]] || [[ "$line" =~ ^[\ \t]*$ ]]; then
    continue
  fi

  manifest+=("$line")
done <"$script_dir/manifest.txt"

mkdir -p "$sandbox/a"
if [[ -f "$HOME/.local/var/dotfiles.tgz" ]]; then
  tar -xpf "$HOME/.local/var/dotfiles.tgz" -C "$sandbox/a"
fi

mkdir -p "$sandbox/b"
for file in "${manifest[@]}"; do
  IFS=' ' read -r mode path src <<<"$file"
  dir=$(dirname "$path")
  if [[ ! -d "$sandbox/b/$dir" ]]; then
    mkdir -p "$sandbox/b/$dir"
  fi
  cp "$script_dir/$src" "$sandbox/b/$path"
  chmod "$mode" "$sandbox/b/$path"
done

mode_changes=()
for file in "${manifest[@]}"; do
  IFS=' ' read -r mode path src <<<"$file"
  new_mode=$(file_mode "$sandbox/b/$path")
  if [[ ! -f "$sandbox/a/$path" ]]; then
    mode_changes+=("$file")
    echo "Permissions: $path (new -> $new_mode)" >>"$sandbox/modes"
  else
    old_mode=$(file_mode "$sandbox/a/$path")
    if [[ "$old_mode" != "$new_mode" ]]; then
      mode_changes+=("$file")
      echo "Permissions: $path ($old_mode -> $new_mode)" >>"$sandbox/modes"
    fi
  fi
done

content_changes=yes
if (cd "$sandbox" && diff -uNr a b >"$sandbox/patch.diff"); then
  content_changes=no
fi
if [[ "$content_changes" = no && ${#mode_changes[@]} -eq 0 ]]; then
  echo "No diff found." >&2
  exit 0
fi

if [[ "$interactive" = yes ]]; then
  cat "$sandbox/patch.diff" >&2
  if [[ -f "$sandbox/modes" ]]; then cat "$sandbox/modes" >&2; fi
  echo >&2
  echo -n "Apply? (y/N): " >&2
  read -r REPLY
  echo >&2

  if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
    echo "Aborted." >&2
    exit 1
  fi
fi

if [[ "$content_changes" = yes ]]; then (
  cd "$HOME"
  if ! patch --dry-run -E -p1 --forward --batch <"$sandbox/patch.diff" >"$sandbox/patch-dry-run.log" 2>&1; then
    echo "Error: Conflicts detected! Cannot apply dotfiles patch cleanly." >&2
    cat "$sandbox/patch-dry-run.log" >&2
    echo "Please resolve the conflicts manually by checking the diff:" >&2
    cat "$sandbox/patch.diff" >&2
    exit 1
  fi
); fi

for file in "${mode_changes[@]}"; do
  IFS=' ' read -r mode path src <<<"$file"
  if [[ -f "$sandbox/a/$path" && ! -f "$HOME/$path" ]]; then
    echo "Error: Permission target is missing or not a regular file: $path" >&2
    exit 1
  fi
done

if [[ "$content_changes" = yes ]]; then
  (cd "$HOME" && patch -E -p1 --forward --batch <"$sandbox/patch.diff")
fi
for file in "${mode_changes[@]}"; do
  IFS=' ' read -r mode path src <<<"$file"
  if [[ ! -f "$HOME/$path" ]]; then
    echo "Error: Permission target is missing or not a regular file: $path" >&2
    exit 1
  fi
  chmod "$mode" "$HOME/$path"
done

tar -cf "$sandbox/dotfiles.tgz" -C "$sandbox/b" .
mkdir -p "$HOME/.local/var"
mv "$sandbox/dotfiles.tgz" "$HOME/.local/var/dotfiles.tgz"
