local ADDON, BT = ...
-- Transport only: never grants authority. The private inflater rejects output
-- above MAX_RAW before expanding it, including stored and back-reference blocks.
local L, M = BT.PrivateDeflate, {}
BT.Compression = M
M.MAX_RAW = 25024
M.MAX_WIRE = math.ceil(M.MAX_RAW * 4 / 3) + 1
function M.Pack(raw, fast)
  if not L or type(raw) ~= "string" or #raw == 0 or #raw > M.MAX_RAW then return nil end
  local level = fast and 3 or (#raw >= 1024 and 9 or 5)
  local ok, packed = pcall(L.CompressDeflate, L, raw, {level=level})
  if not ok or type(packed) ~= "string" then return nil end
  local mode = #packed < #raw and "D" or "U"
  return mode .. L:EncodeForPrint(mode == "D" and packed or raw)
end
function M.Unpack(wire, expected)
  if not L or type(expected) ~= "number" or expected ~= math.floor(expected)
    or expected < 1 or expected > M.MAX_RAW or type(wire) ~= "string"
    or #wire < 2 or #wire > M.MAX_WIRE or not wire:match("^[DU][a-zA-Z0-9()]+$") then return nil end
  local data = L:DecodeForPrint(wire:sub(2))
  if not data or L:EncodeForPrint(data) ~= wire:sub(2) then return nil end
  if wire:sub(1,1) == "D" then
    local ok, decoded, remaining = pcall(L.DecompressDeflate, L, data)
    if not ok or type(decoded) ~= "string" or remaining ~= 0 then return nil end
    data = decoded
  end
  if #data ~= expected then return nil end
  return data
end
