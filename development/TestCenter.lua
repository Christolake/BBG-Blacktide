local _, BT = ...
local E, C = BT.DevTestEngine, {}
BT.DevTestCenter = C
local window, output, summary, rankText, results, scroll
local guild, rank, generation = 1, 0, 0
local running=false
local function authorized() return BT.DevAuthenticated and BT.DevAuthenticated() end
local function refreshRank()
  local r=E.InspectRank(guild,rank)
  rankText:SetText(string.format("%s | Rank %d | Officer rank eligible: %s | Fixture admission: %s\nBST primary administration: %s (Blacktide ranks 0–1; credential required)",
    E.Guilds[guild],rank,r.officer and "YES" or "NO",r.admittedByFixture and "YES" or "NO",r.gm and "YES" or "NO"))
end
local function refresh()
  local report,p,f=E.Report(results)
  summary:SetText(string.format("%s | %d passed / %d failed",running and "Running synthetic scenarios..." or "Local test results",p,f))
  local lines={}
  for _,r in ipairs(results) do lines[#lines+1]=r.status.."  "..r.id.."  "..r.label end
  output:SetHeight(math.max(260,#lines*16+30))
  output:SetText(#lines>0 and table.concat(lines,"\n") or "Choose a test group or Run all.")
  scroll:SetVerticalScroll(0)
  output:ClearFocus()
end
local function reset()
  generation=generation+1;running=false;results={}
  if window then refresh() end
end
function C.Close()
  reset()
  if window then window:Hide() end
end
local function run(groups)
  if not authorized() or running then return end
  reset();running=true;refresh()
  local token=generation
  local function step(i)
    if token~=generation or not authorized() or not window:IsShown() then return end
    if not groups[i] then running=false;refresh();return end
    for _,r in ipairs(E.Run(groups[i])) do results[#results+1]=r end
    refresh()
    BT.After(.05,function() step(i+1) end)
  end
  BT.After(.05,function() step(1) end)
end
local function build()
  local f=BT.UI.Window("BlacktideDevSecurityWindow",760,530,nil,{plaqueW=360})
  f.title:SetText("Security Test Center | DEVELOPMENT")
  local p=f.content
  local function label(text,y)
    local l=BT.UI.Text(p,"GameFontHighlight")
    l:SetPoint("TOPLEFT",6,y);l:SetWidth(700);l:SetJustifyH("LEFT");l:SetText(text)
    return l
  end
  local function button(text,x,y,w,fn)
    local b=CreateFrame("Button",nil,p,"UIPanelButtonTemplate")
    b:SetSize(w,24);b:SetPoint("TOPLEFT",x,y);b:SetText(text)
    b:SetScript("OnClick",function() if authorized() then fn() else C.Close() end end)
    return b
  end
  label("ISOLATED SANDBOX  |  No real credentials, chat, guild permissions or saved data used.",0)
  rankText=label("",-30)
  button("Next guild",6,-66,100,function() guild=guild%#E.Guilds+1;refreshRank() end)
  button("Rank -",110,-66,85,function() rank=(rank+9)%10;refreshRank() end)
  button("Rank +",200,-66,85,function() rank=(rank+1)%10;refreshRank() end)
  button("Run all",6,-105,100,function() run(E.Groups) end)
  button("Ranks",110,-105,100,function() run({"ranks"}) end)
  button("Credentials",214,-105,110,function() run({"credentials"}) end)
  button("Sync",328,-105,90,function() run({"sync"}) end)
  button("Reset / stop",422,-105,110,reset)
  button("Export report",536,-105,145,function()
    if running then return end
    local report=E.Report(results);output:SetHeight(math.max(260,(#results+3)*16+30));output:SetText(report);output:SetFocus();output:HighlightText()
    summary:SetText("Redacted report selected: Ctrl+C to copy.")
  end)
  summary=label("",-142)
  scroll=CreateFrame("ScrollFrame",nil,p,"UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT",6,-170);scroll:SetPoint("BOTTOMRIGHT",-26,12)
  output=CreateFrame("EditBox",nil,scroll)
  output:SetMultiLine(true);output:SetAutoFocus(false);output:SetFontObject(GameFontHighlightSmall)
  output:SetWidth(660);output:SetHeight(260)
  output:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
  scroll:SetScrollChild(output)
  -- The result object is authoritative; editing selected text never changes results.
  local elapsed=0
  f:SetScript("OnUpdate",function(_,dt)
    elapsed=elapsed+dt
    if elapsed>=.5 then elapsed=0;if not authorized() then C.Close() end end
  end)
  f:HookScript("OnHide",function() generation=generation+1;running=false end)
  window=f
end
function C.Open()
  if not authorized() then BT.Print("Security Test Center: authenticate with /btdev dev in the local test guild first.");return end
  if not window then build() end
  reset();refreshRank();window:Show()
end
BT.On("PLAYER_GUILD_UPDATE",function() if not authorized() then C.Close() end end)
