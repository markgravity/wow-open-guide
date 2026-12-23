-- Our own auction house scan (owner decision: prices come from the player's own scan, no other addon needed).
-- One full scan (C_AuctionHouse.ReplicateItems, the server allows one in 15 minutes), kept only for the
-- items our recipes use: the market price = what the cheapest quarter of the listings ask on average.
local GF = OpenGuide
local M = {}
GF.Prices = M

local AH = C_AuctionHouse
local EVERY, CHUNK, SHARE = 15 * 60, 2000, 0.25
local scan = { state = "idle" }

local function wanted()
  local set = {}
  for _, r in pairs(GF.Data.recipes) do
    set[r[3]] = true
    local reag = r[12]
    for i = 1, #reag, 2 do set[reag[i]] = true end
  end
  return set
end

function M.Prices() return GF.DB().prices end

function M.Age(id)
  local p = GF.DB().prices[id]
  return p and (time() - p.at) or nil
end

function M.Wait()
  local at = GF.DB().scannedAt
  return at and math.max(0, at + EVERY - time()) or 0
end

function M.Available() return AH ~= nil and AH.ReplicateItems ~= nil end

function M.Text()
  if scan.state == "idle" then
    local at = GF.DB().scannedAt
    return at and ("Prices scanned " .. math.floor((time() - at) / 3600) .. " h ago") or "No price scan yet"
  end
  if scan.state == "waiting" or not scan.total or scan.total == 0 then return "Scanning: waiting for the server..." end
  return ("Scanning: %d / %d"):format(scan.read, scan.total)
end

function M.Scan()
  if not M.Available() then GF.Print("this client has no auction house scan.") return false end
  if not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then GF.Print("open the auction house first.") return false end
  if scan.state ~= "idle" then GF.Print("already scanning.") return false end
  local wait = M.Wait()
  if wait > 0 then GF.Print("the server allows one scan in 15 minutes: again in " .. math.ceil(wait / 60) .. " min.") return false end
  scan.state, scan.read, scan.total, scan.want = "waiting", 0, nil, wanted()
  GF.DB().scannedAt = time()
  AH.ReplicateItems()
  GF.Print("scanning the auction house...")
  return true
end

local function summarize(list)
  table.sort(list, function(a, b) return a[1] < b[1] end)
  local total = 0
  for _, l in ipairs(list) do total = total + l[2] end
  local want, got, sum = math.max(1, total * SHARE), 0, 0
  for _, l in ipairs(list) do
    local take = math.min(l[2], want - got)
    if take <= 0 then break end
    sum, got = sum + l[1] * take, got + take
  end
  return list[1][1], math.floor(sum / got + 0.5), total
end

local function finish()
  local n = 0
  for id, list in pairs(scan.by) do
    local low, market, qty = summarize(list)
    GF.DB().prices[id] = { low = math.floor(low), market = market, n = qty, at = time() }
    n = n + 1
  end
  GF.Print(("scan done: %d auctions, %d recipe items priced."):format(scan.read, n))
  scan.state, scan.by = "idle", nil
  if GF.Touch then GF.Touch() end
  if GF.UI and GF.UI.Refresh then GF.UI.Refresh() end
end

local reader = CreateFrame("Frame")
reader:Hide()
reader:SetScript("OnUpdate", function()
  local last = math.min(scan.total - 1, scan.read + CHUNK - 1)
  for i = scan.read, last do
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemID = AH.GetReplicateItemInfo(i)
    if itemID and scan.want[itemID] and count and count > 0 and buyout and buyout > 0 then
      local list = scan.by[itemID]
      if not list then list = {}; scan.by[itemID] = list end
      list[#list + 1] = { buyout / count, count }
    end
  end
  scan.read = last + 1
  if scan.read >= scan.total then reader:Hide(); finish() end
end)

local ev = CreateFrame("Frame")
ev:RegisterEvent("REPLICATE_ITEM_LIST_UPDATE")
ev:RegisterEvent("AUCTION_HOUSE_CLOSED")
ev:SetScript("OnEvent", function(_, event)
  if event == "AUCTION_HOUSE_CLOSED" then
    reader:Hide(); scan.state, scan.by = "idle", nil
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" and scan.state == "waiting" then
    scan.state, scan.read, scan.by = "reading", 0, {}
    scan.total = AH.GetNumReplicateItems() or 0
    if scan.total == 0 then finish() else reader:Show() end
  end
end)

-- price table the planner reads: itemID -> copper a unit (market price), only fresh enough (14 days)
function M.ForPlanner()
  local out, now = {}, time()
  for id, p in pairs(GF.DB().prices) do
    if now - p.at < 14 * 86400 then out[id] = p.market end
  end
  return out
end
return M
