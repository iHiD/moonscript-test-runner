#!/usr/bin/env bash

# Synopsis:
# Run a program that build-program.sh has compiled, once.

# Arguments:
# $1: absolute path to the folder that holds main.moon

# Environment:
# INTEROP_CALLS and INTEROP_REPLIES are passed through to the program, if they are set.

# Output:
# The program's own stdout and stderr.
# Exits with the program's exit code.

# Example:
# ./bin/run-program.sh /absolute/path/to/program/folder/

if [ -z "$1" ]; then
    echo "usage: ./bin/run-program.sh /absolute/path/to/program/folder/"
    exit 1
fi

# The program inherits this open end of the calls pipe, so a caller that reads
# the pipe until it closes also reads the program's calls.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\n' >&9
fi

input_dir="${1%/}"
bin_dir="$(cd "$(dirname "${0}")" && pwd)"
# Lua loads program/stdout_per_line.lua and program/trace_lines.lua before
# main.lua. They send each print, and each line of main.moon that runs, to the
# caller.
program_dir="$(cd "$(dirname "${0}")/../program" && pwd)"

cd "${input_dir}" || exit 1

# bin/run-program.lua loads the compiled main.lua under the name main.moon, so
# an error names the student's file, and sends the error to the caller as data.
LUA_PATH="${program_dir}/?.lua;;" exec lua -l stdout_per_line -l trace_lines "${bin_dir}/run-program.lua"
