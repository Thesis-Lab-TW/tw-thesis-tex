#!/usr/bin/env texlua
-- config.yml + schools/<school>.yml + schools/default.yml -> .tw-thesis-config.tex
--
-- LaTeX cannot read YAML, so this does what lib/config.typ does in the Typst
-- template: merge the three layers (default <- school <- config.yml), reject
-- unknown keys, fill the {placeholders}, turn units into TeX lengths, and write
-- the result as `\twcfg{key}{value}` definitions that tw-thesis.cls reads back
-- with `\twget{key}`. It also prepares the bibliography: BibTeX, CSL JSON and
-- CSL YAML pass through to citeproc-lua, Hayagriva YAML becomes CSL JSON.
--
-- It runs on texlua, which every TeX distribution ships, so nothing but TeX
-- (and the lua-tinyyaml package that citation-style-language needs anyway) has
-- to be installed:
--
--     texlua scripts/gen.lua [config.yml] [-o .tw-thesis-config.tex]

if kpse and kpse.set_program_name then kpse.set_program_name("texlua") end

-- the modules live in scripts/gen/ beside this file, wherever it is run from;
-- texlua's kpse searcher ignores package.path, so gen.* gets its own searcher
local here = debug.getinfo(1, "S").source:match("^@(.*)$") or "scripts/gen.lua"
local here_dir = here:match("^(.*)/[^/]*$") or "."
table.insert(package.searchers, 2, function(name)
  if name:sub(1, 4) ~= "gen." then return nil end
  local file = here_dir .. "/" .. name:gsub("%.", "/") .. ".lua"
  local chunk, err = loadfile(file)
  if not chunk then return "\n\t" .. tostring(err) end
  return chunk, file
end)

local u = require("gen.util")
local data = require("gen.data")
local hayagriva = require("gen.hayagriva")
local resources_mod = require("gen.resources")
local config_mod = require("gen.config")
local values = require("gen.values")
local derive = require("gen.derive")
local render = require("gen.render").render

local fail, is_file, ends_with, mkdir_p = u.fail, u.is_file, u.ends_with, u.mkdir_p
local write_if_changed, absolute, dirname = u.write_if_changed, u.absolute, u.dirname
local paths, configure, load_config = config_mod.paths, config_mod.configure, config_mod.load_config
local bibliography_sources, prepare_resources = values.bibliography_sources, resources_mod.prepare_resources

local gen = {}
gen.NULL = u.NULL

-- --------------------------------------------------------------------------
-- entry point
-- --------------------------------------------------------------------------

local function run(config, out_path)
  local cfg = load_config(config)
  local sources = bibliography_sources(cfg)
  derive(cfg)   -- validate everything before touching the build directory
  local absolute_sources = {}
  for _, p in ipairs(sources) do absolute_sources[#absolute_sources + 1] = paths.root .. "/" .. p end
  local prepared = prepare_resources(absolute_sources, paths.build)
  local resources = {}
  for _, p in ipairs(prepared) do
    resources[#resources + 1] = p:sub(1, #paths.root + 1) == paths.root .. "/" and p:sub(#paths.root + 2) or p
  end
  local style = cfg.bibliography.style
  if ends_with(style, ".csl") then
    local file = style:gsub("^/+", "")
    if not is_file(paths.root .. "/" .. file) then fail("bibliography.style: " .. paths.root .. "/" .. file .. " not found") end
  end
  local out = render(cfg, resources)
  mkdir_p(dirname(out_path))
  write_if_changed(out_path, out)
end

gen.configure, gen.run, gen.load = configure, run, load_config
gen.derive, gen.render, gen.tex, gen.num = derive, render, values.tex, values.num
gen.hayagriva_to_csl, gen.classify_yaml = hayagriva.hayagriva_to_csl, hayagriva.classify_yaml
gen.prepare_resources = prepare_resources
gen.json_encode, gen.parse_yaml = data.json_encode, data.parse_yaml

local function main(argv)
  local script_dir = absolute(dirname(argv[0] or "scripts/gen.lua"))
  configure(dirname(script_dir))
  local config, out_path = paths.root .. "/config.yml", paths.root .. "/.tw-thesis-config.tex"
  local i = 1
  while argv[i] do
    if argv[i] == "-o" or argv[i] == "--out" then
      out_path = absolute(argv[i + 1] or fail("-o needs a path")); i = i + 2
    else
      config = absolute(argv[i]); i = i + 1
    end
  end
  local ok, err = pcall(run, config, out_path)
  if not ok then
    if type(err) == "table" and err.config_error then
      io.stderr:write("error: ", err.config_error, "\n")
      os.exit(1)
    end
    error(err, 0)
  end
end

-- run as a script, or `require` it from the tests
if arg and arg[0] and arg[0]:match("gen%.lua$") then
  main(arg)
end

return gen
