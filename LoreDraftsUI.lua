local ADDON,BT=...
local D,UI,L=BT.LoreDrafts,BT.UI,BT.L
local P={}
BT.LoreDraftsUI=P
local win
function P.Open()
  if not D.CanCreate() then return end
  if not win then
    win=UI.Window(ADDON.."DeedsDrafts",680,550,"lore_drafts_title")
    local list=UI.VList(win.content,{rows=5,rowH=24,width=620,cols={{x=8,w=440},{x=450,w=160}}})
    list.frame:SetPoint("TOPLEFT",0,0)
    list.render=function(row,r) row.cols[1]:SetText(r.title);row.cols[2]:SetText(L["lore_draft_"..r.state]) end
    local title=UI.EditBox(win.content,620,26)
    title:SetPoint("TOPLEFT",0,-140);title:SetMaxLetters(180)
    UI.Placeholder(title,"lore_draft_name")
    local story,area=UI.ScrollEditBox(win.content,620,110)
    area:SetPoint("TOPLEFT",0,-180);story:SetMaxLetters(6000)
    UI.Placeholder(story,"lore_draft_story")
    local output,outArea=UI.ScrollEditBox(win.content,620,65)
    outArea:SetPoint("TOPLEFT",0,-350);output:SetMaxLetters(6500)
    local selected
    local function refresh() list:SetData(D.List(),true) end
    list.onSelect=function(r)
      selected=nil
      for i,v in ipairs(D.List()) do if i==list.sel then selected=i;title:SetText(v.title);story:SetText(v.story);break end end
    end
    list.onActivate=list.onSelect
    local save=UI.Button(win.content,190,26,"lore_draft_save",function()
      if not D.CanCreate() then win:Hide();return end
      local ok=selected and D.Update(selected,title:GetText(),story:GetText()) or (not selected and D.Save(title:GetText(),story:GetText()))
      if ok then refresh() end
    end)
    save:SetPoint("TOPLEFT",0,-305)
    local new=UI.Button(win.content,130,26,"lore_draft_new",function() selected=nil;title:SetText("");story:SetText("") end)
    new:SetPoint("LEFT",save,"RIGHT",8,0)
    local submit=UI.Button(win.content,220,26,"lore_draft_submit",function()
      if not D.CanCreate() then win:Hide();return end
      local raw=selected and (D.Export(selected) or D.Submit(selected))
      if raw then
        local queued=BT.LoreInbox and BT.LoreInbox.Send(raw)
        output:SetText(raw);output:HighlightText();output:SetFocus();refresh()
        BT.Print(queued and L.lore_draft_queued or L.lore_draft_manual)
      end
    end)
    submit:SetPoint("LEFT",new,"RIGHT",8,0)
    win.ctx.onAction=function(action)
      if not D.CanCreate() or action=="BACK" then win:Hide()
      elseif action=="ALT" then save:Click()
      elseif action=="ALT2" then submit:Click()
      else list:HandleAction(action) end
    end
    win:HookScript("OnHide",function() title:SetText("");story:SetText("");output:SetText("");selected=nil;title:ClearFocus();story:ClearFocus();output:ClearFocus() end)
    win:SetScript("OnUpdate",function() if not D.CanCreate() then win:Hide() end end)
    win.refreshDrafts=refresh
  end
  win.refreshDrafts();win:Show()
end
