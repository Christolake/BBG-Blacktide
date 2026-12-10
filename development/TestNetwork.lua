local _, BT = ...
-- A separate, opt-in, two-client transport probe. No production handlers,
-- channels, roster, chat, bank records, or authority are available here.
local N={}
BT.DevNetwork=N
local PREFIX="BTDEVQA1"
local key,peer,peerTarget,nonce,remote,side,ready
local outgoing,incoming=0,0
local sent,received=0,0
local budgetAt,budget=0,0
local registered=false
local generation=0
local tags={CHAT="synthetic chat: Hello, Company!",HORN="synthetic officer announcement",
  ROSTER="synthetic roster: TestMember",LEDGER="synthetic ledger: 10g deposit",
  MUSTER="synthetic muster: Training",RECOVERY="synthetic recovery probe"}
local function say(s) BT.Print("[QA ONLY] "..s) end
local function hexBytes(s) return (s:gsub("..",function(x) return string.char(tonumber(x,16)) end)) end
local function hmac(secret,msg)
  -- HMAC-SHA256 using the sandbox session secret only (64-byte hex token).
  local k=secret..string.rep("\0",64-#secret)
  local i,o={},{}
  for n=1,64 do i[n]=string.char(bit.bxor(k:byte(n),54));o[n]=string.char(bit.bxor(k:byte(n),92)) end
  return BT.Security.SHA256(table.concat(o)..hexBytes(BT.Security.SHA256(table.concat(i)..msg)))
end
local function cleanName(s)
  -- Forever names can contain a first name and surname separated by a
  -- literal space. Keep the whole sender identity, including realm suffix.
  if type(s)~="string" or #s<1 or #s>80 or s:find("[%c|]") then return nil end
  if not s:match("^%S+$") and not s:match("^%S+ %S+$") then return nil end
  return s:lower()
end
local function allowed()
  return key and BT.DevAuthenticated() and side==BT.DevTestSide()
end
local function clearPeer()
  generation=generation+1
  peer,peerTarget,nonce,remote,ready=nil,nil,nil,nil,false
  outgoing,incoming,sent,received=0,0,0,0
  budgetAt,budget=0,0
  if BT.DevMVP then BT.DevMVP.Clear() end
end
function N.Stop()
  key,side=nil,nil;clearPeer()
  if BT.DevSimulation then BT.DevSimulation.Clear() end
end
function N.Start(token)
  N.Stop()
  if not BT.DevAuthenticated() or type(token)~="string" or #token~=64 or not token:match("^[0-9a-f]+$") then return end
  side=BT.DevTestSide()
  key=BT.Security.SHA256("BlacktideDev QA network v1:"..token)
end
local function register()
  if registered then return true end
  local fn=C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix or RegisterAddonMessagePrefix
  if not fn then return false end
  local ok,res=pcall(fn,PREFIX)
  registered=ok and res~=false
  return registered
end
local function transmit(kind,to,payload)
  if not allowed() or not peer or not register() then return false end
  outgoing=outgoing+1
  local body=table.concat({"1",side,nonce,to or "-",tostring(outgoing),kind},"|")
  if payload then body=body.."|"..payload end
  local fn=C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
  if not fn then return false end
  local ok,res=pcall(fn,PREFIX,body.."|"..hmac(key,body),"WHISPER",peerTarget)
  if not ok or res==false then return false end
  return true
end
local function freshNonce()
  return BT.Security.SHA256(tostring(GetTime())..":"..tostring(math.random())..":"..tostring(math.random())..":"..tostring(BT.me or "")):sub(1,24)
end
function N.IsPaired() return allowed() and ready or false end
function N.Generation() return generation end
function N.SendSimulation(payload)
  if not N.IsPaired() or type(payload)~="string" or #payload>100 or payload:find("[%c|]") then return false end
  return transmit("SIM",remote,payload)
end
function N.SendPractice(payload)
  if not BT.DevPractice or not N.IsPaired() or type(payload)~="string" or #payload>100 or payload:find("[%c|]") then return false end
  return transmit("PRACTICE",remote,payload)
end
function N.Command(input)
  if not allowed() then say("Authenticate with /btdev dev on an eligible test character.");return end
  local cmd,arg=(input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd=cmd:lower()
  if cmd=="pair" then
    local name=cleanName(arg)
    if not name or name==cleanName(BT.me) then say("Use the other character's full game name, e.g. Firstname Lastname (not a custom RP name).");return end
    clearPeer();peer=name;peerTarget=arg;nonce=freshNonce()
    if transmit("HELLO") then say("Pairing requested. Both clients must pair using the same generated build.")
    else say("Unable to send test whisper.") end
  elseif cmd=="retry" then
    if not peer then say("Pair first.");return end
    if transmit("HELLO") then say("Pairing request re-sent.") else say("Unable to send test whisper.") end
  elseif cmd=="stop" then clearPeer();say("Test network disconnected.")
  elseif cmd=="status" or cmd=="" then
    say((ready and "Paired" or "Not paired").." | sent "..sent.." | received "..received)
    say("/btdev net pair <character> | retry | chat | horn | roster | ledger | muster | recovery | status | stop")
  elseif tags[cmd:upper()] then
    if not ready then say("Pair both test clients first.");return end
    if arg~="" then say("Only fixed synthetic messages are permitted.");return end
    if transmit(cmd:upper(),remote) then sent=sent+1;say("Sent "..tags[cmd:upper()].." (check other client).")
    else say("Unable to send test whisper.") end
  else say("Unknown test command. Use /btdev net status.") end
end
BT.On("CHAT_MSG_ADDON",function(_,prefix,msg,dist,sender)
  if prefix~=PREFIX or dist~="WHISPER" or not allowed() or not peer then return end
  if issecretvalue and (issecretvalue(msg) or issecretvalue(sender)) then return end
  if cleanName(sender)~=peer or type(msg)~="string" or #msg>255 then return end
  local now=GetTime()
  if now-budgetAt>=5 then budgetAt,budget=now,0 end
  if budget>=20 then return end
  budget=budget+1
  local body,mac=msg:match("^(.*)|([0-9a-f]+)$")
  if not body or #mac~=64 or hmac(key,body)~=mac then return end
  local from,n,target,seq,kind=body:match("^1|([ATL])|([0-9a-f]+)|([0-9a-f-]+)|(%d+)|([A-Z]+)$")
  local payload
  if not from then
    from,n,target,seq,kind,payload=body:match("^1|([ATL])|([0-9a-f]+)|([0-9a-f]+)|(%d+)|([A-Z]+)|([^|]+)$")
    if not payload or #payload>100 or payload:find("[%c|]") then return end
    if kind~="SIM" and kind~="PRACTICE" then return end
  end
  seq=tonumber(seq)
  if not from or from==side or #n~=24 or not seq or seq<1 or seq>1000000 then return end
  if (from=="L" or side=="L") and not BT.DevPractice then return end
  if kind=="HELLO" and target=="-" then
    -- A HELLO never establishes authority. Only a response bound to our own
    -- fresh nonce can establish the test connection.
    transmit("ACK",n)
    return
  end
  if target~=nonce then return end
  if kind=="ACK" then
    if ready and remote==n then return end
    generation=generation+1
    remote,ready,incoming=n,true,seq
    transmit("ACK",n)
    say("Paired with the selected test character.")
    return
  end
  if not ready or n~=remote or seq<=incoming or (not tags[kind] and kind~="SIM" and kind~="PRACTICE") then return end
  if (from=="L" or side=="L") and kind~="PRACTICE" then return end
  incoming=seq;received=received+1
  if kind=="PRACTICE" then
    if BT.DevPractice and payload then BT.DevPractice.Receive(payload) end
  elseif kind=="SIM" then
    if payload and payload:sub(1,4)=="MVP;" and BT.DevMVP then BT.DevMVP.Receive(from,payload)
    elseif payload and BT.DevSimulation then BT.DevSimulation.Receive(from,payload) end
  else say("Received "..tags[kind].." from selected test peer.") end
end)
BT.On("PLAYER_GUILD_UPDATE",function() if not allowed() then N.Stop() end end)
