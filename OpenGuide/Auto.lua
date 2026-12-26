-- Open Guide: takes and hands in the quests of the current step by itself (/og auto, off by default). Only a quest the step names with
-- its id, only while that objective is open; a quest with a choice of rewards or with money to pay stays open for the player. Holding
-- Shift while talking leaves everything to him.
OpenGuide = OpenGuide or {}
local GF = OpenGuide
local Q = {}
GF.Auto = Q

function Q.On() return GF.DB().ui.autoQuest and true or false end

-- quest id -> "accept" | "turnin": what the current step still wants
function Q.Wanted()
  local out = {}
  GF.Run.Evaluate() -- the window can open before the quest log has told the runner
  GF.Run.Open("quest", function(d) if d.state ~= "complete" then out[d.id] = d.state end end)
  return out
end

local on = {}
-- a list of quests at an NPC: open the one the step wants
function on.GOSSIP_SHOW(want)
  for _, q in ipairs(C_GossipInfo.GetActiveQuests() or {}) do
    if want[q.questID] == "turnin" and q.isComplete then return C_GossipInfo.SelectActiveQuest(q.questID) end
  end
  for _, q in ipairs(C_GossipInfo.GetAvailableQuests() or {}) do
    if want[q.questID] == "accept" then return C_GossipInfo.SelectAvailableQuest(q.questID) end
  end
end
function on.QUEST_GREETING(want)
  for i = 1, GetNumActiveQuests() do
    local _, complete = GetActiveTitle(i)
    if complete and want[GetActiveQuestID(i)] == "turnin" then return SelectActiveQuest(i) end
  end
  for i = 1, GetNumAvailableQuests() do
    if want[(select(5, GetAvailableQuestInfo(i)))] == "accept" then return SelectAvailableQuest(i) end
  end
end
function on.QUEST_DETAIL(want)
  if want[GetQuestID()] ~= "accept" then return end
  if QuestGetAutoAccept and QuestGetAutoAccept() then if AcknowledgeAutoAcceptQuest then AcknowledgeAutoAcceptQuest() end else AcceptQuest() end
end
function on.QUEST_PROGRESS(want)
  if want[GetQuestID()] == "turnin" and IsQuestCompletable() then CompleteQuest() end
end
function on.QUEST_COMPLETE(want)
  if want[GetQuestID()] ~= "turnin" or (GetQuestMoneyToGet and GetQuestMoneyToGet() or 0) > 0 then return end
  local choices = GetNumQuestChoices()
  if choices <= 1 then GetQuestReward(choices) end
end

function Q.OnEvent(event)
  if not Q.On() or not GF.Run.Guide() or IsShiftKeyDown() then return end
  local want = Q.Wanted()
  if next(want) then on[event](want) end
end

function Q.Toggle()
  local ui = GF.DB().ui
  ui.autoQuest = not ui.autoQuest or nil
  GF.Print("quests of the current step are " .. (Q.On() and "taken and handed in for you (hold Shift to do it yourself)" or "left to you"))
  if GF.Picker then GF.Picker.Refresh() end
end

local ev = CreateFrame("Frame")
for event in pairs(on) do pcall(ev.RegisterEvent, ev, event) end
ev:SetScript("OnEvent", function(_, event) GF.Safe(Q.OnEvent, event) end)
