-- Two independent guild clients and their real note, compression and wallet code.
local now=100000
local function check(ok) assert(ok);passed=passed+1 end
local function client(name)
  local handlers,queue={},{}
  local b={db={},me=name,UI={},L={},Trim=function(s)return s:match('^%s*(.-)%s*$')end,Comms={},roster={Alice={guid="Player-A"},Bob={guid="Player-B"}},
    Identity=function()return "test" end,GuildName=function()return "Guild" end,
    InGuild=function()return true end,IsMe=function(n)return n==name end,
    Now=function()return now end,On=function()end,Print=function()end,Lf=function()return "" end,
    Security={Budget=function()return true end}}
  function b.Comms.On(k,fn) handlers[k]=fn end
  function b.Comms.NoteGuild(identity,kind,...)
    assert(identity=="test")
    local fields={}
    for i=1,select("#",...) do fields[i]=tostring((select(i,...))) end
    assert(#table.concat(fields,"^")<230)
    queue[#queue+1]={kind=kind,args=fields}
  end
  function b.receive(from,m,channel) handlers[m.kind](from,channel or "GUILD","test",unpack(m.args)) end
  function b.send(to)
    while #queue>0 do to.receive(name,table.remove(queue,1)) end
  end
  b.queue=queue
  for _,file in ipairs({"LibDeflate","Compression","Tidecoin","PlacedNotes","NoteSync"}) do
    assert(loadfile(file..".lua"))("Blacktide",b)
  end
  local p=b.PlacedNotes
  p.Actor=function() return {guid=b.roster[name].guid,name=name} end
  p.api.PlayerMapPosition=function()return 10,.5,.5 end
  p.api.WorldPosition=function(_,x,y)return 1,x*1000,y*1000 end
  p.api.InInstance=function()return false end
  p.api.Ticker=function() return {Cancel=function()end} end
  p.Open(b.db,"Guild",now)
  return b,p
end
local a,p=client("Alice")
local b,q=client("Bob")
local data={mapID=10,x=.5,y=.5,title="At the hill",text="A ^ mark\n"..string.rep("abcde",115)}
local first=p.Create(data,p.Actor(),now)
check(first.public and #a.queue>0 and not a.NoteSync.Like(first))
for _,m in ipairs(a.queue) do b.receive("Unknown",m);b.receive("Alice",m,"WHISPER") end
check(not q.Get(first.id))
a.send(b)
local n=q.Get(first.id)
check(n and n.text==first.text and n.author=="Alice" and not n.readers)
check(b.NoteSync.Like(n) and not b.NoteSync.Like(n) and b.Tidecoin.Balance()==1)
local duplicate=b.queue[1]
b.send(a);a.receive("Bob",duplicate)
check(a.Tidecoin.Balance()==3)
a.send(b)
check(n.readers["Player-B"].delivered)
now=now+12
p.Edit(first.id,{text="changed"},p.Actor(),now)
a.send(b)
check(q.Get(n.id).text=="changed" and not q.RecordRead(q.Get(n.id)) and not b.NoteSync.Like(q.Get(n.id)))
local second=p.Create(data,p.Actor(),now)
a.send(b)
check(q.RecordRead(q.Get(second.id)) and b.Tidecoin.Balance()==2)
check(b.NoteSync.Like(q.Get(second.id)))
table.remove(b.queue)
now=now+15
a.NoteSync.Sync();a.send(b);b.send(a);a.send(b)
check(a.Tidecoin.Balance()==6)
p.Delete(first.id,p.Actor(),now)
a.send(b)
check(q.Get(first.id).deleted and q.Get(first.id).text=="")
local prior=a.NoteSync
a.NoteSync=nil
local old=p.Create(data,p.Actor(),now)
a.NoteSync=prior
check(#a.queue==0 and not old.public)
check(p.Publish(old))
a.send(b)
check(q.Get(old.id).public)
now=now+30
local late,lateNotes=client("Bob")
late.NoteSync.Sync();late.send(a);a.send(late);late.send(a);a.send(late)
check(lateNotes.Get(second.id) and lateNotes.Get(old.id) and not lateNotes.Get(first.id))
-- Reassemble a multi-packet note once, including punctuation and line breaks.
local raw={}
for i=1,580 do raw[i]=string.char(33+(i*i+math.floor(i/3))%86) end
data.text=table.concat(raw)
local long=p.Create(data,p.Actor(),now)
check(#a.queue>1)
for i=#a.queue,2,-1 do b.receive("Alice",a.queue[i]) end
check(not q.Get(long.id))
b.receive("Alice",a.queue[1])
check(q.Get(long.id).text==long.text)
a.send(b)
check(q.RecordRead(q.Get(long.id)) and b.Tidecoin.Balance()==3)
b.RealOfficerSelf=function()return true end
a.IsOfficerName=function(who)return who=="Bob" end
check(q.Delete(long.id,q.Actor(),now))
b.send(a)
check(p.Get(long.id).deleted)
print("Guild notes: publishing, catch-up, receipts, likes, rewards and withdrawal OK")
