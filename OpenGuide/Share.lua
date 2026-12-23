-- Open Guide: share codes ("!OG1!" + base64(deflate(serialize(guide)))), like WeakAuras strings.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local S = {}
GF.Share = S

S.PREFIX = "!OG1!"
S.OLD_PREFIX = "!GPF1!"          -- codes made while the addon was called Guide Path Forever: the same format
S.MAX_CODE = 90000

local function Libs()
  local ls, ld = LibStub("LibSerialize"), LibStub("LibDeflate")
  return ls, ld
end

function S.Encode(guide)
  local ok, err = GF.Guide.Validate(guide)
  if not ok then return nil, err end
  local ls, ld = Libs()
  local packed = ld:CompressDeflate(ls:Serialize(guide), { level = 9 })
  return S.PREFIX .. ld:EncodeForPrint(packed)
end

-- guide or nil, error. Nothing is run: the string is decoded into plain data and validated.
function S.Decode(code)
  if type(code) ~= "string" then return nil, "no code" end
  code = code:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s", "")
  if #code > S.MAX_CODE then return nil, "code too long" end
  local head = code:match("^(!OG%d+!)") or code:match("^(!GPF%d+!)")
  if not head then return nil, "not an Open Guide code (starts with " .. S.PREFIX .. ")" end
  if head ~= S.PREFIX and head ~= S.OLD_PREFIX then return nil, "made by a newer version of the addon" end
  local ls, ld = Libs()
  local packed = ld:DecodeForPrint(code:sub(#head + 1))
  if not packed then return nil, "damaged code" end
  local raw = ld:DecompressDeflate(packed)
  if not raw or #raw > 400000 then return nil, "damaged code" end
  local ok, guide = ls:Deserialize(raw)
  if not ok then return nil, "damaged code" end
  local valid, err = GF.Guide.Validate(guide)
  if not valid then return nil, err end
  return guide
end
