-- Hayagriva vocabulary and its CSL counterparts

local set = require("gen.util").set

local M = {}

local HAYAGRIVA_FIELDS = set {
  "type", "title", "author", "date", "parent", "abstract", "genre", "editor",
  "affiliated", "call-number", "publisher", "location", "organization",
  "issue", "volume", "volume-total", "chapter", "edition", "page-range",
  "page-total", "time-range", "runtime", "url", "serial-number", "language",
  "archive", "archive-location", "note",
}

-- entry type -> type of its parent when the parent omits `type`
local DEFAULT_PARENT = {
  article = "periodical", chapter = "book", entry = "reference", anthos = "anthology",
  web = "web", scene = "video", artwork = "exhibition", legislation = "anthology",
  post = "post", video = "video", audio = "audio",
}

local HAYAGRIVA_TYPES = set {
  "article", "chapter", "entry", "anthos", "report", "thesis", "web", "scene",
  "artwork", "patent", "case", "newspaper", "legislation", "manuscript",
  "original", "post", "misc", "performance", "periodical", "proceedings",
  "book", "blog", "reference", "conference", "anthology", "repository",
  "thread", "video", "audio", "exhibition",
}

-- entry type -> CSL type (articles are refined by their parent below)
local CSL_TYPES = {
  article = "article", chapter = "chapter", entry = "entry", anthos = "chapter",
  report = "report", thesis = "thesis", web = "webpage", scene = "motion_picture",
  artwork = "graphic", patent = "patent", case = "legal_case",
  newspaper = "article-newspaper", legislation = "legislation",
  manuscript = "manuscript", original = "document", post = "post",
  misc = "document", performance = "performance", periodical = "periodical",
  proceedings = "book", book = "book", blog = "webpage", reference = "book",
  conference = "event", anthology = "collection", repository = "software",
  thread = "post", video = "motion_picture", audio = "song", exhibition = "event",
}

local ARTICLE_BY_PARENT = {
  periodical = "article-journal", newspaper = "article-newspaper",
  proceedings = "paper-conference", blog = "post-weblog", report = "report",
  thesis = "thesis", manuscript = "manuscript",
}

local EVENT_TYPES = set { "conference", "exhibition", "performance" }

-- affiliated role (lowercase, without `-`/`_`) -> CSL name variable
local ROLE_VARIABLES = {
  translator = "translator", afterword = "contributor", foreword = "contributor",
  introduction = "contributor", annotator = "contributor", commentator = "contributor",
  holder = "contributor", compiler = "compiler", founder = "series-creator",
  collaborator = "contributor", organizer = "organizer", castmember = "performer",
  composer = "composer", producer = "producer", executiveproducer = "executive-producer",
  writer = "script-writer", cinematography = "contributor", director = "director",
  illustrator = "illustrator", narrator = "narrator",
}

local SERIAL_VARIABLES = {
  doi = "DOI", isbn = "ISBN", issn = "ISSN", pmid = "PMID", pmcid = "PMCID", serial = "number",
}

-- fields that map one-to-one onto a CSL variable
local SIMPLE_FIELDS = {
  abstract = "abstract", genre = "genre", ["call-number"] = "call-number",
  issue = "issue", volume = "volume", ["volume-total"] = "number-of-volumes",
  chapter = "chapter-number", edition = "edition", ["page-range"] = "page",
  ["page-total"] = "number-of-pages", ["time-range"] = "section", runtime = "dimensions",
  language = "language", archive = "archive", ["archive-location"] = "archive_location",
  note = "note",
}

-- the title of a parent lands in the first free one of these
local CONTAINER_TITLES = { "container-title", "collection-title", "event-title" }

M.HAYAGRIVA_FIELDS, M.DEFAULT_PARENT, M.HAYAGRIVA_TYPES = HAYAGRIVA_FIELDS, DEFAULT_PARENT, HAYAGRIVA_TYPES
M.CSL_TYPES, M.ARTICLE_BY_PARENT, M.EVENT_TYPES = CSL_TYPES, ARTICLE_BY_PARENT, EVENT_TYPES
M.ROLE_VARIABLES, M.SERIAL_VARIABLES = ROLE_VARIABLES, SERIAL_VARIABLES
M.SIMPLE_FIELDS, M.CONTAINER_TITLES = SIMPLE_FIELDS, CONTAINER_TITLES

return M
