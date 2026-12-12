#!/usr/bin/env bash

setup() {
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  mkdir -p "$tmp/repo" "$tmp/home" "$tmp/work"
  cp "$repo/install.py" "$repo/manifest.txt" "$tmp/repo/"
  cp -R "$repo/files" "$tmp/repo/files"
  export HOME="$tmp/home"
  cd "$tmp/work"
  installer="$tmp/repo/install.py"
}
initial_install() {
  setup
  "$installer" > /dev/null
  while read -r mode path src; do
    [[ -z "$mode" || "$mode" == \#* ]] && continue
    assert_equal_files "$tmp/repo/$src" "$HOME/$path"
  done < "$tmp/repo/manifest.txt"
  assert_file "$HOME/.local/var/dotfiles.tgz"
}
repeat_install() {
  setup
  "$installer" > /dev/null
  "$installer" > "$tmp/output" 2>&1
  assert_contains "$tmp/output" 'No diff found'
}
deleted_file() {
  setup
  "$installer" > /dev/null
  rm "$HOME/.gitconfig"
  "$installer" > "$tmp/output" 2>&1
  assert_contains "$tmp/output" 'No diff found'
  assert_absent "$HOME/.gitconfig"
}
update_install() {
  setup
  "$installer" > /dev/null
  printf '\n# regression update\n' >> "$tmp/repo/files/git/gitconfig.ini"
  "$installer" > /dev/null
  assert_equal_files "$tmp/repo/files/git/gitconfig.ini" "$HOME/.gitconfig"
}
conflicting_update() {
  setup
  "$installer" > /dev/null
  cp "$HOME/.local/var/dotfiles.tgz" "$tmp/snapshot"
  printf '\n# local change\n' >> "$HOME/.gitconfig"
  cp "$HOME/.gitconfig" "$tmp/local"
  printf '\n# conflicting update\n' >> "$tmp/repo/files/git/gitconfig.ini"
  assert_failure "$installer" > "$tmp/output" 2>&1
  assert_contains "$tmp/output" 'Conflicts detected'
  assert_equal_files "$tmp/local" "$HOME/.gitconfig"
  assert_equal_files "$tmp/snapshot" "$HOME/.local/var/dotfiles.tgz"
}
interactive_install() {
  setup
  "$installer" > /dev/null
  cp "$HOME/.gitconfig" "$tmp/original"
  cp "$HOME/.local/var/dotfiles.tgz" "$tmp/snapshot"
  printf '\n# update\n' >> "$tmp/repo/files/git/gitconfig.ini"
  printf 'n\n' | assert_failure "$installer" -i > "$tmp/output" 2>&1
  assert_equal_files "$tmp/original" "$HOME/.gitconfig"
  assert_equal_files "$tmp/snapshot" "$HOME/.local/var/dotfiles.tgz"
  printf 'y\n' | assert_success "$installer" -i > "$tmp/output" 2>&1
  assert_equal_files "$tmp/repo/files/git/gitconfig.ini" "$HOME/.gitconfig"
}
remove_managed_file() {
  setup
  "$installer" > /dev/null
  awk '$2 != ".gitconfig" { print }' "$tmp/repo/manifest.txt" > "$tmp/manifest"
  mv "$tmp/manifest" "$tmp/repo/manifest.txt"
  "$installer" > /dev/null
  assert_absent "$HOME/.gitconfig"
}
merge_local_change() {
  setup
  "$installer" > /dev/null
  printf '\n# local change\n' >> "$HOME/.gitconfig"
  sed '1s/^/# upstream update\n/' "$tmp/repo/files/git/gitconfig.ini" > "$tmp/updated"
  cp "$tmp/updated" "$tmp/repo/files/git/gitconfig.ini"
  "$installer" > /dev/null
  assert_contains "$HOME/.gitconfig" '# local change'
  assert_contains "$HOME/.gitconfig" '# upstream update'
}
legacy_snapshot() {
  setup
  mkdir -p "$HOME/.local/var"
  while read -r mode path src; do
    [[ -z "$mode" || "$mode" == \#* ]] && continue
    mkdir -p "$(dirname "$HOME/$path")"
    cp "$tmp/repo/$src" "$HOME/$path"
  done < "$tmp/repo/manifest.txt"
  mkdir "$tmp/old"
  cp -R "$HOME/.gitconfig" "$HOME/.zshrc" "$HOME/.zimrc" "$HOME/.tmux.conf" "$HOME/.config" "$tmp/old/"
  tar -cf "$HOME/.local/var/dotfiles.tgz" -C "$tmp/old" .
  printf '\n# updated\n' >> "$tmp/repo/files/git/gitconfig.ini"
  "$installer" > /dev/null
  assert_equal_files "$tmp/repo/files/git/gitconfig.ini" "$HOME/.gitconfig"
}
run_test initial_install
run_test repeat_install
run_test deleted_file
run_test update_install
run_test conflicting_update
run_test interactive_install
run_test remove_managed_file
run_test merge_local_change
run_test legacy_snapshot
