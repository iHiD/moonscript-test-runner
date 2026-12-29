import move, turn_left from require "maze"

walk = ->
  print "walking"
  move!
  return

print "start"
walk!
print "a", 1
turn_left!
io.write "c\\", 1.0, "\n"
io.stdout\write "d\n"
io.stderr\write "to the error output\n"
os.execute "echo from a subprocess"
