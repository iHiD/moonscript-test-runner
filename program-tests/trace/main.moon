import move, turn_left from require "maze"

walk = (steps) ->
  for step = 1, steps
    move!
  walked = steps * 2
  walked

next_count = (n) -> n + 1

sizes = {
  1,
  2 }
total = next_count 2
walk total
turn_left!
name = "a\tb"
