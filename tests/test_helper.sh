#!/usr/bin/env bash

passed=0
failed=0
run_test() {
  local name=$1
  ( set -e; "$name" ) &
  local pid=$!
  if wait "$pid"; then
    printf 'PASS %s\n' "$name"
    passed=$((passed + 1))
  else
    printf 'FAIL %s\n' "$name" >&2
    failed=$((failed + 1))
  fi
}
assert_file() { test -f "$1" || { echo "Expected file: $1" >&2; return 1; }; }
assert_absent() { test ! -e "$1" || { echo "Expected absent: $1" >&2; return 1; }; }
assert_equal_files() { cmp "$1" "$2" || { echo "Files differ: $1 $2" >&2; return 1; }; }
assert_contains() { grep -Fq -- "$2" "$1" || { echo "Expected '$2' in $1" >&2; return 1; }; }
assert_success() { "$@" || { echo "Expected command to succeed: $*" >&2; return 1; }; }
assert_failure() { if "$@"; then echo "Expected command to fail: $*" >&2; return 1; fi; }
finish_tests() {
  printf '%s passed, %s failed\n' "$passed" "$failed"
  test "$failed" -eq 0
}
