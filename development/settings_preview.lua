-- Inspect the live Settings option list with isolated, inert WoW frame mocks.
local language = ...
local function noop() end
local function frame()
  return setmetatable({ IsVisible = function() return true end }, { __index = function() return noop end })
end
CreateFrame = frame
GetLocale = function() return ({ es="esMX", fr="frCA", pt="ptBR" })[language] or "enUS" end
local list = {}
local kinds = {}
local alerts = assert(io.open("Alerts.lua", "r"))
local declaration = assert(alerts:read("*a"):match("A%.KINDS%s*=%s*{([^}]+)}"))
alerts:close()
for kind in declaration:gmatch('"(%w+)"') do kinds[#kinds + 1] = kind end
local BT = {
  Alerts = { KINDS = kinds, KindOn = function() return true end },
  Quarterdeck = { BuildChatStatus = function() return frame(), noop end },
  UI = { VList = function() return list end, OnRefresh = noop },
}
list.frame = frame()
function list:SetData(rows) self.data = rows end
for _, name in ipairs({ "Locale", "Locale_frCA", "Locale_ptBR", "Core", "Settings" }) do
  assert(loadfile(name .. ".lua"))("Blacktide", BT)
end
BT.db = BT.defaults
BT.SetLanguage(language)
BT.Settings.BuildSettings().OnShowTab()

local function captured(fn, name)
  local index = 1
  while true do
    local key, value = debug.getupvalue(fn, index)
    if not key or key == name then return value end
    index = index + 1
  end
end

local sections, section = {}, nil
for _, option in ipairs(list.data) do
  local kind = captured(option.label, "kind")
  local id = kind and ("alertkind_" .. kind) or captured(option.label, "labelKey") or captured(option.label, "label")
  assert(type(id) == "string", "Missing option label")
  local label = option.label():gsub("^%s+", ""):gsub("^> ", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  if option.isHeader then
    section = { id = id, label = label:gsub("%s+%(.+%)$", ""), options = {} }
    sections[#sections + 1] = section
  else
    local row = { id = id, label = label }
    local choices = captured(option.change, "values")
    if option.isAction then
      row.type = "action"
      row.featured = option.featured
    elseif option.slider then
      row.type = "range"
      row.min, row.max, row.step = option.slider.min, option.slider.max, option.slider.step
      row.value = option.slider.get()
    elseif choices then
      row.type, row.choices = "select", {}
      local key = assert(captured(option.change, "key"))
      local value = BT.db[key]
      if value == false and key == "emblemBubbleSize" then value = BT.db.emblemSize end
      if value == nil and key == "plateGuilds" then value = "allies" end
      for index, choice in ipairs(choices) do
        BT.db[key] = choice
        row.choices[index] = option.value():gsub("|T.-|t%s*", "")
        if choice == value then row.value = index end
      end
      BT.db[key] = value
      row.value = row.value or 1
    else
      row.type, row.value = "toggle", option.value() == BT.L.on
      row.example = option.preview ~= nil
    end
    section.options[#section.options + 1] = row
  end
end
return sections, { title = BT.L.tab_settings, on = BT.L.on, off = BT.L.off, example = BT.L.opt_example }
