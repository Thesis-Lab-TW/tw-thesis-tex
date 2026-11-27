-- Hayagriva field values to CSL: formattable strings, names and dates

local u = require("gen.util")
local fail, is_dict, is_list = u.fail, u.is_dict, u.is_list
local split, split_words, trim = u.split, u.split_words, u.trim

local M = {}

local function text_of(v) return trim(tostring(v)) end

-- a formattable string is plain text or `{value, short, verbatim}`
local function formattable(value, where)
  if is_dict(value) then
    if value.value == nil then fail(where .. ": a formattable string needs `value`") end
    return text_of(value.value), (value.short ~= nil and text_of(value.short) or nil)
  end
  return text_of(value), nil
end

local function first_char_is_lower(word)
  local first = word:match(utf8.charpattern)
  return first ~= nil and first:match("^%l$") ~= nil
end

-- `Family, Given`, `prefix Family, Suffix, Given` or the mapping form
local function person_name(person, where)
  if is_dict(person) then
    if person.name == nil then fail(where .. ": a person mapping needs `name`") end
    if person.alias ~= nil then return { literal = text_of(person.alias) } end  -- CSL has no alias
    local out = { family = text_of(person.name) }
    if person["given-name"] ~= nil then out.given = text_of(person["given-name"]) end
    if person.prefix ~= nil then out["non-dropping-particle"] = text_of(person.prefix) end
    if person.suffix ~= nil then out.suffix = text_of(person.suffix) end
    return out
  end
  local parts = {}
  for _, p in ipairs(split(text_of(person), ",")) do parts[#parts + 1] = trim(p) end
  if #parts == 1 then return { literal = parts[1] } end
  if #parts > 3 then fail(where .. ": `" .. tostring(person) .. "` has too many commas for a name") end
  local words = split_words(parts[1])
  local lead = 0
  while lead < #words - 1 and first_char_is_lower(words[lead + 1]) do lead = lead + 1 end
  local out = { family = table.concat(words, " ", lead + 1), given = parts[#parts] }
  if lead > 0 then out["non-dropping-particle"] = table.concat(words, " ", 1, lead) end
  if #parts == 3 then out.suffix = parts[2] end
  return out
end

local function person_names(value, where)
  local items = is_list(value) and value or { value }
  local out = {}
  for _, p in ipairs(items) do out[#out + 1] = person_name(p, where) end
  return out
end

local function csl_date(value, where)
  local parts
  if type(value) == "number" then
    parts = { value }
  else
    local s = text_of(value)
    local y, m, d = s:match("^(%-?%d%d%d%d)%-(%d%d)%-(%d%d)T")   -- a YAML timestamp
    if y then
      parts = { tonumber(y), tonumber(m), tonumber(d) }
    else
      y, m, d = s:match("^(%-?%d%d%d%d)%-?(%d?%d?)%-?(%d?%d?)$")
      if not y or (m ~= "" and #m ~= 2) or (d ~= "" and #d ~= 2) or (m == "" and d ~= "")
          or (s:find("%-", 2) and not s:match("^%-?%d%d%d%d%-%d%d") ) then
        fail(where .. ": `" .. s .. "` is not an ISO date (YYYY, YYYY-MM or YYYY-MM-DD)")
      end
      parts = { tonumber(y) }
      if m ~= "" then parts[2] = tonumber(m) end
      if d ~= "" then parts[3] = tonumber(d) end
    end
  end
  return { ["date-parts"] = { parts } }
end

M.text_of, M.formattable, M.person_name, M.person_names, M.csl_date =
  text_of, formattable, person_name, person_names, csl_date

return M
