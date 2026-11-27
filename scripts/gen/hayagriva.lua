-- bibliography: Hayagriva -> CSL JSON

local u = require("gen.util")
local t = require("gen.csl_tables")
local v = require("gen.csl_values")
local fail, is_dict, is_list, sorted_keys, contains = u.fail, u.is_dict, u.is_list, u.sorted_keys, u.contains
local top_level_keys = require("gen.data").top_level_keys
local HAYAGRIVA_FIELDS, DEFAULT_PARENT, HAYAGRIVA_TYPES = t.HAYAGRIVA_FIELDS, t.DEFAULT_PARENT, t.HAYAGRIVA_TYPES
local CSL_TYPES, ARTICLE_BY_PARENT, EVENT_TYPES = t.CSL_TYPES, t.ARTICLE_BY_PARENT, t.EVENT_TYPES
local ROLE_VARIABLES, SERIAL_VARIABLES = t.ROLE_VARIABLES, t.SERIAL_VARIABLES
local SIMPLE_FIELDS, CONTAINER_TITLES = t.SIMPLE_FIELDS, t.CONTAINER_TITLES
local text_of, formattable, person_names, csl_date = v.text_of, v.formattable, v.person_names, v.csl_date

local M = {}

local function csl_item(item) return is_dict(item) and item.id ~= nil and item.type ~= nil end

local function all_csl_items(list)
  if not is_list(list) then return false end
  for _, item in ipairs(list) do if not csl_item(item) then return false end end
  return true
end

-- tell Hayagriva (key -> entry mapping) from CSL YAML (item sequence)
local function classify_yaml(data, name)
  if is_list(data) then
    if all_csl_items(data) then return "csl" end
    fail(name .. ": a top-level list must hold CSL items with `id` and `type`")
  end
  if is_dict(data) then
    if is_list(data.references) then
      if all_csl_items(data.references) then return "csl" end
      fail(name .. ": `references` must hold CSL items with `id` and `type`")
    end
    local all_tables = true
    for _, v in pairs(data) do if not is_dict(v) then all_tables = false end end
    if all_tables then return "hayagriva" end
    if csl_item(data) then
      fail(name .. ": a single CSL item must be wrapped in a list or `references:`")
    end
  end
  fail(name .. ": neither Hayagriva (mapping of key -> entry) nor CSL YAML (list or `references:` of items)")
end

local function entry_type(entry, parent_of, where)
  local raw = entry.type
  local kind = raw ~= nil and text_of(raw):lower() or (DEFAULT_PARENT[parent_of or ""] or "misc")
  if not HAYAGRIVA_TYPES[kind] then
    fail(where .. ": type `" .. tostring(raw) .. "` is not a Hayagriva entry type")
  end
  return kind
end

local function check_fields(entry, where)
  for _, field in ipairs(sorted_keys(entry)) do
    if not HAYAGRIVA_FIELDS[field] then fail(where .. ": unknown field `" .. field .. "`") end
  end
end

