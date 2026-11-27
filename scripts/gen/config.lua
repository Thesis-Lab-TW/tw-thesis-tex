-- configuration: merge default <- school <- config.yml and reject unknown keys

local u = require("gen.util")
local read_yaml = require("gen.data").read_yaml
local fail, is_dict, is_file, sorted_keys = u.fail, u.is_dict, u.is_file, u.sorted_keys
local set, copy, basename = u.set, u.copy, u.basename

local M = {}

-- the template root and the folders under it, set by `configure`
local paths = {}
M.paths = paths

local function configure(root)
  paths.root = root
  paths.schools = root .. "/schools"
  paths.i18n = root .. "/i18n"
  paths.build = root .. "/.tw-thesis-build"
end

local SCHOOL_KEYS = { "university", "university-en" }
local THESIS_KEYS = {
  "school", "title", "title-en", "author", "author-en", "id", "advisor",
  "advisor-en", "college", "college-en", "institute", "institute-en",
  "degree", "degree-en", "type", "type-en", "date", "oral-date",
  "keywords", "keywords-en",
}

local function merge(base, over)
  local out = copy(base)
  for k, v in pairs(over) do
    local old = base[k]
    if is_dict(v) and is_dict(old) then out[k] = merge(old, v) else out[k] = copy(v) end
  end
  return out
end

-- every key in `over` must exist in `schema`, recursively
local function check(over, schema, file, extra, prefix)
  prefix = prefix or ""
  for _, k in ipairs(sorted_keys(over)) do
    local v = over[k]
    local name = prefix .. k
    if not (prefix == "" and extra[k]) then
      if schema[k] == nil then fail(file .. ": unknown key `" .. name .. "` (see schools/default.yml)") end
      local s = schema[k]
      if is_dict(s) then
        if not is_dict(v) then fail(file .. ": `" .. name .. "` must be a table of keys") end
        check(v, s, file, {}, name .. ".")
      elseif is_dict(v) then
        fail(file .. ": `" .. name .. "` must be a single value, not a table")
      end
    end
  end
end

-- i18n/en.yml's keys become `xxx-en` beside i18n/zh.yml's `xxx`
local function i18n_strings()
  local zh = read_yaml(paths.i18n .. "/zh.yml").strings
  local en = read_yaml(paths.i18n .. "/en.yml").strings
  for k, v in pairs(en) do zh[k .. "-en"] = v end
  return zh
end

local function load_config(config)
  local base = read_yaml(paths.schools .. "/default.yml")
  base.strings = merge(base.strings, i18n_strings())
  local user = read_yaml(config)
  local extra = set(THESIS_KEYS)
  for _, k in ipairs(SCHOOL_KEYS) do extra[k] = true end
  check(user, base, basename(config), extra)
  local cfg = base
  if user.school ~= nil then
    local file = paths.schools .. "/" .. tostring(user.school) .. ".yml"
    if not is_file(file) then
      fail(basename(config) .. ": no such school `" .. tostring(user.school) .. "` (no schools/" .. basename(file) .. ")")
    end
    local school = read_yaml(file)
    check(school, base, "schools/" .. basename(file), set(SCHOOL_KEYS))
    for _, k in ipairs(SCHOOL_KEYS) do
      if school[k] == nil then fail("schools/" .. basename(file) .. ": missing required key `" .. k .. "`") end
    end
    cfg = merge(cfg, school)
  end
  cfg = merge(cfg, user)
  for _, k in ipairs(THESIS_KEYS) do
    if k ~= "school" and cfg[k] == nil then
      fail(basename(config) .. ": missing key `" .. k .. "` (see the example config.yml)")
    end
  end
  return cfg
end

M.SCHOOL_KEYS, M.THESIS_KEYS = SCHOOL_KEYS, THESIS_KEYS
M.configure, M.merge, M.check, M.load_config = configure, merge, check, load_config

return M
