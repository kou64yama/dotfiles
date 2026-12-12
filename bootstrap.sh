#!/usr/bin/env bash

{
  set -eo pipefail

  trap 'rm -rf "$temp"' EXIT
  temp=$(mktemp -d)
  cd "$temp"

  revision=${1:-${GITHUB_SHA:-main}}
  tarball=https://github.com/kou64yama/dotfiles/archive/${revision}.tar.gz
  curl -fsSL --progress-bar "$tarball" | tar --strip-components=1 -xz

  if ! command -v python3 >/dev/null 2>&1 || ! python3 -c 'import sys; sys.exit(sys.version_info < (3, 9))'; then
    echo "Python 3.9 or later is required." >&2
    exit 1
  fi

  if [[ -n "$CI" ]]; then
    python3 ./install.py
  else
    python3 ./install.py -i
  fi
}