-- flatten the parent tree into { depth, entry, type }, nearest first
local function parents_of(entry, kind, where)
  local out = {}
  local raw = entry.parent
  if raw == nil then return out end
  for _, parent in ipairs(is_list(raw) and raw or { raw }) do
    if not is_dict(parent) then fail(where .. ": `parent` must be an entry or a list of entries") end
    check_fields(parent, where .. ", parent")
    local ptype = entry_type(parent, kind, where .. ", parent")
    out[#out + 1] = { 0, parent, ptype }
    for _, nested in ipairs(parents_of(parent, ptype, where .. ", parent")) do
      out[#out + 1] = { nested[1] + 1, nested[2], nested[3] }
    end
  end
  return out
end

local function append_all(list, extra) for _, x in ipairs(extra) do list[#list + 1] = x end end

-- translate the fields of one entry; parents name their title and authors differently
local function map_fields(entry, kind, where, parent_depth)
  local out = {}
  local is_parent = parent_depth ~= nil
  for _, field in ipairs(sorted_keys(entry)) do
    local value = entry[field]
    local w = where .. ", field `" .. field .. "`"
    if field == "type" or field == "parent" then
      -- handled elsewhere
    elseif field == "title" then
      local text, short = formattable(value, w)
      local var
      if not is_parent then var = "title"
      elseif EVENT_TYPES[kind] then var = "event-title"
      else var = parent_depth == 0 and "container-title" or "collection-title" end
      out[var] = text
      if short and short ~= "" then out[var .. "-short"] = short end
    elseif field == "author" then
      out[is_parent and "container-author" or "author"] = person_names(value, w)
    elseif field == "editor" then
      out.editor = person_names(value, w)
    elseif field == "affiliated" then
      local groups = is_list(value) and value or { value }
      for _, item in ipairs(groups) do
        for _, group in ipairs(is_list(item) and item or { item }) do
          if not is_dict(group) or group.role == nil or group.names == nil then
            fail(w .. ": each item needs `role` and `names`")
          end
          local role = text_of(group.role):lower():gsub("[-_ ]", "")
          if not ROLE_VARIABLES[role] then fail(w .. ": unknown role `" .. tostring(group.role) .. "`") end
          local var = ROLE_VARIABLES[role]
          out[var] = out[var] or {}
          append_all(out[var], person_names(group.names, w))
        end
      end
    elseif field == "date" then
      out.issued = csl_date(value, w)
    elseif field == "publisher" then
      if is_dict(value) and value.name ~= nil then
        out.publisher = (formattable(value.name, w))
        if value.location ~= nil then out["publisher-place"] = (formattable(value.location, w)) end
      else
        out.publisher = (formattable(value, w))
      end
    elseif field == "location" then
      out[EVENT_TYPES[kind] and "event-place" or "publisher-place"] = (formattable(value, w))
    elseif field == "organization" then
      out._organization = (formattable(value, w))
    elseif field == "url" then
      if is_dict(value) then
        out.URL = text_of(value.value)
        if value.date ~= nil then out.accessed = csl_date(value.date, w) end
      else
        out.URL = text_of(value)
      end
    elseif field == "serial-number" then
      if is_dict(value) then
        for _, scheme in ipairs(sorted_keys(value)) do
          local number = value[scheme]
          local lower = tostring(scheme):lower()
          if lower == "arxiv" then
            out.number = text_of(number)
            out._arxiv = text_of(number)
          elseif SERIAL_VARIABLES[lower] then
            -- an explicit `serial` never overwrites the arXiv number
            if not (lower == "serial" and out._arxiv) then out[SERIAL_VARIABLES[lower]] = text_of(number) end
          else
            fail(w .. ": unknown serial number scheme `" .. lower .. "`")
          end
        end
      else
        out.number = text_of(value)
      end
    else
      out[SIMPLE_FIELDS[field]] = (formattable(value, w))
    end
  end
  return out
end

local function csl_type(kind, parent_types)
  if kind == "article" then
    for _, ptype in ipairs(parent_types) do
      if ARTICLE_BY_PARENT[ptype] then return ARTICLE_BY_PARENT[ptype] end
    end
  end
  if kind == "entry" and contains(parent_types, "reference") then return "entry-encyclopedia" end
  return CSL_TYPES[kind]
end

local function convert_entry(key, entry, name)
  local where = name .. ": entry `" .. key .. "`"
  if not is_dict(entry) then fail(where .. ": must be a mapping of fields") end
  check_fields(entry, where)
  local kind = entry_type(entry, nil, where)
  local parents = parents_of(entry, kind, where)
  local ptypes = {}
  for _, p in ipairs(parents) do ptypes[#ptypes + 1] = p[3] end
  local item = { id = key, type = csl_type(kind, ptypes) }
  for k, v in pairs(map_fields(entry, kind, where, nil)) do item[k] = v end
  for _, p in ipairs(parents) do
    local mapped = map_fields(p[2], p[3], where .. ", parent", p[1])
    for _, var in ipairs(sorted_keys(mapped)) do
      local target = var
      if contains(CONTAINER_TITLES, var) and item[var] ~= nil then
        for _, free in ipairs(CONTAINER_TITLES) do
          if item[free] == nil then target = free; break end
        end
      end
      if item[target] == nil then item[target] = mapped[var] end
    end
  end
  -- the closest publisher-ish metadata wins; organizations stand in for it
  local organization = item._organization
  item._organization = nil
  if organization and organization ~= "" then
    if item.publisher == nil then item.publisher = organization end
    if item.publisher ~= organization then item.authority = organization end
  end
  local arxiv = item._arxiv
  item._arxiv = nil
  if arxiv and arxiv ~= "" and item.URL == nil then item.URL = "https://arxiv.org/abs/" .. arxiv end
  return item
end

-- convert a Hayagriva mapping of key -> entry into CSL JSON items, in file order
local function hayagriva_to_csl(data, name, text)
  if classify_yaml(data, name) ~= "hayagriva" then fail(name .. ": not a Hayagriva file") end
  local order, seen = {}, {}
  for _, k in ipairs(text and top_level_keys(text) or {}) do
    if data[k] ~= nil and not seen[k] then seen[k] = true; order[#order + 1] = k end
  end
  for _, k in ipairs(sorted_keys(data)) do
    if not seen[k] then seen[k] = true; order[#order + 1] = k end
  end
  local items = {}
  for _, key in ipairs(order) do items[#items + 1] = convert_entry(tostring(key), data[key], name) end
  return items
end

M.classify_yaml, M.convert_entry, M.hayagriva_to_csl = classify_yaml, convert_entry, hayagriva_to_csl

return M
