-- bin/build-program.sh pipes moonc's messages into this when a file doesn't
-- compile, and it sends the first error to the caller as data.
-- moonc writes each error as the file's name, a tab, the message, then the
-- line of code and a caret:
--
--   main.moon	failed to parse at line 3, column 7:
--       y = = 2
--           ^
--
--   main.moon	failed to compile: Short-dot syntax must be called within a with block at line 2, column 4:

local calls = os.getenv("INTEROP_CALLS")
if not calls or calls == "" then
  return
end

local function escape(field)
  local escaped = tostring(field):gsub("[\\\t\n\r]", { ["\\"] = "\\\\", ["\t"] = "\\t", ["\n"] = "\\n", ["\r"] = "\\r" })
  return escaped
end

-- Each error starts with a line that has a tab after the file's name.
local errors = {}
for line in io.read("a"):gmatch("[^\n]*") do
  local file, header = line:match("^(%S+%.moon)\t(.*)$")
  if file then
    errors[#errors + 1] = { file = file, header = header, raw = { line } }
  elseif #errors > 0 and line ~= "" then
    table.insert(errors[#errors].raw, line)
  end
end

-- An error in main.moon comes first, because that is the student's file.
local chosen = errors[1]
for _, candidate in ipairs(errors) do
  if candidate.file == "main.moon" then
    chosen = candidate
    break
  end
end
if not chosen then
  return
end

local kind, message, line, column
line, column = chosen.header:match("at line (%d+), column (%d+):$")
if chosen.header:match("^failed to parse") then
  kind, message = "syntax", "failed to parse"
else
  kind = "compile"
  message = chosen.header:match("^failed to compile: (.-) at line %d+, column %d+:$") or chosen.header
end

-- A compile error's column can be on the space before the code it names.
if line and column then
  local number, text = 0, nil
  for source_line in io.lines(chosen.file) do
    number = number + 1
    if number == tonumber(line) then
      text = source_line
      break
    end
  end
  if text then
    local first = text:find("%S", tonumber(column))
    column = first or column
  end
end

local fields = { "@error_raised", kind, line or "", "", message, "file", chosen.file }
if column then
  fields[#fields + 1] = "start_column"
  fields[#fields + 1] = column
end
fields[#fields + 1] = "raw"
fields[#fields + 1] = table.concat(chosen.raw, "\n")
for index = 2, #fields do
  fields[index] = escape(fields[index])
end

local pipe = assert(io.open(calls, "w"))
pipe:write(table.concat(fields, "\t"), "\n")
pipe:close()
