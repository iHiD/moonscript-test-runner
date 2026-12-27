import move, can_move, turn_left, turn_right from require "maze"

move!
if can_move!
  turn_left!
else
  turn_right!

print "finished"
os.exit 3
