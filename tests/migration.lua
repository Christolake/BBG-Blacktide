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
  -- Skyborne: Forever's own portrait, under another name (raceicon128-skyborne-<sex>-c60)
  local oldTex=C_Texture
  C_Texture={GetAtlasInfo=function(k)return k=="raceicon128-skyborne-male-c60" or k=="raceicon128-skyborne-female-c60" end}
  check(b.RaceAtlas("SkyborneAlliance",2)=="raceicon128-skyborne-male-c60","High Order Skyborne: Forever's portrait")
  check(b.RaceAtlas("SkyborneHorde",3)=="raceicon128-skyborne-female-c60","Windshaper Skyborne: the same art")
  check(b.RaceAtlas("Skyborne",3)=="raceicon128-skyborne-female-c60","the client's own Skyborne token")
  check(b.RaceAtlas("Orc",2)==nil and b.RaceAtlas(nil,2)==nil,"no portrait the client doesn't have")
  C_Texture=oldTex
  local oldRoster,oldKinship=b.roster,KinshipRP
  b.roster={Example={guid="fixture"}}
  TRP3_NameUtil.GetQualifiedNameByGUID=function(guid) if guid=="fixture" then return "Example-Realm" end end
  TRP3_API.chat={getFullnameForUnitUsingChatMethod=function(id)
    if id=="Example-Realm" then return "Captain River Song" end
  end}
  AddOn_TotalRP3.Player={static={CreateFromCharacterID=function(id)
    if id=="Example-Realm" then return {GetCustomColorForDisplay=function()
      return {WrapTextInColorCode=function()return "|cffabcdefx|r" end}
    end} end
  end}}
  rp,hex=b.ChatProfile("Example")
  check(rp=="Captain River Song" and hex=="abcdef","Messenger uses TRP chat titles and GUID-based color")
  local oldClock,oldMSP=GetTime,msp
  GetTime=function()return 100 end
  local about={TE=3,T3={PH={TX=string.rep("x",1800)},PS={TX="Quiet"},HI={TX="|cffff0000Voyage|r"}}}
  local create=AddOn_TotalRP3.Player.static.CreateFromCharacterID
  AddOn_TotalRP3.Player.static.CreateFromCharacterID=function(id)
    local p=create(id)
    if p then p.GetProfile=function()
      return {characteristics={RA="Orc",FT="Captain",EC="Blue",EH="12abEF"},about=about,notes="private",
        misc={PE={["1"]={AC=false,TX="Hidden"},["2"]={AC=true,TX="Weathered"}}}}
    end end
    return p
  end
  local fields=b.RPFields("Example")
  check(fields.RA=="Orc" and fields.NT=="Captain" and fields.PS=="Quiet" and fields.HI=="Voyage"
    and #fields.DE==1800 and not fields.notes,"TRP shared fields, long descriptions and no notes")
  check(b.RPName("Example")==rp and b.FullName("Example","|cffffffff")=="|cffabcdef"..rp.."|r",
    "shared display name and custom color")
  check(fields.AE=="Blue" and fields.eyeHex=="12abEF" and fields.PE=="Weathered","TRP enabled glance and eye color")
  about.TE,about.T1=1,{TX="Single"}
  check(b.RPFields("Example").DE=="Single","TRP active template only")
  about.TE,about.T2=2,{{TX="First"},{TX="Next"}}
  check(b.RPFields("Example").DE=="First\n\nNext","TRP multiple sections")
  local opened
  TRP3_API.slash={openProfile=function(id)opened=id end}
  b.OpenTRPProfile("Example")
  check(opened=="Example-Realm","native profile opens by game identity")
  KinshipRP={ProfileOf=function(_,n) if n=="Friend" then return {profile={rpName="Captain Ember",history="North",personality="Warm",eyes="Gold",glances={{active=false,text="omit"},{text="Cloak"}}}} end end,
    NameHexOf=function()return "fc9876" end}
  rp,hex=b.ChatProfile("Friend")
  check(rp=="Captain Ember" and hex=="fc9876","Messenger reads other Kinship profiles locally")
  fields=b.RPFields("Friend")
  check(fields.HI=="North" and fields.PS=="Warm" and fields.hex==hex,"Kinship roster profile")
  check(fields.AE=="Gold" and fields.PE=="Cloak","Kinship active glance and eye color")
  msp={char={Guest={field={NA="|cffabc123Reader|r",HI="Guest story",AE="|cffaa1122Red|r",PE="|TIcon:12|t#Scarf"}}}}
  fields=b.RPFields("Guest")
  check(fields.HI=="Guest story" and fields.NA=="Reader" and fields.hex=="abc123","MSP without realm")
  check(fields.AE=="Red" and fields.eyeHex=="aa1122" and fields.PE=="Scarf","MSP glance strips texture and retains color")
  local oldRace,oldClass,oldInfo=UnitRace,UnitClass,GetPlayerInfoByGUID
  UnitRace=function() return "Troll","Troll" end
  UnitClass=function() return "Hunter","HUNTER" end
  local actual=b.RPBase("Unknown","target")
  check(actual.NA=="Unknown" and actual.RA=="Troll" and actual.RC=="Hunter" and not actual.AE,"real player defaults without invented eye color")
  local backup=b.roster
  b.roster={Unknown={guid="G"}}
  GetPlayerInfoByGUID=function() return "Mage","MAGE","Orc","Orc" end
  actual=b.RPBase("Unknown")
  check(actual.RA=="Orc" and actual.RC=="Mage" and not actual.AE,"remote defaults from GUID")
  b.roster=backup
  UnitRace,UnitClass,GetPlayerInfoByGUID=oldRace,oldClass,oldInfo
  check(b.FullName("Unknown","|cff112233")=="|cff112233Unknown|r","class color and real name fallback")
  local oldMe=b.me
  b.me="Example"
  TRP3_API.profile={getData=function(path)
    if path=="player/characteristics" then return {TI="Justicar"} end
  end}
  local formatted="Example"
  TRP3_API.chat.getFullnameForUnitUsingChatMethod=function(id)
    if id=="Example-Realm" then return formatted end
  end
  rp,hex=b.ChatProfile("Example")
  check(rp=="Justicar Example" and hex=="abcdef","active short title with real name and existing profile color")
  formatted="Justicar Example"
  check(b.ChatProfile("Example")==formatted,"already formatted title appears once")
  check(b.ChatProfile("Friend")=="Captain Ember","own title never applied to other players")
  TRP3_API.profile.getPlayerCurrentProfile=function()
    return {player={characteristics={FT="Keeper",EC="Amber"},about={TE=3,T3={HI={TX="Sailor"}}}}}
  end
  local self=b.RPFields("Example")
  check(self.NT=="Keeper" and self.AE=="Amber" and self.HI=="Sailor","read active TRP profile directly")
  TRP3_API.profile=nil
  formatted="Example"
  KinshipRP.Profile=function()return {prefix="Keeper",rpName="Ember"} end
  check(b.ChatProfile("Example")=="Keeper Ember","own Kinship prefix")
  KinshipRP=nil
  msp.my={NA="Ember",PX="Marshal"}
  check(b.ChatProfile("Example")=="Marshal Ember","own MSP prefix")
  b.me=oldMe
  GetTime,msp=oldClock,oldMSP
  b.roster,KinshipRP=oldRoster,oldKinship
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
db.noticeEffect="tentacles"
BlacktideDB=db
local language,initializations
initializations=0
b.SetLanguage=function(l) language=l end
b.Comms={Init=function() initializations=initializations+1 end}
local function load()
  for _,fn in ipairs(b.handlers.ADDON_LOADED) do fn("ADDON_LOADED","Blacktide") end
end
load()
check(db.noticeEffect=="glow" and b.defaults.noticeEffect=="glow","old and new defaults show glow with the count")
db.noticeEffect="tentacles"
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
check(db.noticeEffect=="tentacles","choosing tentacles after migration survives a reload")
check(db.guildMap==true and db.guildMapConsent==true,"explicit map opt-in persists")
check(b.db==db and db.bankLog==bank and db.fleetChan==channel and db.prof["Two Names"][171].rank==85 and initializations==2,"migration idempotent across reloads")
CreateFrame,BlacktideDB=oldFrame,oldDB
