Interop = require "interop"

move = ->
  Interop.exec "move"
  return

turn_left = ->
  Interop.exec "turn_left"
  return

turn_right = ->
  Interop.exec "turn_right"
  return

can_move = ->
  reply = Interop.exec "can_move"
  reply == "true"

{ :move, :turn_left, :turn_right, :can_move }
