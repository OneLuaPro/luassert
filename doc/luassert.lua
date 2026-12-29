-- Pandoc filter for luassert.html. It compares doc/luassert.md.in with the
-- source code. A dead link, an undocumented name and the documentation of a
-- name that does not exist are errors and stop the build.
--
-- Compared are the first columns of the tables below certain headings:
-- assertions, matchers, modifiers, parameters and functions of the module.
--
-- Metadata: sources = files of src, languages = codes of the languages, both
-- separated by spaces

-- luacheck: globals pandoc Pandoc

local stringify = pandoc.utils.stringify

local function fail (...)
   error("luassert docs: " .. string.format(...), 0)
end

local function readFile (name)
   local file = assert(io.open(name, "r"))
   local text = file:read("a")
   file:close()
   return text
end

-- All names in the source code: kind -> set of names
local function readSources (files)
   local names = { assertion = {}, matcher = {}, modifier = {},
                   parameter = {}, ["function"] = {}, language = {} }
   for name in files:gmatch("%S+") do
      local text = readFile(name)
      for kind, id in text:gmatch('\nassert:register%("(%w+)", "([%w_]+)"') do
         names[kind][id] = true
      end
      for id in text:gmatch('assert:[sg]et_parameter%("(%w+)"') do
         names.parameter[id] = true
      end
      -- match._ is not registered
      if text:find("\n  _ = setmetatable", 1, true) then
         names.matcher._ = true
      end
      if name:find("[/\\]assert%.lua$") then
         for id in text:gmatch("\n  (%l[%w_]*) = function%(self") do
            names["function"][id] = true
         end
      end
   end
   -- only for spy.lua
   names["function"].add_spy = nil
   for kind, list in pairs(names) do
      if kind ~= "language" and not next(list) then
         fail("no %s found in the source code", kind)
      end
   end
   return names
end

-- "assert.spy(s).was.called_with(...)" -> "called_with": without the prefix,
-- the arguments and the modifiers at the beginning
local function plainName (text, modifiers)
   local name = text:gsub("%b()", ""):gsub("^%a+%.", ""):gsub("%.", "_")
   while true do
      local word, rest = name:match("^(%a+)_(.+)$")
      if not modifiers[word] then return name end
      name = rest
   end
end

local EXTRACT = {
   assertion = plainName,
   matcher = plainName,
   modifier = function (text) return text:match("^[%w_]+") end,
   parameter = function (text) return text end,
   ["function"] = function (text) return text:match("^assert:([%w_]+)") end,
}

-- Heading -> kind of the names in the tables below it
local TABLES = {
   ["type-and-truth-of-a-value"] = "assertion",
   ["comparing-values"] = "assertion",
   ["errors-and-results-of-functions"] = "assertion",
   ["spies"] = "assertion",
   ["matchers"] = "matcher",
   ["modifiers"] = "modifier",
   ["parameters"] = "parameter",
   ["functions-of-the-module"] = "function",
}

local function documentedNames (blocks, modifiers)
   local found = {}
   for kind in pairs(EXTRACT) do found[kind] = {} end
   local kind
   for _, block in ipairs(blocks) do
      if block.t == "Header" then
         kind = TABLES[block.identifier]
      elseif block.t == "Table" and kind then
         local head = stringify(block.head.rows[1].cells[1].contents)
         -- not the table with the functions and fields of a spy
         if head ~= "Name" then
            for _, row in ipairs(block.bodies[1].body) do
               row.cells[1].contents:walk({
                  Code = function (code)
                     local name = EXTRACT[kind](code.text, modifiers)
                     if not name then fail("no name in %s", code.text) end
                     found[kind][name] = true
                  end
               })
            end
         end
      end
   end
   return found
end

-- The codes in the first paragraph below "Languages"
local function documentedLanguages (blocks)
   local found = {}
   for i, block in ipairs(blocks) do
      if block.t == "Header" and block.identifier == "languages" then
         blocks[i + 1]:walk({
            Code = function (code)
               if code.text:find("^%l%l$") then found[code.text] = true end
            end
         })
      end
   end
   return found
end

local function compare (kind, exists, documented)
   local list = pandoc.List()
   for name in pairs(exists) do
      if not documented[name] then
         list:insert(name .. " (not documented)")
      end
   end
   for name in pairs(documented) do
      if not exists[name] then
         list:insert(name .. " (only in the documentation)")
      end
   end
   if #list > 0 then
      list:sort()
      fail("%s: %s", kind, table.concat(list, ", "))
   end
end

local function checkLinks (doc)
   local ids = {}
   doc:walk({
      Header = function (header)
         if ids[header.identifier] then
            fail("two headings with the id %s", header.identifier)
         end
         ids[header.identifier] = true
      end
   })
   doc:walk({
      Link = function (link)
         local id = link.target:match("^#(.+)$")
         if id and not ids[id] then fail("no heading for the link #%s", id) end
      end
   })
   for id in pairs(TABLES) do
      if not ids[id] then fail("no heading with the id %s", id) end
   end
end

function Pandoc (doc)
   local exists = readSources(stringify(doc.meta.sources))
   for code in stringify(doc.meta.languages):gmatch("%S+") do
      exists.language[code] = true
   end
   checkLinks(doc)
   local documented = documentedNames(doc.blocks, exists.modifier)
   documented.language = documentedLanguages(doc.blocks)
   for kind, names in pairs(exists) do
      compare(kind, names, documented[kind])
   end
   doc.meta.sources, doc.meta.languages = nil, nil
   return doc
end
