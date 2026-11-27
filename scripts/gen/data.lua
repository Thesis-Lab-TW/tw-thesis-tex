-- YAML and JSON: read config and bibliography files, write CSL JSON

local tinyyaml = require("tinyyaml")
local u = require("gen.util")
local NULL, fail, trim, sorted_keys = u.NULL, u.fail, u.trim, u.sorted_keys
local read_file = u.read_file

local M = {}

-- tinyyaml reads `~` as the string "~" and a date as an object; make both plain
local function normalize(v)
  if v == "~" or v == "null" then return NULL end
  if type(v) == "number" then
    if math.type(v) == "float" and v == math.floor(v) and math.abs(v) < 2 ^ 53 then
      return math.tointeger(v)
    end
    return v
  end
  if type(v) ~= "table" then return v end
  local mt = getmetatable(v)
  if mt and mt.__tostring then
    local text = tostring(v)
    if text == "yaml.null" then return NULL end
    return text   -- a timestamp
  end
  local out = {}
  for k, x in pairs(v) do out[k] = normalize(x) end
  return out
end

local function parse_yaml(text, where)
  local ok, result = pcall(tinyyaml.parse, text)
  if not ok then fail(where .. ": invalid YAML (" .. tostring(result) .. ")") end
  if result == nil then return {} end
  return normalize(result)
end

local function read_yaml(path)
  local text, err = read_file(path)
  if not text then fail("cannot read " .. path .. " (" .. tostring(err) .. ")") end
  return parse_yaml(text, path)
end

-- top-level keys in the order the file lists them (tinyyaml loses the order)
local function top_level_keys(text)
  local keys, seen = {}, {}
  for line in text:gmatch("[^\r\n]+") do
    local key = line:match("^([^%s#%-][^:]*):%s*") or line:match('^"([^"]+)":') or line:match("^'([^']+)':")
    if key then
      key = trim(key):gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
      if not seen[key] then seen[key] = true; keys[#keys + 1] = key end
    end
  end
  return keys
end

local function json_string(s)
  s = s:gsub('[%c"\\]', function(c)
    local named = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t", ["\b"] = "\\b", ["\f"] = "\\f" }
    return named[c] or string.format("\\u%04x", c:byte())
  end)
  return '"' .. s .. '"'
end

-- like Python's json.dumps(indent=2, sort_keys=True, ensure_ascii=False)
local function json_encode(v, indent)
  indent = indent or ""
  if v == NULL or v == nil then return "null" end
  local t = type(v)
  if t == "string" then return json_string(v) end
  if t == "number" then return tostring(v) end
  if t == "boolean" then return tostring(v) end
  local inner = indent .. "  "
  if next(v) == nil then return "[]" end
  local parts = {}
  if v[1] ~= nil then
    for _, x in ipairs(v) do parts[#parts + 1] = inner .. json_encode(x, inner) end
    return "[\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "]"
  end
  for _, k in ipairs(sorted_keys(v)) do
    parts[#parts + 1] = inner .. json_string(tostring(k)) .. ": " .. json_encode(v[k], inner)
  end
  return "{\n" .. table.concat(parts, ",\n") .. "\n" .. indent .. "}"
end

-- a small JSON reader: enough to find the ids in a CSL JSON file
local function json_decode(text, where)
  local pos = 1
  local function err(msg) fail(where .. ": invalid JSON (" .. msg .. " at " .. pos .. ")") end
  local function skip() pos = text:find("%S", pos) or #text + 1 end
  local value
  local function str()
    local out = {}
    pos = pos + 1
    while true do
      local c = text:sub(pos, pos)
      if c == "" then err("unterminated string") end
      if c == '"' then pos = pos + 1; return table.concat(out) end
      if c == "\\" then
        local n = text:sub(pos + 1, pos + 1)
        local map = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f", ["/"] = "/", ["\\"] = "\\", ['"'] = '"' }
        if n == "u" then
          local hex = text:sub(pos + 2, pos + 5)
          if not hex:match("^%x%x%x%x$") then err("bad escape") end
          local cp = tonumber(hex, 16)
          if cp >= 0xD800 and cp < 0xDC00 and text:sub(pos + 6, pos + 7) == "\\u" then
            local low = tonumber(text:sub(pos + 8, pos + 11), 16)
            cp = 0x10000 + (cp - 0xD800) * 0x400 + (low - 0xDC00)
            pos = pos + 6
          end
          out[#out + 1] = utf8.char(cp)
          pos = pos + 6
        else
          if not map[n] then err("bad escape") end
          out[#out + 1] = map[n]
          pos = pos + 2
        end
      else
        out[#out + 1] = c
        pos = pos + 1
      end
    end
  end
  function value()
    skip()
    local c = text:sub(pos, pos)
    if c == "{" then
      local obj = {}
      pos = pos + 1; skip()
      if text:sub(pos, pos) == "}" then pos = pos + 1; return obj end
      while true do
        skip()
        if text:sub(pos, pos) ~= '"' then err("expected a key") end
        local k = str(); skip()
        if text:sub(pos, pos) ~= ":" then err("expected ':'") end
        pos = pos + 1
        obj[k] = value(); skip()
        local d = text:sub(pos, pos); pos = pos + 1
        if d == "}" then return obj end
        if d ~= "," then err("expected ',' or '}'") end
      end
    elseif c == "[" then
      local arr = {}
      pos = pos + 1; skip()
      if text:sub(pos, pos) == "]" then pos = pos + 1; return arr end
      while true do
        arr[#arr + 1] = value(); skip()
        local d = text:sub(pos, pos); pos = pos + 1
        if d == "]" then return arr end
        if d ~= "," then err("expected ',' or ']'") end
      end
    elseif c == '"' then return str()
    elseif text:find("^true", pos) then pos = pos + 4; return true
    elseif text:find("^false", pos) then pos = pos + 5; return false
    elseif text:find("^null", pos) then pos = pos + 4; return NULL
    else
      local num = text:match("^-?%d+%.?%d*[eE]?[+-]?%d*", pos)
      if not num or num == "" then err("unexpected character") end
      pos = pos + #num
      return tonumber(num)
    end
  end
  local result = value()
  skip()
  if pos <= #text then err("trailing text") end
  return result
end

M.normalize, M.parse_yaml, M.read_yaml, M.top_level_keys = normalize, parse_yaml, read_yaml, top_level_keys
M.json_string, M.json_encode, M.json_decode = json_string, json_encode, json_decode

return M
