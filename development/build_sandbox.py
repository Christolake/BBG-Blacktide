#!/usr/bin/env python3
"""Create an isolated local UI sandbox; never ship it as a release."""
import argparse
import hashlib
import secrets
import shutil
from pathlib import Path
import sys
sys.dont_write_bytecode=True
from test_assets import factories, fixtures
from heraldry_assets import generate as generate_heraldry

def patch(text, old, new):
    if old not in text:
        raise RuntimeError("Required sandbox patch anchor missing: " + repr(old))
    return text.replace(old, new)

root=Path(__file__).resolve().parents[1]
p=argparse.ArgumentParser(description=__doc__)
p.add_argument("destination",type=Path,help="Parent directory for BlacktideDev")
p.add_argument("--practice",action="store_true",help="Include a disposable Console test kit (requires cryptography)")
p.add_argument("--quiet",action="store_true",help="Do not print local login token (CI only)")
a=p.parse_args()
out=a.destination/"BlacktideDev"
if out.exists(): p.error("destination already exists")
# Prevent accidental creation inside the tracked repository.
if root==out.resolve() or root in out.resolve().parents: p.error("choose a directory outside the repository")
out.mkdir(parents=True)
token=secrets.token_hex(32)
if a.practice:
    from practice_kit import create
    create(root,a.destination,out)
    (a.destination/"Practice-ONLY"/"Sandbox-login.txt").write_text(token,encoding="ascii")
