-- derived values: config turned into the lengths and strings the class reads

local u = require("gen.util")
local x = require("gen.values")
local fail, is_null, is_list, ends_with, replace_plain = u.fail, u.is_null, u.is_list, u.ends_with, u.replace_plain
local num, em_to_pt, tex, fill, cross_ref_format = x.num, x.em_to_pt, x.tex, x.fill, x.cross_ref_format
local numbering, numbering_page, parse_date, pad2 = x.numbering, x.numbering_page, x.parse_date, x.pad2
local builtin_style_name, bool, bibliography_sources = x.builtin_style_name, x.bool, x.bibliography_sources

-- Typst's built-in style names that the CSL repository files (shipped with
-- citation-style-language) spell differently
local CSL_STYLE_IDS = { mla = "modern-language-association", ["chicago-notes"] = "chicago-note-bibliography" }

local function derive(cfg, resources)
  local d = {}
  local l, hd, s = cfg.layout, cfg.layout.heading, cfg.strings
  local zh = l.language == "chinese"
  if l.language ~= "chinese" and l.language ~= "english" then fail("layout.language: expected chinese or english") end

  -- text
  local fs = tonumber(l["font-size"])
  local lh = tonumber(l["line-height"])
  d.fs = num(fs)
  d.ls = num(fs * lh)
  d["fs-small"] = num(fs * 0.9)
  d["ls-small"] = num(fs * 0.9 * lh)
  d["fs-foot"] = num(fs * 0.8)
  d["ls-foot"] = num(fs * 0.8 * lh)
  local indent = l["first-line-indent"]
  if is_null(indent) then indent = zh and 2 or 1.5 end
  d.indent = num(indent) .. "em"
  -- Typst's spacing replaces the leading between paragraphs; LaTeX's parskip adds
  -- to it. `~` follows the line grid, while a number remains an independent
  -- override, so only its excess over normal leading is added.
  local leading = lh - 1
  local paragraph_spacing = is_null(l["par-spacing"]) and leading or tonumber(l["par-spacing"])
  d.parskip = num(math.max(0.0, paragraph_spacing - leading)) .. "em"
  d["title-spread"] = num(l["title-spread"]) .. "em"
  for _, side in ipairs { "top", "bottom", "left", "right" } do d["margin." .. side] = num(l.margin[side]) .. "cm" end

  -- fonts
  for _, key in ipairs { "font-latin", "font-cjk" } do
    local v = l[key]
    d[key] = is_list(v) and v or { v }
  end

  -- headings
  local ALIGN = { left = "\\raggedright", center = "\\centering", right = "\\raggedleft" }
  for i = 1, 4 do
    local size = tonumber(hd.size[i])
    d["heading.size." .. i] = num(size)
    d["heading.lead." .. i] = num(size * tonumber(hd["line-height"]))
    d["heading.above." .. i] = em_to_pt(hd["gap-above"][i], size)
    d["heading.below." .. i] = em_to_pt(hd["gap-below"][i], size)
    d["heading.gap." .. i] = em_to_pt(hd["number-gap"][i], size)
    local a = hd.align[i]
    if not ALIGN[a] then fail("layout.heading.align: expected left, center or right") end
    d["heading.align." .. i] = ALIGN[a]
  end
  d["heading.bold"] = hd.weight == "bold" and "1" or "0"

  -- captions
  for kind, pos in pairs(l["caption-position"]) do
    if pos ~= "top" and pos ~= "bottom" then fail("layout.caption-position." .. kind .. ": expected top or bottom") end
    d["caption." .. kind] = pos
  end

  -- numbering
  d["footnote-style"] = numbering(l["footnote-numbering"], "layout.footnote-numbering")
  d["equation-style"] = numbering(l["equation-numbering"], "layout.equation-numbering")
  d["footnote-per-chapter"] = bool(l["footnote-per-chapter"])
  d["equation-per-chapter"] = bool(l["equation-per-chapter"])
  d["first-line-indent-all"] = bool(l["first-line-indent-all"])
  d.justify = bool(l.justify)

  -- page number
  local pn = cfg["page-number"]
  if pn.position ~= "top" and pn.position ~= "bottom" then fail("page-number.position: expected top or bottom") end
  if pn.align ~= "left" and pn.align ~= "center" and pn.align ~= "right" then
    fail("page-number.align: expected left, center or right")
  end
  d["pn.position"] = pn.position
  d["pn.align"] = ({ left = "L", center = "C", right = "R" })[pn.align]
  if not is_null(pn.format) and pn.format ~= "" then
    local escaped = replace_plain(tex(pn.format), "\\{page\\}", "{page}")
    d["pn.format"] = fill(escaped, { page = "\\thepage{}" })
  else
    d["pn.format"] = ""
  end

  -- cross-ref
  local cr = cfg["cross-ref"]
  local style = not is_null(cr.numbering) and cr.numbering or (zh and "一" or "1")
  d["cr.style"] = numbering(style, "cross-ref.numbering")
  for _, key in ipairs { "chapter", "section", "subsection" } do
    if type(cr[key]) ~= "string" then fail("cross-ref." .. key .. ": expected a string") end
    d["cr." .. key] = cross_ref_format(cr[key])
  end

  -- outline
  local o = cfg.outline
  d["outline.title-size"] = num(o["title-size"])
  d["outline.title-lead"] = num(tonumber(o["title-size"]) * 1.2)
  for i = 1, 3 do d["outline.indent." .. i] = num(tonumber(o.indent) * i) .. "em" end
  d["outline.entry-gap"] = num(o["entry-gap"]) .. "em"
  d["outline.numbering.front"] = numbering_page(o["page-numbering"])
  d["outline.numbering.body"] = numbering_page(o["body-numbering"])

  -- cover geometry
  local cv = cfg.cover
  local cm = cv.margin
  local top = not is_null(cm.top) and cm.top or l.margin.top
  local left = not is_null(cm.left) and cm.left or l.margin.left
  local right = not is_null(cm.right) and cm.right or l.margin.right
  local bottom = not is_null(cm.bottom) and cm.bottom or top   -- mirrors its own top
  for side, v in pairs { top = top, bottom = bottom, left = left, right = right } do
    d["cover.margin." .. side] = num(v) .. "cm"
  end
  for k, v in pairs(cv.size) do
    d["cover.size." .. k] = num(v)
    d["cover.lead." .. k] = num(tonumber(v) + 0.5 * fs)   -- 1em line box + 0.5em leading
    d["cover.bold." .. k] = cv.weight[k] == "bold" and "1" or "0"
  end
  d["cover.gap.org-en"] = em_to_pt(cv.gap, cv.size["org-en"])
  d["cover.gap.university-en"] = em_to_pt(cv.gap, cv.size["university-en"])
  d["cover.flex"] = num(cv.flex)

  -- verification geometry
  local vf = cfg.verification
  local vg = vf.grid
  local body = tonumber(vf.size.body)
  d["verification.flex"] = num(vf.flex)
  d["verification.flex-end"] = num(vf["flex-end"])
  local total = 0
  for _, x in ipairs(vg.columns) do total = total + tonumber(x) end
  d["verification.col1"] = num(tonumber(vg.columns[1]) / total)
  d["verification.col2"] = num(tonumber(vg.columns[2]) / total)
  for i, r in ipairs(vg.rows) do d["verification.row." .. i] = em_to_pt(r, body) end
  d["verification.rule"] = num(tonumber(vg.rule) / 100)
  d["verification.rule-pair"] = num(tonumber(vg["rule-pair"]) / 100)
  d["verification.gutter"] = num(tonumber(vg.gutter) / 100)
  -- width of one paired rule, as a fraction of the right-hand column
  d["verification.pair"] = num((1 - tonumber(vg.gutter) / 100) / 2 * tonumber(vg["rule-pair"]) / 100)
  d["verification.director-indent"] = em_to_pt(vg["director-indent"], body)
  d["verification.dx"] = em_to_pt(vg["director-offset"][1], body)
  d["verification.dy"] = em_to_pt(vg["director-offset"][2], body)
  for k, v in pairs(vf.size) do
    d["verification.size." .. k] = num(v)
    d["verification.lead." .. k] = num(tonumber(v) + 0.5 * fs)
    d["verification.bold." .. k] = vf.weight[k] == "bold" and "1" or "0"
  end

  -- titles / sections
  for k, v in pairs(cfg.titles) do d["titles." .. k] = tex(v, true) end
  d["verification.title"] = tex(vf.title, true)
  d["bibliography.title"] = tex(cfg.bibliography.title, true)

  -- dates
  local date = parse_date(cfg.date)
  local oral = parse_date(cfg["oral-date"])
  local function roc(y)
    return math.type(y) == "integer" and tostring(y - s["era-offset"]) or "○○○"
  end
  local function month_name(month, names)
    return math.type(month) == "integer" and names[month] or tostring(month)
  end
  d["cover.date-zh"] = tex(fill(cv["date-zh"], {
    era = s.era, roc = roc(date.year), ["year-unit"] = s["year-unit"],
    month = pad2(date.month), ["month-unit"] = s["month-unit"],
  }))
  d["cover.date-en"] = tex(fill(cv["date-en"], {
    ["month-name"] = month_name(date.month, s.months), year = date.year,
  }))
  d["cover.advisor-zh"] = tex(fill(cv["advisor-zh"], {
    label = s["advisor-label"], advisor = cfg.advisor, doctor = s.doctor }))
  d["cover.advisor-en"] = tex(fill(cv["advisor-en"], {
    label = s["advisor-label-en"], advisor = cfg["advisor-en"], doctor = s["doctor-en"] }))
  d["verification.degree-line"] = tex(fill(vf["degree-line"], {
    university = cfg.university, institute = cfg.institute, degree = cfg.degree, type = cfg.type }))
  d["verification.statement"] = tex(fill(vf.statement, {
    author = cfg.author, id = cfg.id, university = cfg.university, institute = cfg.institute,
    degree = cfg.degree, type = cfg.type, roc = roc(oral.year), month = pad2(oral.month), day = pad2(oral.day),
  }))

  -- keywords
  local function join(items, sep)
    local out = {}
    for _, x in ipairs(items) do out[#out + 1] = tostring(x) end
    return table.concat(out, sep)
  end
  d["keywords.zh"] = tex(join(cfg.keywords, cfg.sections["keywords-sep"]))
  d["keywords.en"] = tex(join(cfg["keywords-en"], cfg.sections["keywords-sep-en"]))

  -- caption prefixes
  d["figure-name"] = tex(zh and s.figure or s["figure-en"])
  d["table-name"] = tex(zh and s.table or s["table-en"])

  -- watermark
  local w = cfg.watermark
  if not is_null(w.image) and w.image ~= "" then d["watermark.image"] = (w.image:gsub("^/+", "")) end
  d["watermark.width"] = num(tonumber(w.width) / 100)
  d["watermark.opacity"] = num(tonumber(w.opacity) / 100)
  -- the image carries no alpha, so a white veil washes it out
  d["watermark.veil"] = num(1 - tonumber(w.opacity) / 100)

  -- bibliography: citation-style-language reads .bib, CSL JSON/YAML and (once
  -- converted) Hayagriva; `resources` overrides the paths after that step
  local b = cfg.bibliography
  local sources = bibliography_sources(cfg)
  d["bibliography.sources"] = table.concat(sources, ",")
  d["bibliography.resources"] = table.concat(resources or sources, ",")
  local style = b.style
  if ends_with(style, ".csl") then
    local path = style:gsub("^/+", "")
    d["bibliography.style"], d["bibliography.style.custom"] = path, "1"
    d["bibliography.style.id"] = path:sub(1, -#".csl" - 1)   -- citation-style-language adds .csl
  elseif builtin_style_name(style) then
    d["bibliography.style"], d["bibliography.style.custom"] = style, "0"
    d["bibliography.style.id"] = CSL_STYLE_IDS[style] or style
  else
    fail("bibliography.style: `" .. style .. "` must be a built-in CSL style name "
      .. "(apa, ieee, chicago-author-date, ...) or a path to a .csl file")
  end
  d["bibliography.color"] = (b.color:gsub("^#+", ""))
  d["bibliography.full"] = bool(b.full)

  -- strings the class needs directly
  d["ch.pre"], d["ch.post"] = tex(s.chapter[1]), tex(s.chapter[2])
  d["se.pre"], d["se.post"] = tex(s.section[1]), tex(s.section[2])
  d["ch-en"], d["se-en"] = tex(s["chapter-en"]), tex(s["section-en"])
  d["subsection.mark"] = tex(s.subsection)
  d["appendix.pre"], d["appendix.post"] = tex(s.appendix[1]), tex(s.appendix[2])
  return d
end

return derive
