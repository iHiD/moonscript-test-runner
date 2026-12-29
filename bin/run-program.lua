-- Runs the main.lua that bin/build-program.sh compiled from main.moon, and sends
-- its error to the caller as data if it fails. The caller's calls pipe is in
-- INTEROP_CALLS. Lua still prints the error to the error output, and the
-- program exits with code 1, as it does without this file.
-- moonc --correlate keeps each statement on its line, and main.lua is loaded
-- under the name main.moon, so Lua's errors name the student's lines.

local MAIN = "main.moon"
local SOURCE = "@" .. MAIN
local this_file = debug.getinfo(1, "S").short_src

local function escape(field)
  local escaped = tostring(field == nil and "" or field)
    :gsub("\\", "\\\\")
    :gsub("\t", "\\t")
    :gsub("\n", "\\n")
    :gsub("\r", "\\r")
  return escaped
end

local function send(name, ...)
  local calls = os.getenv("INTEROP_CALLS")
  if not calls or calls == "" then
    return
  end
  local fields = { "@" .. name }
  for index = 1, select("#", ...) do
    fields[#fields + 1] = escape((select(index, ...)))
  end
  local pipe = io.open(calls, "w")
  if pipe then
    pipe:write(table.concat(fields, "\t"), "\n")
    pipe:close()
  end
end

-- Lua puts the place at the start of a message, as in "main.moon:5: attempt to call a nil value".
local function split_message(message)
  if type(message) ~= "string" then
    return nil, tostring(message)
  end
  local line, rest = message:match("^" .. MAIN:gsub("%.", "%%.") .. ":(%d+): (.*)$")
  if line then
    return tonumber(line), rest
  end
  return nil, message
end

-- The traceback without the lines for this file and the xpcall that it uses.
local function traceback(message)
  local lines = {}
  for line in debug.traceback(message, 3):gmatch("[^\n]+") do
    if not line:find(this_file, 1, true) and not line:find("'xpcall'", 1, true) then
      lines[#lines + 1] = line
    end
  end
  return table.concat(lines, "\n")
end

local function report_syntax_error(message)
  local raw = "lua: " .. message
  io.stderr:write(raw, "\n")
  local line, text = split_message(message)
  send("error_raised", "syntax", line, "", text, "file", MAIN, "raw", raw)
end

-- This runs where the error happened, so the stack is still there to read.
local function report_runtime_error(message)
  local stack = {}
  local level = 2
  while true do
    local info = debug.getinfo(level, "Sln")
    if not info then
      break
    end
    if info.source == SOURCE and info.currentline > 0 then
      stack[#stack + 1] = { line = info.currentline, name = info.what == "main" and "" or info.name or "" }
    end
    level = level + 1
  end

  local raw = "lua: " .. traceback(tostring(message))
  io.stderr:write(raw, "\n")
  local _, text = split_message(message)
  send("error_raised", "runtime", stack[1] and stack[1].line, "", text, "file", MAIN, "raw", raw)
  for _, frame in ipairs(stack) do
    send("error_frame_added", frame.line, MAIN, frame.name)
  end
  return message
end

local compiled = assert(io.open("main.lua")):read("a")
local chunk, message = load(compiled, SOURCE)
if not chunk then
  report_syntax_error(message)
  os.exit(1)
end

arg = { [0] = MAIN }
if not xpcall(chunk, report_runtime_error) then
  os.exit(1)
end
