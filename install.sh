#!/usr/bin/env bash

set -eo pipefail

trap 'if [[ -n "$sandbox" ]]; then rm -rf "$sandbox"; fi' EXIT

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
sandbox=$(mktemp -d)
interactive=no
status=no
show_diff=no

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
  tar -xf "$HOME/.local/var/dotfiles.tgz" -C "$sandbox/a"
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
      if [[ $result -eq 0 ]]; then continue; fi
      if [[ $result -ne 1 ]]; then exit "$result"; fi
      echo "Modified: $path"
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
  tar -xf "$HOME/.local/var/dotfiles.tgz" -C "$sandbox/a"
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

if (cd "$sandbox" && diff -uNr a b >"$sandbox/patch.diff"); then
  echo "No diff found." >&2
  exit 0
fi

if [[ "$interactive" = yes ]]; then
  cat "$sandbox/patch.diff" >&2
  echo >&2
  echo -n "Apply? (y/N): " >&2
  read -r REPLY
  echo >&2

  if [[ ! "$REPLY" =~ ^[Yy]$ ]]; then
    echo "Aborted." >&2
    exit 1
  fi
fi

(
  cd "$HOME"
  if ! patch --dry-run -E -p1 --forward --batch <"$sandbox/patch.diff" >"$sandbox/patch-dry-run.log" 2>&1; then
    echo "Error: Conflicts detected! Cannot apply dotfiles patch cleanly." >&2
    cat "$sandbox/patch-dry-run.log" >&2
    echo "Please resolve the conflicts manually by checking the diff:" >&2
    cat "$sandbox/patch.diff" >&2
    exit 1
  fi
  patch -E -p1 --forward --batch <"$sandbox/patch.diff"
)

tar -cf "$sandbox/dotfiles.tgz" -C "$sandbox/b" .
mkdir -p "$HOME/.local/var"
mv "$sandbox/dotfiles.tgz" "$HOME/.local/var/dotfiles.tgz"
