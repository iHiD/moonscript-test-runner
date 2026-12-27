local parse = require("moonscript.parse")

return function(tree)
  return parse.string('print "transformed"')
end
