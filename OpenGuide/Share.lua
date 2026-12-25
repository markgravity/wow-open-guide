-- Open Guide: share codes ("!OG1!" + base64(deflate(serialize(guide)))), like WeakAuras strings.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local S = {}
GF.Share = S

-- A code can hold a second value after the guide: a table of extras. Addons before 1.2 read the guide and pass over it, while they
-- refuse a guide with a field they do not know. So what a guide can do without goes there: `video`.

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
  local plain, extras = guide, nil
  if guide.video then
    plain, extras = {}, { video = guide.video }
    for k, v in pairs(guide) do if k ~= "video" then plain[k] = v end end
  end
  local packed = ld:CompressDeflate(extras and ls:Serialize(plain, extras) or ls:Serialize(plain), { level = 9 })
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
  local ok, guide, extras = ls:Deserialize(raw)
  if not ok then return nil, "damaged code" end
  -- an extra this addon does not know (a newer one made the code) is left out, the guide still works
  if type(guide) == "table" and type(extras) == "table" and GF.Guide.ValidVideo(extras.video) then guide.video = extras.video end
  local valid, err = GF.Guide.Validate(guide)
  if not valid then return nil, err end
  return guide
end
