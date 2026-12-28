-- bin/run-program.sh loads this with "lua -l stdout_per_line" before main.lua.
-- It sends each print to the caller as a stdout_written event, with the line
-- of main.moon that printed it, in place of the program's output.
-- bin/run-program.sh loads the compiled main.lua under the name main.moon, and
-- moonc --correlate keeps each statement on its line.

local calls_path = os.getenv("INTEROP_CALLS")
if not calls_path then
  return
end

local calls = assert(io.open(calls_path, "w"))
local stdout = io.stdout
local file_methods = getmetatable(stdout).__index
local write = file_methods.write

local escapes = { ["\\"] = "\\\\", ["\t"] = "\\t", ["\n"] = "\\n", ["\r"] = "\\r" }

local function line()
  local level = 3
  while true do
    local info = debug.getinfo(level, "Sl")
    if not info then
      return ""
    end
    if info.source == "@main.moon" and info.currentline > 0 then
      return tostring(info.currentline)
    end
    level = level + 1
  end
end

local function send(text)
  if text ~= "" then
    write(calls, "@stdout_written\t" .. line() .. "\t" .. text:gsub("[\\\t\n\r]", escapes) .. "\n")
    calls:flush()
  end
end

-- io.write and file:write take strings and numbers, and write a float with
-- "%.14g", so 1.0 is written as "1".
local function written(...)
  local parts = {}
  for i = 1, select("#", ...) do
    local value = select(i, ...)
    if math.type(value) == "float" then
      parts[i] = string.format("%.14g", value)
    elseif type(value) == "number" or type(value) == "string" then
      parts[i] = tostring(value)
    else
      error(("bad argument #%d to 'write' (string expected, got %s)"):format(i, type(value)), 3)
    end
  end
  return table.concat(parts)
end

function print(...)
  local parts = {}
  for i = 1, select("#", ...) do
    parts[i] = tostring((select(i, ...)))
  end
  send(table.concat(parts, "\t") .. "\n")
end

local io_write = io.write
function io.write(...)
  if io.output() ~= stdout then
    return io_write(...)
  end
  send(written(...))
  return stdout
end

function file_methods.write(file, ...)
  if file ~= stdout then
    return write(file, ...)
  end
  send(written(...))
  return stdout
end
