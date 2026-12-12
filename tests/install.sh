#!/usr/bin/env bash

setup() {
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  mkdir -p "$tmp/repo" "$tmp/home" "$tmp/work"
  cp "$repo/install.sh" "$repo/manifest.txt" "$tmp/repo/"
  cp -R "$repo/files" "$tmp/repo/files"
  export HOME="$tmp/home"
  cd "$tmp/work"
  installer="$tmp/repo/install.sh"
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
  assert_contains "$tmp/output" '.gitconfig'
  assert_contains "$tmp/output" 'hunk'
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
run_test initial_install
run_test repeat_install
run_test deleted_file
run_test update_install
run_test conflicting_update
run_test interactive_install
run_test remove_managed_file
status_check() {
  setup
  "$installer" --status > "$tmp/output"
  assert_contains "$tmp/output" 'Not installed'
  "$installer" > /dev/null
  cp "$HOME/.local/var/dotfiles.tgz" "$tmp/snapshot"
  "$installer" --status > "$tmp/output"
  assert_contains "$tmp/output" 'No local changes'
  printf '\n# local change\n' >> "$HOME/.gitconfig"
  cp "$HOME/.gitconfig" "$tmp/local"
  rm "$HOME/.zshrc"
  "$installer" --status > "$tmp/output"
  assert_contains "$tmp/output" 'Modified: .gitconfig'
  assert_contains "$tmp/output" 'Deleted: .zshrc'
  "$installer" --status --diff > "$tmp/output"
  assert_contains "$tmp/output" '+# local change'
  assert_equal_files "$tmp/local" "$HOME/.gitconfig"
  assert_absent "$HOME/.zshrc"
  assert_equal_files "$tmp/snapshot" "$HOME/.local/var/dotfiles.tgz"
  assert_failure "$installer" --diff > /dev/null 2>&1
  assert_failure "$installer" --status -i > /dev/null 2>&1
}
run_test status_check

change_git_mode() {
  awk '$2 == ".gitconfig" { $1 = "0600" } { print }' "$tmp/repo/manifest.txt" > "$tmp/manifest"
  mv "$tmp/manifest" "$tmp/repo/manifest.txt"
}
assert_mode() {
  [[ $(file_mode "$2") == "$1" ]] || { echo "Unexpected mode: $2" >&2; return 1; }
}
file_mode() {
  if stat -f '%Lp' "$1" >/dev/null 2>&1; then stat -f '%Lp' "$1"; else stat -c '%a' "$1"; fi
}
permission_changes() {
  setup
  (umask 077; "$installer" > /dev/null)
  assert_mode 644 "$HOME/.gitconfig"
  chmod 640 "$HOME/.gitconfig"
  "$installer" > "$tmp/output" 2>&1
  assert_mode 640 "$HOME/.gitconfig"
  "$installer" --status --diff > "$tmp/output"
  assert_contains "$tmp/output" 'Permissions: .gitconfig (644 -> 640)'
  change_git_mode
  printf 'n\n' | assert_failure "$installer" -i > "$tmp/output" 2>&1
  assert_contains "$tmp/output" 'Permissions: .gitconfig (644 -> 600)'
  assert_mode 640 "$HOME/.gitconfig"
  printf 'y\n' | assert_success "$installer" -i > "$tmp/output" 2>&1
  assert_mode 600 "$HOME/.gitconfig"
  "$installer" --status > "$tmp/output"
  assert_contains "$tmp/output" 'No local changes'
  chmod 644 "$HOME/.gitconfig"
  "$installer" > /dev/null 2>&1
  assert_mode 644 "$HOME/.gitconfig"
}
permission_and_content_update() {
  setup
  "$installer" > /dev/null
  change_git_mode
  printf '\n# update\n' >> "$tmp/repo/files/git/gitconfig.ini"
  "$installer" > /dev/null
  assert_equal_files "$tmp/repo/files/git/gitconfig.ini" "$HOME/.gitconfig"
  assert_mode 600 "$HOME/.gitconfig"
}
permission_conflict() {
  setup
  "$installer" > /dev/null
  cp "$HOME/.local/var/dotfiles.tgz" "$tmp/snapshot"
  change_git_mode
  printf '\n# local\n' >> "$HOME/.gitconfig"
  printf '\n# upstream\n' >> "$tmp/repo/files/git/gitconfig.ini"
  assert_failure "$installer" > "$tmp/output" 2>&1
  assert_contains "$tmp/output" 'Conflicts detected'
  assert_mode 644 "$HOME/.gitconfig"
  assert_equal_files "$tmp/snapshot" "$HOME/.local/var/dotfiles.tgz"
}
missing_permission_target() {
  setup
  "$installer" > /dev/null
  cp "$HOME/.local/var/dotfiles.tgz" "$tmp/snapshot"
  rm "$HOME/.gitconfig"
  change_git_mode
  assert_failure "$installer" > "$tmp/output" 2>&1
  assert_contains "$tmp/output" 'Permission target is missing'
  assert_absent "$HOME/.gitconfig"
  assert_equal_files "$tmp/snapshot" "$HOME/.local/var/dotfiles.tgz"
}
run_test permission_changes
run_test permission_and_content_update
run_test permission_conflict
run_test missing_permission_target

status_symlink_permissions() {
  setup
  "$installer" > /dev/null
  mv "$HOME/.gitconfig" "$HOME/gitconfig-target"
  ln -s gitconfig-target "$HOME/.gitconfig"
  "$installer" --status > "$tmp/output"
  assert_contains "$tmp/output" 'No local changes'
  chmod 600 "$HOME/gitconfig-target"
  "$installer" --status > "$tmp/output"
  assert_contains "$tmp/output" 'Permissions: .gitconfig (644 -> 600)'
}
run_test status_symlink_permissions