toc=(root/"Blacktide.toc").read_text(encoding="utf-8")
for line in toc.splitlines():
    if line.endswith((".lua",".xml")) and not line.startswith("#"):
        src=root/line
        text=src.read_text(encoding="utf-8")
        text=text.replace("BlacktideDB","BlacktideDevDB").replace("AddOns\\\\Blacktide\\\\","AddOns\\\\BlacktideDev\\\\")
        # Never enroll or transmit to the live addon's channels.
        if line=="Config.lua":
            text+='\nBT.Config.addonPrefix="BTDEV"\nBT.Config.community.lobby="BTDevLocal"\n'
        if line=="Comms.lua":
            needle='local function rawSend(dist, target, msg)\n'
            if needle not in text: raise RuntimeError("Comms transport changed; sandbox build stopped")
            text=patch(text, needle,needle+'  if true then return end -- sandbox cannot transmit\n')
            needle='BT.On("CHAT_MSG_ADDON", function(_, prefix, text, dist, sender, target, zoneChannelID, localID, chName)\n'
            if needle not in text: raise RuntimeError("Comms receive changed; sandbox build stopped")
            text=patch(text, needle,needle+'  if true then return end -- sandbox cannot receive\n')
        if line=="GrudgeLink.lua":
            # The bridge has its own transport, outside Comms.lua. Disable it in
            # the normal sandbox; the separate QA harness captures only in memory.
            text=patch(text, "function G.OnMessage(text, dist, sender)\n", "function G.OnMessage(text, dist, sender)\n  if true then return end -- sandbox never consumes live orders\n")
            text=patch(text, "function G.OnMyKill(target, guid)\n", "function G.OnMyKill(target, guid)\n  if true then return end -- sandbox cannot send Grudgekeeper traffic\n")
            text=patch(text, 'if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)', 'if false then -- sandbox registers only through the explicit QA listener')
            text=patch(text, 'elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, PREFIX) end', 'end')
        if line=="Network.lua":
            needle="function N.Join()\n"
            if needle not in text: raise RuntimeError("Network join changed; sandbox build stopped")
            text=patch(text, needle,needle+"  if true then return end -- sandbox does not enter channels\n")
            # No real guild chat is collected or relayed in the QA network.
            needle='BT.On("CHAT_MSG_GUILD", function(_, text, author)\n'
            if needle not in text: raise RuntimeError("Guild chat hook changed; sandbox build stopped")
            text=patch(text, needle,needle+"  if true then return end -- sandbox ignores guild chat\n")
            needle="local function pump()\n"
            if needle not in text: raise RuntimeError("Bridge pump changed; sandbox build stopped")
            text=patch(text, needle,needle+"  if true then return end -- sandbox never writes guild chat\n")
        if line=="TrustSetup.lua":
            # Visual walkthrough only. It cannot use the real importer/exporter,
            # alter trust state, enroll guilds or grant an officer rank.
            text=patch(text, 'local W = {}','local W = {}\nlocal previewRole')
            text=patch(text, 'function W.Role()\n','function W.Role()\n  if previewRole and BT.DevAuthenticated() then return previewRole end\n')
            text=patch(text, 'function W.State()\n','function W.State()\n  if previewRole then return {policy=true,own=true,channel=false,ready=false,guilds={{name="Blacktide",admitted=true,active=true},{name="The Tide Rises",admitted=true,active=false}}} end\n')
            text=patch(text, '  win.title:SetText(l.title)','  win.title:SetText(previewRole and ("[QA PREVIEW] "..l.title) or l.title)')
            text=patch(text, '..BT.GuildName().."  |  "..l[role]','..(previewRole and (previewRole=="primary" and "Blacktide" or "The Tide Rises") or BT.GuildName()).."  |  "..l[role]')
            text=patch(text, '  body:SetText(msg)','  if previewRole then notice:SetText("[QA ONLY] Fictional documents; nothing is sent or saved.") end\n  body:SetText(msg)')
            text=patch(text, 'page==4 and BT.Trust.Enabled()', 'page==4 and (previewRole or BT.Trust.Enabled())')
            text=patch(text, 'page~=4 or BT.Trust.Enabled()', 'page~=4 or previewRole~=nil or BT.Trust.Enabled()')
            text=patch(text, '  if page==2 then\n    local raw=', '  if previewRole then\n    if page==2 then entry:SetText("ROSTER1\\n0|Example Warchief\\n1|Example Officer");notice:SetText("[QA ONLY] Sample roster")\n    elseif page==4 then clear();notice:SetText("[QA ONLY] simulated verification; no documents installed")\n    elseif page==5 then render() end\n    return\n  end\n  if page==2 then\n    local raw=')
            text=patch(text, 'win:HookScript("OnHide",clear)','win:HookScript("OnHide",function() clear();previewRole=nil end)')
            text+='\nfunction W.Preview(role)\n  if not BT.DevAuthenticated() then BT.Print("[QA ONLY] Authenticate with /btdev dev first.");return end\n  previewRole=role=="primary" and "primary" or "officer"\n  if not W.Open() then previewRole=nil end\nend\n'
        if line=="TrustRenewal.lua":
            # Presentation-only renewal preview. No live signing or trust changes.
            text=patch(text, 'local W={}', 'local W={}\nlocal preview,previewDone')
            text=patch(text, 'local function eligible() return', 'local function eligible() if preview and BT.DevAuthenticated() then return true end return')
            text=patch(text, 'function W.Check()\n', 'function W.Check()\n  if preview then return end\n')
            text=patch(text, '  local change=T.LocalRosterChange()\n  win.title', '  if preview then\n    win.title:SetText("[QA PREVIEW] "..(not previewDone and preview=="broken" and L().broken or L().title))\n    body:SetText(L().note.."\\n\\n"..L().policy..": 15 "..L().days.."\\nBlacktide: 60 "..L().days.."\\nThe Tide Rises: "..(previewDone and 90 or 7).." "..L().days.."\\n\\n"..(previewDone and L().current or preview=="broken" and L().revoke or L().renew).."\\n[QA ONLY] No keys, real documents or signing.")\n    field:Hide();action:SetEnabled(not previewDone);action:SetLabel(L().sign);refresh:SetLabel(L().refresh);close:SetLabel(L().close);refresh:SetEnabled(true);return\n  end\n  local change=T.LocalRosterChange()\n  win.title')
            text=patch(text, 'local function sign()\n','local function sign()\n  if preview then if BT.DevAuthenticated() then previewDone=true;render();status:SetText("[QA ONLY] List updated in this preview. Nothing was sent.") end;return end\n')
            text=patch(text, 'local function refreshStatus()\n','local function refreshStatus()\n  if preview then if BT.DevAuthenticated() then render();status:SetText("[QA ONLY] Checked. This is a sample list.") end;return end\n')
            text=patch(text, 'win:HookScript("OnHide",clear)','win:HookScript("OnHide",function() clear();preview=nil;previewDone=nil end)')
            text+='\nfunction W.Preview(kind)\n  if not BT.DevAuthenticated() then BT.Print("[QA ONLY] Authenticate first.");return end\n  if InCombatLockdown and InCombatLockdown() then return end\n  preview=kind=="broken" and "broken" or "renew"\n  previewDone=false\n  W.Open()\nend\n'
        if line=="Main.lua":
            for old,new in (('"/bt"','"/btdev"'), ('"/blacktide"','"/blacktidedev"'), ("SLASH_BLACKTIDE","SLASH_BLACKTIDEDEV"), ('SlashCmdList["BLACKTIDE"]','SlashCmdList["BLACKTIDEDEV"]')):
                text=patch(text,old,new)
            text=patch(text, '  elseif cmd == "bst" then','  elseif cmd == "bst" and rest:lower():match("^%s*preview") then\n    BT.TrustSetup.Preview(rest:lower():match("preview%s+(%w+)"))\n  elseif cmd == "bst" and rest:lower():match("^%s*renewpreview") then\n    BT.TrustRenewal.Preview(rest:lower():match("renewpreview%s+(%w+)"))\n  elseif cmd == "bst" then')
            needle='  elseif cmd=="dev" and BT.ToggleDevOfficer() then'
            if needle not in text: raise RuntimeError("Local command hook changed")
            text=patch(text, needle, '  elseif cmd=="security" then\n    BT.DevTestCenter.Open()\n  elseif cmd=="net" then\n    BT.DevNetwork.Command(rest)\n  elseif cmd=="sim" then\n    BT.DevSimulation.Command(rest)\n  elseif cmd=="mvp" then\n    BT.DevMVP.Command(rest)\n  elseif cmd=="pilot" then\n    BT.DevPilot.Command(rest)\n  elseif cmd=="heraldry" or cmd=="warcrest" or cmd=="forge" or cmd=="heraldryforge" then\n    BT.DevHeraldry.Open()\n  elseif cmd=="practice" then\n    if BT.DevPractice then BT.DevPractice.Command(rest) else BT.Print("Build with --practice first.") end\n  elseif cmd=="grudgeqa" then\n    BT.DevGrudgeQA.Command(rest)\n  elseif cmd=="dev" then\n    BT.ToggleDevOfficer()')
        (out/line).write_text(text,encoding="utf-8")
