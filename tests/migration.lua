-- Exercise production ADDON_LOADED over an existing compatible saved database.
-- All values are invented; no real saved credentials or character data.
local oldFrame,oldDB=CreateFrame,BlacktideDB
CreateFrame=function() return {RegisterEvent=function() end,SetScript=function() end} end
local b={}
assert(loadfile("Config.lua"))("Blacktide",b)
assert(loadfile("Core.lua"))("Blacktide",b)
do
  local oldRP,oldUtil,oldApi,oldTexture=AddOn_TotalRP3,TRP3_NameUtil,TRP3_API,C_Texture
  TRP3_NameUtil={GetQualifiedNameFromString=function(n)return n end}
  AddOn_TotalRP3={Player={CreateFromCharacterID=function(id)
    assert(id=="Example")
    return {GetRoleplayingName=function()return "River Song" end,
      GetCustomColorForDisplay=function()return {WrapTextInColorCode=function()return "|cffabcdefx|r" end} end}
  end}}
  TRP3_API={register={isUnitIDKnown=function()return true end,getUnitIDCharacter=function()return {race="Orc",gender=3} end}}
  C_Texture={GetAtlasInfo=function(k)return k=="raceicon128-orc-female" end}
  local rp,hex,race,sex=b.ChatProfile("Example")
  check(rp=="River Song" and hex=="abcdef" and race=="Orc" and sex==3,"TRP name, display color and race on a realm-free client")
  local icons=b.ChatIcons("MAGE",race,sex)
  check(icons:find("|A:raceicon128-orc-female",1,true)==1 and icons:find("mage:17:17",1,true),"race then class in Messenger")
  check(b.ChatIcons("INVALID","Bad|T",3)=="","no icon markup from arbitrary input")
  AddOn_TotalRP3,TRP3_NameUtil,TRP3_API,C_Texture=oldRP,oldUtil,oldApi,oldTexture
end
local oldUnitName, oldUnitGUID, oldInfo, oldSecret = UnitName, UnitGUID, GetPlayerInfoByGUID, issecretvalue
local guid, resolved = "visible GUID", "restricted full name"
local lookups = 0
UnitName = function() return "Visible" end
UnitGUID = function() return guid end
GetPlayerInfoByGUID = function()
  lookups = lookups + 1
  return nil, nil, nil, nil, nil, resolved
end
issecretvalue = function(value) return value == "restricted full name" or value == "restricted GUID" end
check(b.UnitFullName("nameplate1") == "Visible", "unit lookups keep the visible name when GUID data is protected")
resolved = "Visible Surname"
check(b.UnitFullName("nameplate1") == resolved, "unit lookups still prefer an available full name")
guid = "restricted GUID"
check(b.UnitFullName("nameplate1") == "Visible" and lookups == 2, "unit lookups never pass protected GUIDs to the name API")
UnitName, UnitGUID, GetPlayerInfoByGUID, issecretvalue = oldUnitName, oldUnitGUID, oldInfo, oldSecret
local bank={Blacktide={money={{amt=100000}},items={}}}
local events={Blacktide={events={qa={title="Training"}},gone={}}}
local roster={["The Tide Rises"]={n=1,members={Member={name="Member"}}}}
local links={member={who="Member",main="Member"}}
local channel={name="Synthetic",pw="fixture-only",rev=1}
local legacy={rev=1,allies={}}
local db={guildMap=true,lang="esES",emblemChat=false,alerts=false,alertWidth=122,alertScale=88,bgOpacity=92,
  minimapAngle=42,minimap=false,gamepad="off",voyagesOn=false,bankLog=bank,voyagesByGuild=events,
  crewRoster=roster,linkClaims=links,fleetChan=channel,community=legacy,devMode=true,
  authorityKey="obsolete fixture",prof={["Two Names-Realm"]={[171]={t=2,rank=85,ids={101}}},
    ["Two Names"]={[171]={t=1,rank=50,ids={100}}}},notes={["Two Names-Realm"]="test note"},
  favorites={[123]=true},recipes={[101]={out=201,r="301:2"}}}
BlacktideDB=db
local language,initializations
initializations=0
b.SetLanguage=function(l) language=l end
b.Comms={Init=function() initializations=initializations+1 end}
local function load()
  for _,fn in ipairs(b.handlers.ADDON_LOADED) do fn("ADDON_LOADED","Blacktide") end
end
load()
check(b.db==db and BlacktideDB==db,"migration keeps existing database")
check(db.emblemChat==false and db.alerts==false and db.minimap==false and db.voyagesOn==false,"migration preserves disabled settings")
check(db.alertWidth==122 and db.alertScale==88 and db.bgOpacity==92 and db.minimapAngle==42,"migration preserves custom layout")
check(db.gamepad=="off" and language=="esES" and initializations==1,"migration preserves input and language")
check(db.bankLog==bank and db.voyagesByGuild==events and db.crewRoster==roster and db.linkClaims==links,"migration preserves application records")
check(db.fleetChan==channel and db.community==legacy,"migration preserves legacy saved channel and metadata")
check(db.prof["Two Names"][171].rank==85 and db.prof["Two Names-Realm"]==nil and db.notes["Two Names"]=="test note","migration preserves full Forever character names")
check(db.recipes[101].out==201 and db.favorites[123]==true,"migration preserves Workshop data")
check(db.authorityKey==nil,"obsolete saved secret removed")
check(db.guildMap==false and db.guildMapConsent==false,"prior default-on map sharing is not treated as consent")
check(not b.DevOfficer(),"production does not grant development access")
check(type(db.roles)=="table" and type(db.versions)=="table","missing defaults added")
db.guildMap=true; db.guildMapConsent=true
load()
check(db.guildMap==true and db.guildMapConsent==true,"explicit map opt-in persists")
check(b.db==db and db.bankLog==bank and db.fleetChan==channel and db.prof["Two Names"][171].rank==85 and initializations==2,"migration idempotent across reloads")
CreateFrame,BlacktideDB=oldFrame,oldDB
