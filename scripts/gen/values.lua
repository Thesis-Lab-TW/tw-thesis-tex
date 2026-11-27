-- value helpers: numbers, TeX escaping, placeholders, numbering and dates

local u = require("gen.util")
local fail, sorted_keys, split, rstrip = u.fail, u.sorted_keys, u.split, u.rstrip
local replace_plain, ends_with = u.replace_plain, u.ends_with

local M = {}

local function num(x)
  local n = tonumber(x)
  if n == nil then fail("expected a number, got `" .. tostring(x) .. "`") end
  local s = string.format("%.4f", n)
  s = s:gsub("0+$", ""):gsub("%.$", "")
  return s
end

local function em_to_pt(em, size) return num(tonumber(em) * tonumber(size)) .. "pt" end

local TEX_SPECIALS = {
  ["\\"] = "\\textbackslash{}", ["{"] = "\\{", ["}"] = "\\}", ["#"] = "\\#", ["$"] = "\\$",
  ["%"] = "\\%", ["&"] = "\\&", ["_"] = "\\_", ["^"] = "\\^{}",
}

-- escape plain text for TeX; `~` is a hair gap in a title (`spread`) and a
-- non-breaking space elsewhere, a newline becomes a line break
local function tex(s, spread)
  local out = {}
  for ch in tostring(s):gmatch(utf8.charpattern) do
    if ch == "~" then out[#out + 1] = spread and "\\twspread{}" or "\\nobreakspace{}"
    elseif ch == "\n" then out[#out + 1] = "\\\\ "
    else out[#out + 1] = TEX_SPECIALS[ch] or ch end
  end
  return rstrip(table.concat(out))
end

local function fill(template, vars)
  for _, k in ipairs(sorted_keys(vars)) do
    template = replace_plain(template, "{" .. k .. "}", tostring(vars[k]))
  end
  return template
end

-- escape everything but the {C}/{S}/{B} placeholders
local function tex_keep_macros(s)
  local out, pos = {}, 1
  local function text(piece) out[#out + 1] = tex(piece) .. piece:sub(#rstrip(piece) + 1) end
  while true do
    local a, b = s:find("{[CSB]}", pos)
    if not a then text(s:sub(pos)); break end
    text(s:sub(pos, a - 1))
    out[#out + 1] = s:sub(a, b)
    pos = b + 1
  end
  return table.concat(out)
end

-- "第{C}章" -> 第\twcrC{}章; "C.S.B" is shorthand for "{C}.{S}.{B}"
local function cross_ref_format(template)
  local all = true
  for _, t in ipairs(split(template, ".")) do if t ~= "C" and t ~= "S" and t ~= "B" then all = false end end
  if all then
    local parts = {}
    for _, t in ipairs(split(template, ".")) do parts[#parts + 1] = "{" .. t .. "}" end
    template = table.concat(parts, ".")
  end
  return (tex_keep_macros(template):gsub("{([CSB])}", "\\twcr%1{}"))
end

local NUMBERING = {
  ["1"] = "arabic", a = "alph", A = "Alph", i = "roman", I = "Roman", ["*"] = "fnsymbol", ["一"] = "zhnumber",
}
local NUMBERING_ORDER = { "1", "a", "A", "i", "I", "*", "一" }

local function numbering(pattern, what)
  if NUMBERING[pattern] == nil then
    fail(what .. ": expected one of " .. table.concat(NUMBERING_ORDER, " ") .. ", got `" .. tostring(pattern) .. "`")
  end
  return NUMBERING[pattern]
end

local function numbering_page(pattern)
  return ({ ["1"] = "arabic", i = "roman", I = "Roman", a = "alph", A = "Alph" })[pattern] or "arabic"
end

local function parse_date(s)
  local parts = split(tostring(s), "-")
  if #parts ~= 3 then fail("date must be YYYY-MM-DD, got `" .. tostring(s) .. "`") end
  for i, x in ipairs(parts) do if x:match("^%d+$") then parts[i] = math.tointeger(tonumber(x)) end end
  return { year = parts[1], month = parts[2], day = parts[3] }
end

local function pad2(v) return math.type(v) == "integer" and string.format("%02d", v) or tostring(v) end

-- a built-in CSL style name: lowercase words joined by single hyphens
local function builtin_style_name(s)
  return s:match("^[a-z0-9%-]+$") ~= nil and not s:find("^%-") and not s:find("%-$") and not s:find("%-%-")
end

local function bool(v) return v == true and "1" or "0" end

local function bibliography_sources(cfg)
  local raw = cfg.bibliography.path
  local paths = type(raw) == "string" and { raw } or raw
  local out = {}
  for _, p in ipairs(paths) do
    local lower = p:lower()
    if not (ends_with(lower, ".bib") or ends_with(lower, ".json") or ends_with(lower, ".yml") or ends_with(lower, ".yaml")) then
      fail("bibliography.path: `" .. p .. "` must be .bib, Hayagriva/CSL .yml/.yaml, or CSL .json")
    end
    out[#out + 1] = (p:gsub("^/+", ""))
  end
  return out
end

M.num, M.em_to_pt, M.tex, M.fill, M.tex_keep_macros = num, em_to_pt, tex, fill, tex_keep_macros
M.cross_ref_format, M.numbering, M.numbering_page = cross_ref_format, numbering, numbering_page
M.parse_date, M.pad2, M.builtin_style_name = parse_date, pad2, builtin_style_name
M.bool, M.bibliography_sources = bool, bibliography_sources

return M