shutil.copytree(root/"Media",out/"Media")
generate_heraldry(out/"Media"/"Heraldry")
if (root/"Bindings.xml").exists() and not (out/"Bindings.xml").exists():
    shutil.copy2(root/"Bindings.xml",out/"Bindings.xml")
sandbox=patch((root/"development/Sandbox.lua").read_text(encoding="utf-8"),"__LOCAL_TOKEN_HASH__",hashlib.sha256(token.encode()).hexdigest())
(out/"Sandbox.lua").write_text(sandbox,encoding="utf-8")
toc=patch(patch(toc,"BlacktideDB","BlacktideDevDB"),"Security.lua\n","Security.lua\nSandbox.lua\n")
(out/"TestFactories.lua").write_text(factories(root),encoding="utf-8")
(out/"TestFixtures.lua").write_text(fixtures(root),encoding="utf-8")
for name in ("TestEngine.lua","TestCenter.lua","TestNetwork.lua","TestSimulation.lua","TestMVP.lua","TestPilot.lua","TestGrudge.lua","Heraldry.lua","HeraldryUI.lua"):
    shutil.copy2(root/"development"/name,out/name)
toc += "\nTestFactories.lua\nTestFixtures.lua\nTestEngine.lua\nTestCenter.lua\nTestNetwork.lua\nTestSimulation.lua\nTestMVP.lua\nTestPilot.lua\nTestGrudge.lua\nHeraldry.lua\nHeraldryUI.lua\n"
if a.practice:
    for name in ("PracticeContext.lua","PracticeUI.lua"):
        shutil.copy2(root/"development"/name,out/name)
    toc += "\nPracticeKeys.lua\nPracticeContext.lua\nPracticeUI.lua\n"
toc=patch(toc,"Blacktide|r","BlacktideDev (LOCAL TEST)|r")
toc=patch(toc,"## Version: 1.3.0-rc1","## Version: 1.3.0-rc1-dev")
(out/"BlacktideDev.toc").write_text(toc,encoding="utf-8")
print("Local sandbox created. Disable production Blacktide before loading it.")
if not a.quiet:
    print("Save this temporary local credential in your personal vault:",token)
print("Use /btdev dev in the local Artissanus test guild or on a TTR officer. Never use your backup private key.")

print("Open /btdev security after authenticating locally.")

print("For two-client tests copy this SAME generated build to both clients; use /btdev net, then /btdev sim or /btdev mvp. For the native pilot use /btdev pilot status.")

print("Open /btdev forge for the local Warcrest Forge preview (aliases: heraldry, warcrest, heraldryforge; no authentication needed).")

print("Open /btdev grudgeqa after authenticating for Grudgekeeper compatibility tests.")
