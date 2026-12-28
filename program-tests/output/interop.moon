calls = assert io.open os.getenv("INTEROP_CALLS"), "w"
replies = assert io.open os.getenv("INTEROP_REPLIES"), "r"

-- The build compiles main.moon so that each line of the Lua is the same line of the MoonScript.
caller_line = ->
  level = 3
  while true
    info = debug.getinfo level, "Sl"
    return 0 unless info
    return info.currentline if info.source\match("^@[./]*main%.%a+$") and info.currentline > 0
    level += 1

exec = (name, ...) ->
  fields = { name, tostring caller_line! }
  fields[#fields + 1] = tostring argument for argument in *{ ... }
  calls\write table.concat(fields, "\t"), "\n"
  calls\flush!

  reply = replies\read("l") or ""
  status, value = reply\match "^([^\t]*)\t?(.*)$"
  os.exit 0 if status == "done"
  os.exit 1 if status != "ok"
  value

exec "program_started"

{ :exec }
