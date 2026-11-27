-- bibliography resources: the files `\addbibresource` loads

local u = require("gen.util")
local d = require("gen.data")
local h = require("gen.hayagriva")
local fail, is_dict, is_file, read_file = u.fail, u.is_dict, u.is_file, u.read_file
local mkdir_p, write_if_changed, stem = u.mkdir_p, u.write_if_changed, u.stem
local json_decode, json_encode, parse_yaml = d.json_decode, d.json_encode, d.parse_yaml
local classify_yaml, hayagriva_to_csl = h.classify_yaml, h.hayagriva_to_csl

local M = {}

local function csl_ids(items)
  if is_dict(items) then items = items.references or {} end
  local ids = {}
  for _, i in ipairs(items) do
    if is_dict(i) and i.id ~= nil then ids[#ids + 1] = tostring(i.id) end
  end
  return ids
end

local function bib_keys(text)
  local keys = {}
  for kind, key in text:gmatch("@(%w+)%s*[{(]%s*([^,%s{}()]+)%s*,") do
    kind = kind:lower()
    if kind ~= "comment" and kind ~= "string" and kind ~= "preamble" then keys[#keys + 1] = key end
  end
  return keys
end

-- the files `\addbibresource` should load, in the order given: .bib, CSL JSON and
-- CSL YAML pass through, Hayagriva YAML becomes CSL JSON inside `build_dir`
local function prepare_resources(paths, build_dir)
  local out, seen = {}, {}
  for index, path in ipairs(paths) do
    if not is_file(path) then fail("bibliography.path: " .. path .. " not found") end
    local suffix = (path:match("(%.[^./]+)$") or ""):lower()
    local text = read_file(path)
    local kind, ids, result
    if suffix == ".bib" then
      kind, result, ids = "bib", path, bib_keys(text)
    elseif suffix == ".json" then
      kind, result = "json", path
      ids = csl_ids(json_decode(text, path))
    elseif suffix == ".yml" or suffix == ".yaml" then
      local data = parse_yaml(text, path)
      kind = classify_yaml(data, path)
      if kind == "hayagriva" then
        result = string.format("%s/%02d-%s.json", build_dir, index - 1, stem(path))
        local json = json_encode(hayagriva_to_csl(data, path, text)) .. "\n"
        mkdir_p(build_dir)
        write_if_changed(result, json)   -- keep the mtime when unchanged
        ids = {}
        for k in pairs(data) do ids[#ids + 1] = tostring(k) end
      else
        result = path
        ids = csl_ids(data)
      end
    else
      fail("bibliography.path: " .. path .. " must be .bib, a Hayagriva/CSL .yml/.yaml, or CSL .json")
    end
    for _, key in ipairs(ids) do
      if seen[key] and seen[key] ~= path then
        fail("citation key `" .. key .. "` is defined in both " .. seen[key] .. " and " .. path)
      end
      seen[key] = seen[key] or path
    end
    out[#out + 1] = result
  end
  return out
end

M.csl_ids, M.bib_keys, M.prepare_resources = csl_ids, bib_keys, prepare_resources

return M
