local ADDON,BT=...
local I,UI,L=BT.LoreInbox,BT.UI,BT.L
local P={}
BT.LoreInboxUI=P
local win
function P.Open()
  if not I.CanReview() then return end
  if not win then
    win=UI.Window(ADDON.."DeedsInbox",680,500,"lore_inbox_title")
    local list=UI.VList(win.content,{rows=7,rowH=24,width=620,cols={{x=8,w=420},{x=440,w=170}}})
    list.frame:SetPoint("TOPLEFT",0,0)
    list.render=function(row,r) row.cols[1]:SetText(r.title);row.cols[2]:SetText(r.author) end
    local detail,area=UI.ScrollEditBox(win.content,620,150)
    area:SetPoint("TOPLEFT",0,-185)
    detail:SetMaxLetters(6500)
    local selected
    local function show(r) selected=r;detail:SetText(r and r.raw or "");detail:ClearFocus() end
    list.onSelect=show;list.onActivate=show
    local export=UI.Button(win.content,220,26,"lore_inbox_export",function()
      if not I.CanReview() then win:Hide();return end
      if selected then detail:SetText(selected.raw);detail:HighlightText();detail:SetFocus() end
    end)
    export:SetPoint("TOPLEFT",0,-350)
    local function refresh() list:SetData(I.List(),true) end
    win.ctx.onAction=function(action)
      if not I.CanReview() or action=="BACK" then win:Hide()
      elseif action=="ALT" then export:Click()
      else list:HandleAction(action) end
    end
    win:HookScript("OnHide",function() selected=nil;detail:SetText("");detail:ClearFocus() end)
    local elapsed=0
    win:SetScript("OnUpdate",function(_,dt)
      if not I.CanReview() then win:Hide();return end
      elapsed=elapsed+dt;if elapsed>=3 then elapsed=0;refresh() end
    end)
    win.refreshInbox=refresh
  end
  win.refreshInbox();win:Show()
end
