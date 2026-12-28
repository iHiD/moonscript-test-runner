#!/usr/bin/env bash

# Synopsis:
# Test bin/build-program.sh and bin/run-program.sh with the programs in
# program-tests, and a stand-in for the caller on the other end of the two
# named pipes.

# Output:
# One line per test, and the differences for each test that fails.

# Example:
# ./bin/run-program-tests.sh

set -uo pipefail

# bin/run-program.sh sends this line before the program starts.
launched=$'@launched\ttests.results_per_test\ttests.task_ids\tprograms.stdout\tprograms.executed_lines\n'
# The first checks compare only the world's calls, and leave out the lines.
keep_lines=false
exit_code=0

function fail {
  echo "${1}: failed"
  shift
  printf '%s\n' "$@"
  exit_code=1
}

# Each program is built in a copy of its folder, so the tests write nothing
# outside the temporary directory.
maze_dir="$(mktemp -d)"
cp program-tests/maze/* "${maze_dir}"
broken_dir="$(mktemp -d)"
cp program-tests/does-not-compile/* "${broken_dir}"
transform_dir="$(mktemp -d)"
cp program-tests/transform/* "${transform_dir}"
trace_dir="$(mktemp -d)"
cp program-tests/trace/* "${trace_dir}"
trace_limit_dir="$(mktemp -d)"
cp program-tests/trace-limit/* "${trace_limit_dir}"
program_dir="${maze_dir}"

# Runs the built program, answers each call with the next argument (or "ok"
# once they run out), and compares the calls, the output and the exit code.
function check {
  local name="${1}" expected_calls="${2}" expected_output="${3}" expected_exit_code="${4}"
  shift 4
  local work_dir line calls="" output actual_exit_code
  work_dir="$(mktemp -d)"
  mkfifo "${work_dir}/calls" "${work_dir}/replies"

  INTEROP_CALLS="${work_dir}/calls" INTEROP_REPLIES="${work_dir}/replies" \
    bin/run-program.sh "${program_dir}" > "${work_dir}/output" 2>&1 &
  local pid=$!

  exec 3< "${work_dir}/calls" 4> "${work_dir}/replies"
  while IFS= read -r line <&3; do
    if [[ "${keep_lines}" == true || ! "${line}" =~ ^@(line_started|variable_changed|lines_stopped)$'\t' ]]; then
      calls+="${line}"$'\n'
    fi
    [[ "${line}" == @* ]] && continue
    printf '%b\n' "${1:-ok}" >&4
    shift || true
  done
  exec 3<&- 4>&-

  wait "${pid}"
  actual_exit_code=$?
  output="$(cat "${work_dir}/output")"

  if [[ "${calls}" == "${expected_calls}" && "${output}" == "${expected_output}" && "${actual_exit_code}" == "${expected_exit_code}" ]]; then
    echo "${name}: passed"
  else
    fail "${name}" \
      "calls: expected $(printf '%q' "${expected_calls}"), got $(printf '%q' "${calls}")" \
      "output: expected $(printf '%q' "${expected_output}"), got $(printf '%q' "${output}")" \
      "exit code: expected ${expected_exit_code}, got ${actual_exit_code}"
  fi
}

name="a program builds with no output"
build_output="$(bin/build-program.sh "${maze_dir}" 2>&1)"
build_exit_code=$?
if [[ "${build_exit_code}" == 0 && -z "${build_output}" && -f "${maze_dir}/main.lua" ]]; then
  echo "${name}: passed"
else
  fail "${name}" "exit code: ${build_exit_code}" "output: ${build_output}"
fi

check "calls carry their lines and replies reach the program" \
  "${launched}"$'program_started\t1\nmove\t3\ncan_move\t4\nturn_left\t5\n' "finished" 3 \
  'ok' 'ok' 'ok\ttrue' 'ok'

check "a false reply takes the other branch" \
  "${launched}"$'program_started\t1\nmove\t3\ncan_move\t4\nturn_right\t7\n' "finished" 3 \
  'ok' 'ok' 'ok\tfalse' 'ok'

check "an error reply stops the program with exit code 1" \
  "${launched}"$'program_started\t1\nmove\t3\n' "" 1 \
  'ok' 'error\tYou walked into a wall'

check "a done reply stops the program with exit code 0" \
  "${launched}"$'program_started\t1\nmove\t3\n' "" 0 \
  'ok' 'done'

name="a compile error names its line and fails the build"
build_output="$(bin/build-program.sh "${broken_dir}" 2>&1)"
build_exit_code=$?
if [[ "${build_exit_code}" != 0 && "${build_output}" == *"failed to parse at line 3,"* ]]; then
  echo "${name}: passed"
else
  fail "${name}" "exit code: ${build_exit_code}" "output: ${build_output}"
fi

name="a moonc_transform.lua in the folder changes what is compiled"
build_output="$(bin/build-program.sh "${transform_dir}" 2>&1)"
build_exit_code=$?
if [[ "${build_exit_code}" == 0 && "$(lua "${transform_dir}/main.lua")" == "transformed" ]]; then
  echo "${name}: passed"
else
  fail "${name}" "exit code: ${build_exit_code}" "output: ${build_output}"
fi

keep_lines=true
program_dir="${trace_dir}"
bin/build-program.sh "${trace_dir}"

check "each statement is sent once before it runs, with the variables it changed" \
  "${launched}"$'@line_started\t1\nprogram_started\t1\n@line_started\t3\n@line_started\t9\n@line_started\t11\n@variable_changed\t11\tsizes\t{1, 2}\n@line_started\t14\n@variable_changed\t9\tn\t2\n@line_started\t9\n@variable_changed\t14\ttotal\t3\n@line_started\t15\n@variable_changed\t3\tsteps\t3\n@line_started\t4\n@variable_changed\t4\tstep\t1\n@line_started\t5\nmove\t5\n@line_started\t4\n@variable_changed\t4\tstep\t2\n@line_started\t5\nmove\t5\n@line_started\t4\n@variable_changed\t4\tstep\t3\n@line_started\t5\nmove\t5\n@line_started\t4\n@line_started\t6\n@variable_changed\t6\twalked\t6\n@line_started\t7\n@line_started\t16\nturn_left\t16\n@line_started\t17\n@variable_changed\t17\tname\t"a\\tb"\n' "" 0

# A program that runs more than 10,000 lines carries on untraced after them.
bin/build-program.sh "${trace_limit_dir}"
work_dir="$(mktemp -d)"
mkfifo "${work_dir}/calls" "${work_dir}/replies"
INTEROP_CALLS="${work_dir}/calls" INTEROP_REPLIES="${work_dir}/replies" \
  bin/run-program.sh "${trace_limit_dir}" > /dev/null 2>&1 &
exec 3< "${work_dir}/calls" 4> "${work_dir}/replies"
started=0 last="" before_last=""
while IFS= read -r line <&3; do
  [[ "${line}" == @line_started* ]] && started=$((started + 1))
  before_last="${last}" last="${line}"
  [[ "${line}" == @* ]] || printf 'ok\n' >&4
done
exec 3<&- 4>&-
wait
if [[ "${started}" == 10000 && "${before_last}" == $'@lines_stopped\t4' && "${last}" == $'turn_left\t6' ]]; then
  echo "lines stop being sent after 10,000: passed"
else
  fail "lines stop being sent after 10,000" "${started} lines, then $(printf '%q %q' "${before_last}" "${last}")"
fi

exit ${exit_code}
