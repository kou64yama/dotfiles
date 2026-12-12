#!/usr/bin/env bash
set -eo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
source "$repo/tests/test_helper.sh"
source "$repo/tests/install.sh"
finish_tests
