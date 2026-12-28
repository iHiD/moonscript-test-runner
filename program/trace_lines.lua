-- Sends each line of main.moon that runs, and the variables each line
-- changes, to the caller. bin/run-program.sh loads the compiled main.lua
-- under the name main.moon, and moonc --correlate keeps each statement on
-- its line, so Lua's line numbers are the student's.

local LINE_LIMIT = 10000
local VALUE_LIMIT = 100
local ENTRY_FILE = "main.moon"
local LINE_MAP = "main.trace.lua"

local getinfo, getlocal, sethook = debug.getinfo, debug.getlocal, debug.sethook
local concat, insert, remove = table.concat, table.insert, table.remove
local escapes = { ["\\"] = "\\\\", ["\t"] = "\\t", ["\n"] = "\\n", ["\r"] = "\\r" }

local calls = assert(io.open(os.getenv("INTEROP_CALLS"), "w"))

local function record(name, ...)
  local fields = { "@" .. name }
  for i = 1, select("#", ...) do
    fields[#fields + 1] = (tostring((select(i, ...))):gsub("[\\\t\n\r]", escapes))
  end
  calls:write(concat(fields, "\t"), "\n")
  calls:flush()
end

local function text(value, depth)
  local kind = type(value)
  if kind == "string" then
    return "\"" .. value .. "\""
  elseif kind ~= "table" then
    return tostring(value)
  end
  -- A MoonScript class shows as its name, and an object as its class's name
  -- and its own fields, such as Dog {name = "Rex"}.
  if rawget(value, "__base") and rawget(value, "__name") then
    return tostring(value.__name)
  end
  local meta = getmetatable(value)
  local class = type(meta) == "table" and rawget(meta, "__class")
  local prefix = type(class) == "table" and tostring(rawget(class, "__name")) .. " " or ""
  if depth > 1 then
    return prefix ~= "" and prefix:sub(1, -2) or tostring(value)
  end
  local parts, length = {}, 0
  for key, item in pairs(value) do
    local part = math.type(key) == "integer" and key == #parts + 1 and text(item, depth + 1)
      or tostring(key) .. " = " .. text(item, depth + 1)
    parts[#parts + 1] = part
    length = length + #part
    if length > VALUE_LIMIT then
      break
    end
  end
  return prefix .. "{" .. concat(parts, ", ") .. "}"
end

local function shown(value)
  return text(value, 0):sub(1, VALUE_LIMIT)
end

-- A scope is one call of a function in main.lua. It remembers the line it is
-- on and its variables as they were when it last looked, so the next look can
-- tell what that line changed. Calls of other functions get a placeholder, so
-- that each return takes the right scope off the stack.
local scopes = {}

-- The world's functions and Lua's own are globals that were there before the
-- program started, so only globals that the program adds are its variables.
local builtins, globals = {}, {}
for name in pairs(_G) do
  builtins[name] = true
end
builtins[...] = true

-- bin/build-program.sh writes main.trace.lua with program/line_map.lua.
-- statement_lines[function line][line] is the line where the statement that
-- holds that line starts, in the function defined on that line (0 for the
-- main chunk). students_words holds every word in main.moon. Without the
-- file, every line and every variable is sent as Lua sees it.
local statement_lines, students_words = {}, nil
do
  local loaded = loadfile(LINE_MAP)
  local map = loaded and loaded()
  if type(map) == "table" then
    students_words = {}
    for _, word in ipairs(map.words) do
      students_words[word] = true
    end
    for owner, starts in pairs(map.starts) do
      local lines, current = {}, nil
      local next_start = 1
      for line = starts[1] or 1, map.line_count do
        if starts[next_start] == line then
          current = line
          next_start = next_start + 1
        end
        lines[line] = current
      end
      statement_lines[owner] = lines
    end
  end
end

local function students(name)
  return not students_words or students_words[name]
end

local function statement_line(owner, line)
  local lines = statement_lines[owner]
  return lines and lines[line] or line
end

local function locals_at(level)
  local variables, index = {}, 1
  while true do
    local name, value = getlocal(level, index)
    if not name then
      return variables
    end
    if name:sub(1, 1) ~= "(" and type(value) ~= "function" and students(name) then
      variables[name] = shown(value)
    end
    index = index + 1
  end
end

-- A variable that is nil the first time it is seen hasn't been given a value
-- yet: MoonScript declares "local greet" a statement before it assigns it.
local function changed(old, new)
  return old ~= new and not (old == nil and new == "nil")
end

local function record_changes(scope, level)
  local line = scope.line or scope.defined
  for name, value in pairs(locals_at(level + 1)) do
    if changed(scope.variables[name], value) then
      record("variable_changed", line, name, value)
    end
    scope.variables[name] = value
  end
  for name, value in pairs(_G) do
    if not builtins[name] and type(value) ~= "function" and students(name) then
      value = shown(value)
      if changed(globals[name], value) then
        record("variable_changed", line, name, value)
      end
      globals[name] = value
    end
  end
end

local lines = 0

local function hook(event, line)
  if event == "line" then
    -- An error leaves the scopes of the functions it ended on the stack, so
    -- bin/run-program.lua's own lines after it are left out by their file.
    local scope = scopes[#scopes]
    if not scope or not scope.traced then
      return
    end
    -- An error leaves the scopes of the functions it ended on the stack, so
    -- lines in other files after it are left out by their file.
    local info = getinfo(2, "S")
    if info.short_src ~= ENTRY_FILE then
      return
    end
    record_changes(scope, 3)
    line = statement_line(info.linedefined, line)
    lines = lines + 1
    if lines > LINE_LIMIT then
      sethook()
      record("lines_stopped", line)
      return
    end
    if scope.line == line then
      return
    end
    record("line_started", line)
    scope.line = line
  elseif event == "call" or event == "tail call" then
    if event == "tail call" then
      remove(scopes)
    end
    local info = getinfo(2, "Su")
    if info.short_src ~= ENTRY_FILE then
      insert(scopes, { traced = false })
      return
    end
    local scope = { traced = true, variables = {}, defined = info.linedefined }
    insert(scopes, scope)
    if info.what ~= "main" then
      for index = 1, info.nparams do
        local name, value = getlocal(2, index)
        value = shown(value)
        if students(name) and value ~= "nil" then
          record("variable_changed", info.linedefined, name, value)
        end
        scope.variables[name] = value
      end
    end
  else
    local scope = remove(scopes)
    if scope and scope.traced and scope.line then
      record_changes(scope, 3)
    end
  end
end

sethook(hook, "crl")
