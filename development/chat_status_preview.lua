local width, language, scenario = ...
local nodes = {}
local methods = {}
function methods:SetPoint(_, x, y)
  if type(x) == "number" and type(y) == "number" then self.x, self.y = x, -y end
end
function methods:SetWidth(w) self.width = w end
function methods:SetHeight(h) self.height = h end
function methods:GetHeight() return self.height end
function methods:GetWidth() return width end
function methods:SetText(value) self.text = value end
function methods:SetTextColor(r, g, b) self.color = { r, g, b } end
function methods:SetJustifyH() end
function methods:SetJustifyV() end
function methods:SetWordWrap(wrap) self.wrap = wrap end
function methods:SetScript() end
function methods:EnableMouse() end
function methods:SetColorTexture() end
local function node()
  return setmetatable({}, { __index = methods })
end
function methods:CreateTexture() return node() end
CreateFrame = node

local fixtures = {
  online = { "joined", "verified", "self", "peer", "active", nil, true },
  grace = { "joined", "verified", "peer", "idle", "active", 23 * 60 },
  offline = { "unlinked", "unknown", "unknown", "unknown", "unavailable" },
  waiting = { "joined", "unknown", "policy_wait", "policy_wait", "policy_wait" },
}
local state = assert(fixtures[scenario])
local function noop() end
local BT
BT = {
  UI = {
    colors = { border = { .25, .21, .28, 1 }, dim = { .65, .61, .68 } },
    Text = function(_, _, key)
      local label = node()
      nodes[#nodes + 1] = label
      label.text = key and BT.L[key] or ""
      return label
    end,
  },
  Font = noop, On = noop, Recruit = { OnChange = noop },
  Ranks = {},
  Network = { CompanyChatStatus = function() return unpack(state, 1, 4) end },
  ChatRelay = {
    State = function() return state[5], state[6] end,
    OfficerOnline = function() return state[7] end,
  },
}
for _, name in ipairs({ "Locale", "Locale_frCA", "Locale_ptBR", "Quarterdeck" }) do
  assert(loadfile(name .. ".lua"))("Blacktide", BT)
end
BT.SetLanguage(language)
local bar, refresh = BT.Quarterdeck.BuildChatStatus(node())
refresh()
return bar.height, nodes
