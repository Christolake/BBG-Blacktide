local _,BT=...
local M={}
BT.Modules=M

-- Stable navigation IDs. Settings labels are presentation only.
M.navigation={
  {id="administration",key="tab_announce"},
  {id="roster",key="tab_players"},
  {id="social",key="tab_roleplay"},
  {id="professions",key="tab_professions"},
  {id="raidRewards",key="tab_spoils"},
  {id="settings",key="tab_settings"},
}

-- Internal API version, independent of the addon and network versions.
-- Resolve on use so the core does not depend on addon load order.
-- Registration grants no authority. Each operation keeps its existing gates.
local definitions={
  administration={
    version=1,
    Reader={
      Vault={"Vault","Open"},
      LocalTab={"Vault","Latest"},
      SisterTab={"Vault","Remote"},
    },
    Engine={OfficerGuide={"Welcome","Officer"}},
    Protocol={RequestTab={"Vault","Request"}},
  },
  deeds={
    version=1,
    Reader={
      Book={"LoreUI","Open"},
      Stories={"Lore","View"},
      ReadNote={"PlacedNotesUI","Read"},
    },
    Engine={
      Notes={"PlacedNotesUI","Slash"},
      Drafts={"LoreDraftsUI","Open"},
      Inbox={"LoreInboxUI","Open"},
    },
    -- Placed notes remain local. This is the existing Deeds protocol only.
    Protocol={WantsDocument={"Lore","WantsDocument"}},
  },
}

function M.Resolve(id,version,layer,operation)
  local module=definitions[id]
  if not module or module.version~=version then return end
  local routes=module[layer]
  local binding=type(routes)=="table" and routes[operation]
  if not binding then return end
  local provider=BT[binding[1]]
  local fn=provider and provider[binding[2]]
  if type(fn)=="function" then return fn end
end

function M.Call(id,layer,operation,...)
  local fn=M.Resolve(id,1,layer,operation)
  if not fn then return false end
  return true,fn(...)
end
