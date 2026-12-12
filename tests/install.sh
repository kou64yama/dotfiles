#!/usr/bin/env bash
set -eo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/repo" "$tmp/home" "$tmp/work"
cp "$repo/install.sh" "$repo/manifest.txt" "$tmp/repo/"
cp -R "$repo/files" "$tmp/repo/files"
export HOME="$tmp/home"
cd "$tmp/work"
installer="$tmp/repo/install.sh"

"$installer" > /dev/null
while read -r mode path src; do
  [[ -z "$mode" || "$mode" == \#* ]] && continue
  cmp "$tmp/repo/$src" "$HOME/$path"
done < "$tmp/repo/manifest.txt"
test -f "$HOME/.local/var/dotfiles.tgz"
"$installer" > "$tmp/output" 2>&1
grep -q 'No diff found' "$tmp/output"

rm "$HOME/.gitconfig"
"$installer" > "$tmp/output" 2>&1
grep -q 'No diff found' "$tmp/output"
test ! -e "$HOME/.gitconfig"
cp "$tmp/repo/files/git/gitconfig.ini" "$HOME/.gitconfig"

printf '\n# regression update\n' >> "$tmp/repo/files/git/gitconfig.ini"
"$installer" > /dev/null
cmp "$tmp/repo/files/git/gitconfig.ini" "$HOME/.gitconfig"

cp "$HOME/.local/var/dotfiles.tgz" "$tmp/snapshot"
printf '\n# local change\n' >> "$HOME/.gitconfig"
cp "$HOME/.gitconfig" "$tmp/local"
printf '\n# conflicting update\n' >> "$tmp/repo/files/git/gitconfig.ini"
if "$installer" > "$tmp/output" 2>&1; then
  echo 'Expected conflict' >&2
  exit 1
fi
grep -q 'Conflicts detected' "$tmp/output"
cmp "$tmp/local" "$HOME/.gitconfig"
cmp "$tmp/snapshot" "$HOME/.local/var/dotfiles.tgz"
cp "$tmp/repo/files/git/gitconfig.ini" "$tmp/updated"
# Restore the previously installed version before continuing.
tar -xf "$tmp/snapshot" -C "$tmp" ./.gitconfig
cp "$tmp/.gitconfig" "$HOME/.gitconfig"

if printf 'n\n' | "$installer" -i > "$tmp/output" 2>&1; then
  echo 'Expected interactive rejection' >&2
  exit 1
fi
cmp "$tmp/.gitconfig" "$HOME/.gitconfig"
cmp "$tmp/snapshot" "$HOME/.local/var/dotfiles.tgz"
printf 'y\n' | "$installer" -i > "$tmp/output" 2>&1
cmp "$tmp/updated" "$HOME/.gitconfig"

awk '$2 != ".gitconfig" { print }' "$tmp/repo/manifest.txt" > "$tmp/manifest"
mv "$tmp/manifest" "$tmp/repo/manifest.txt"
"$installer" > /dev/null
test ! -e "$HOME/.gitconfig"
echo 'Installer regression tests passed.'
