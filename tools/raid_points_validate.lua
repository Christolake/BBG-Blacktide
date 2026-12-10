-- Local offline validator. Uses exactly the addon's accounting parser.
local root=assert(arg[1])
local domain,generation=assert(arg[2]),assert(tonumber(arg[3]))
local raw=io.stdin:read(131073)
local BT={}
assert(loadfile(root.."/RaidPoints.lua"))("Blacktide",BT)
local state,reason=BT.RaidPoints.Replay(raw,domain,generation)
if not state then io.stderr:write("Invalid accounting journal: "..reason.."\n");os.exit(1) end
print(string.format("%d",state.sequence))
