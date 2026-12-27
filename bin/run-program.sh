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

input_dir="${1%/}"

cd "${input_dir}" || exit 1

# The compiled main.lua is loaded under the name main.moon, so an error names the student's file.
exec lua -e 'assert(load(assert(io.open("main.lua")):read("a"), "@main.moon"))()'
