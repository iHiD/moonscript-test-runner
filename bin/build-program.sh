#!/usr/bin/env bash

# Synopsis:
# Compile a program to Lua, once, so that run-program.sh can run it many times.

# Arguments:
# $1: absolute path to the folder that holds main.moon

# Output:
# Writes a .lua file next to each .moon file in the folder, and main.trace.lua
# for program/trace_lines.lua.
# Prints nothing if every file compiles.
# Prints the compiler's messages and exits with its exit code if one doesn't.

# Example:
# ./bin/build-program.sh /absolute/path/to/program/folder/

if [ -z "$1" ]; then
    echo "usage: ./bin/build-program.sh /absolute/path/to/program/folder/"
    exit 1
fi

# The script keeps this end of the calls pipe open, so a caller that reads the
# pipe until it closes also reads the compile error that follows.
if [ -n "${INTEROP_CALLS:-}" ]; then
    exec 9> "${INTEROP_CALLS}"
    printf '@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.executed_lines\tprograms.structured_errors\tprograms.stdout_per_line\n' >&9
fi

input_dir="${1%/}"
bin_dir="$(cd "$(dirname "${0}")" && pwd)"
program_dir="$(cd "$(dirname "${0}")/../program" && pwd)"

cd "${input_dir}" || exit 1

# With --correlate, each line of a .lua file is the same line of its .moon file,
# so an error at run time names the line the student wrote.
options=(--correlate)

# The caller can change how the files compile with a moonc transform.
if [ -f moonc_transform.lua ]; then
    options+=(--transform moonc_transform.lua)
fi

output="$(moonc "${options[@]}" -- *.moon 2>&1)"
exit_code=$?

if [ "${exit_code}" -ne 0 ]; then
    printf '%s\n' "${output}" >&2
    # bin/compile-error.lua sends the first error to the caller as data.
    printf '%s\n' "${output}" | lua "${bin_dir}/compile-error.lua"
elif [ -f main.moon ]; then
    # program/trace_lines.lua reads which lines start a statement from this file.
    lua "${program_dir}/line_map.lua" main.moon main.trace.lua
fi

exit "${exit_code}"
