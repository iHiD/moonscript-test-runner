import move from require "maze"

boom = (t) ->
  t.deeper.x

walk = ->
  move!
  steps = boom {}
  steps

walk!
finished = true
