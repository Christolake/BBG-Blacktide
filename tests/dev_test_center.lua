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
