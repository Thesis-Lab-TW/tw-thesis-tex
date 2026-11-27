-- small helpers shared by every gen module: predicates, strings, files and paths

local lfs = require("lfs")

local M = {}

-- YAML `~` (and `null`) read as this, so a key can be present and empty
local NULL = setmetatable({}, { __tostring = function() return "null" end })

local function fail(message) error({ config_error = message }, 0) end

local function is_null(v) return v == nil or v == NULL end
local function is_table(v) return type(v) == "table" and v ~= NULL end
local function is_list(v) return is_table(v) and v[1] ~= nil end
local function is_dict(v) return is_table(v) and v[1] == nil and next(v) ~= nil end

local function sorted_keys(t)
  local keys = {}
  for k in pairs(t) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  return keys
end

local function contains(list, value)
  for _, v in ipairs(list) do if v == value then return true end end
  return false
end

local function set(list)
  local s = {}
  for _, v in ipairs(list) do s[v] = true end
  return s
end

local function split(s, sep)
  local out, from = {}, 1
  while true do
    local a, b = s:find(sep, from, true)
    if not a then out[#out + 1] = s:sub(from); return out end
    out[#out + 1] = s:sub(from, a - 1)
    from = b + 1
  end
end

local function split_words(s)
  local out = {}
  for w in s:gmatch("%S+") do out[#out + 1] = w end
  return out
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function rstrip(s) return (s:gsub("%s+$", "")) end

local function replace_plain(s, old, new)
  local out, from = {}, 1
  while true do
    local a, b = s:find(old, from, true)
    if not a then out[#out + 1] = s:sub(from); break end
    out[#out + 1] = s:sub(from, a - 1)
    out[#out + 1] = new
    from = b + 1
  end
  return table.concat(out)
end

local function ends_with(s, suffix) return suffix == "" or s:sub(-#suffix) == suffix end

local function copy(v)
  if not is_table(v) then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

local function read_file(path)
  local f, err = io.open(path, "rb")
  if not f then return nil, err end
  local s = f:read("a")
  f:close()
  return s
end

local function write_file(path, text)
  local f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
end

-- keep the old file (and its mtime) when nothing changed, so builds stay quiet
local function write_if_changed(path, text)
  if read_file(path) == text then return end
  write_file(path, text)
end

local function mkdir_p(path)
  local built = path:sub(1, 1) == "/" and "/" or ""
  for part in path:gmatch("[^/]+") do
    built = built .. part
    if not lfs.attributes(built) then lfs.mkdir(built) end
    built = built .. "/"
  end
end

local function is_file(path)
  local a = lfs.attributes(path)
  return a ~= nil and a.mode == "file"
end

local function normalize_path(path)
  local parts = {}
  for part in path:gmatch("[^/]+") do
    if part == ".." and #parts > 0 and parts[#parts] ~= ".." then parts[#parts] = nil
    elseif part ~= "." then parts[#parts + 1] = part end
  end
  return (path:sub(1, 1) == "/" and "/" or "") .. table.concat(parts, "/")
end

local function absolute(path)
  if path:sub(1, 1) ~= "/" then path = lfs.currentdir() .. "/" .. path end
  return normalize_path(path)
end

local function dirname(path) return path:match("^(.*)/[^/]*$") or "." end
local function basename(path) return path:match("([^/]*)$") end
local function stem(path) return (basename(path):gsub("%.[^.]*$", "")) end

M.NULL, M.fail = NULL, fail
M.is_null, M.is_table, M.is_list, M.is_dict = is_null, is_table, is_list, is_dict
M.sorted_keys, M.contains, M.set = sorted_keys, contains, set
M.split, M.split_words, M.trim, M.rstrip = split, split_words, trim, rstrip
M.replace_plain, M.ends_with, M.copy = replace_plain, ends_with, copy
M.read_file, M.write_file, M.write_if_changed = read_file, write_file, write_if_changed
M.mkdir_p, M.is_file, M.normalize_path, M.absolute = mkdir_p, is_file, normalize_path, absolute
M.dirname, M.basename, M.stem = dirname, basename, stem

return M
