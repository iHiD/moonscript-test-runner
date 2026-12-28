-- bin/build-program.sh runs this after main.moon has compiled:
--   lua program/line_map.lua main.moon main.trace.lua
-- It writes a table for program/trace_lines.lua, built from MoonScript's own
-- syntax tree of main.moon. The table gives, for each function, the lines
-- where its statements start, and every word in main.moon.
--
-- The tracer uses the lines to send each statement once. Lua runs a function's
-- definition on the function's last line, and a three-line table on each of
-- its lines, and both belong to the statement that starts above them.
-- It uses the words to leave out MoonScript's own variables, such as
-- _exp_0 for a switch or cls in a class, which the student never wrote.

local parse = require("moonscript.parse")

local source_path, output_path = arg[1], arg[2]
local source = assert(io.open(source_path)):read("a")
local tree = parse.string(source)
if not tree then
  return
end

local line_starts = { 1 }
for position in source:gmatch("()\n") do
  line_starts[#line_starts + 1] = position + 1
end

local function line_of(position)
  local low, high = 1, #line_starts
  while low < high do
    local middle = (low + high + 1) // 2
    if line_starts[middle] <= position then
      low = middle
    else
      high = middle - 1
    end
  end
  return low
end

-- A node's position is node[-1]. Some nodes, such as an "if" used as a
-- value, have none, so their first child's position stands in.
local function first_position(node)
  if type(node) ~= "table" then
    return nil
  end
  local best = node[-1]
  for _, child in ipairs(node) do
    local position = first_position(child)
    if position and (not best or position < best) then
      best = position
    end
  end
  return best
end

-- starts[function line][statement line] = true. The main chunk is function 0,
-- as Lua's debug.getinfo gives it.
local starts = { [0] = {} }

local walk

local function add_statement(node, owner)
  local position = first_position(node)
  if position then
    starts[owner][line_of(position)] = true
  end
end

local function block(statements, owner)
  if type(statements) ~= "table" then
    return
  end
  for _, statement in ipairs(statements) do
    if type(statement) == "table" then
      add_statement(statement, owner)
      walk(statement, owner)
    end
  end
end

-- For each kind of node, which of its children are lists of statements.
local bodies = {
  ["if"] = { [3] = true },
  ["unless"] = { [3] = true },
  ["elseif"] = { [3] = true },
  ["else"] = { [2] = true },
  ["while"] = { [3] = true },
  ["for"] = { [4] = true },
  ["foreach"] = { [4] = true },
  ["case"] = { [3] = true },
  ["with"] = { [3] = true },
  ["do"] = { [2] = true },
}

function walk(node, owner)
  if type(node) ~= "table" then
    return
  end
  local kind = node[1]
  if kind == "fndef" then
    local line = line_of(node[-1])
    starts[line] = starts[line] or {}
    for index = 2, 4 do
      walk(node[index], line)
    end
    block(node[5], line)
    return
  end
  if kind == "class" then
    for _, item in ipairs(node[4] or {}) do
      if type(item) == "table" and item[1] == "stm" then
        add_statement(item[2], owner)
      end
      walk(item, owner)
    end
    return
  end
  -- Lua tests an elseif's or a when's condition on its own line, which
  -- belongs to no statement in the body above it.
  if kind == "elseif" or kind == "case" then
    add_statement(node[2], owner)
  end
  -- A node starts with its kind. A list, such as a call's arguments, has none.
  local lists = bodies[kind] or {}
  for index = type(kind) == "string" and 2 or 1, #node do
    if lists[index] then
      block(node[index], owner)
    else
      walk(node[index], owner)
    end
  end
end

block(tree, 0)

local lines = {}
for owner, set in pairs(starts) do
  local sorted = {}
  for line in pairs(set) do
    sorted[#sorted + 1] = line
  end
  table.sort(sorted)
  lines[#lines + 1] = ("[%d] = { %s },"):format(owner, table.concat(sorted, ", "))
end

local words, seen = {}, {}
for word in source:gmatch("[%a_][%w_]*") do
  if not seen[word] then
    seen[word] = true
    words[#words + 1] = ("%q"):format(word)
  end
end

local output = assert(io.open(output_path, "w"))
output:write("return {\n  line_count = ", #line_starts, ",\n  starts = {\n    ",
  table.concat(lines, "\n    "), "\n  },\n  words = { ", table.concat(words, ", "), " },\n}\n")
output:close()
