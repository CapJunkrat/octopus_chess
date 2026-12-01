#!/usr/bin/env bash
# Runs every test, slow ones included. Same as: tests/run_tests.sh all
exec "$(dirname "$0")/run_tests.sh" all
