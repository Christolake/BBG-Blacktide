-- Run against generated local-only assets. Never requires a real credential.
bit = bit or require("bit")
local path = assert(arg[1],"generated test assets directory required")
local sentinel={private="DO_NOT_EXPORT",db={marker="unchanged"}}
local db=sentinel.db
for _,f in ipairs({path.."/TestFactories.lua",path.."/TestFixtures.lua","development/TestEngine.lua"}) do
  assert(loadfile(f))("BlacktideDev",sentinel)
end
local E=sentinel.DevTestEngine
local expected={ranks=42,credentials=16,sync=20}
local results={}
for _,g in ipairs(E.Groups) do
  local r=E.Run(g)
  assert(#r==expected[g],g.." scenario count changed")
  for _,item in ipairs(r) do
    assert(item.status=="PASS",item.id..": "..item.label)
    results[#results+1]=item
  end
end
assert(sentinel.db==db and db.marker=="unchanged")
assert(sentinel.Config==nil and sentinel.Security==nil)
local report,p,f=E.Report(results)
assert(p==78 and f==0)
assert(not report:find("DO_NOT_EXPORT",1,true) and not report:find("Artissanus",1,true))
assert(not report:find(sentinel.DevTestFixtures.bst_governance_fixture.root,1,true))
assert(#E.Run("invalid")==0)
local r=E.InspectRank(3,2)
assert(r.officer and not r.admittedByFixture and not r.gm)
-- No live UI creation or data mutation when unauthenticated.
sentinel.DevOfficer=function() return false end
sentinel.On=function() end
local notice
sentinel.Print=function(msg) notice=msg end
assert(loadfile("development/TestCenter.lua"))("BlacktideDev",sentinel)
sentinel.DevTestCenter.Open()
assert(notice and notice:find("/btdev dev",1,true))
local toc=assert(io.open("Blacktide.toc")):read("*a")
assert(not toc:find("TestCenter",1,true) and not toc:find("Sandbox.lua",1,true))
local pkg=assert(io.open(".pkgmeta")):read("*a")
assert(pkg:find("  - development",1,true) and pkg:find("  - tests",1,true))
print(p.." Security Test Center scenarios passed; isolation, export and access checks passed")

-- Exercise the actual local login callbacks with both client frame layouts.
local g="Artissanus Gherræ"
local testGuild={key="artissanus",nameMatch={g:lower()}}
local session={Config={guilds={artissanus=testGuild,blacktide={}},authority={keys={"production"}},trust={enabled=true}},db={}}
local current=g
local update
session.GuildName=function() return current end
session.GuildCfgByName=function(n)
  if type(n)=="string" and n:lower()==g:lower() then return testGuild end
end
session.On=function(_,fn) update=fn end
session.Print=function(msg) notice=msg end
session.Security={SHA256=function(token) return token=="test only" and "__LOCAL_TOKEN_HASH__" or "wrong" end}
local popup
StaticPopupDialogs={}
StaticPopup_Show=function(key) popup=StaticPopupDialogs[key] end
assert(loadfile("development/Sandbox.lua"))("BlacktideDev",session)
assert(not session.DevOfficer() and next(session.Config.authority.keys)==nil)
current="Blacktide"
assert(not session.ToggleDevOfficer() and popup==nil)
current=g
assert(session.ToggleDevOfficer() and popup)
for _,field in ipairs({"editBox","EditBox"}) do
  local value=""
  local box={SetMaxLetters=function()end,SetPassword=function()end,SetText=function(_,v)value=v end,GetText=function()return value end}
  local dialog={[field]=box}
  popup.OnShow(dialog)
  value="wrong";popup.OnAccept(dialog)
  assert(not session.DevOfficer() and value=="")
  value="test only";popup.OnAccept(dialog)
  assert(session.DevOfficer() and value=="")
  assert(session.ToggleDevOfficer() and not session.DevOfficer())
end
assert(session.ToggleDevOfficer())
popup.OnAccept({EditBox={GetText=function()return "test only" end,SetText=function()end}})
assert(session.DevOfficer())
current="The Tide Rises";update()
assert(not session.DevOfficer())
print("Local authentication, popup compatibility and guild boundary passed")
