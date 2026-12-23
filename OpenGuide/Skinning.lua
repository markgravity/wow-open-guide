-- Skinning has no recipes: the skill rises by skinning beasts of the right level.
-- Rule (the server's gathering code): a creature of level L needs skill R(L) to be skinned,
--   L < 10: 0, L 10-19: (L-10)*10, L >= 20: L*5
-- and the skill rises with the colour chance (< R+25 sure, < R+50 75%, < R+100 25%, else none).
local GF = OpenGuide
local S = {}
GF.Skinning = S

function S.Required(level)
  if level < 10 then return 0 elseif level < 20 then return (level - 10) * 10 end
  return level * 5
end

-- The creature level to farm at `skill`: the highest one you can still skin (best chance)
function S.BestLevel(skill)
  local best = 1
  for level = 1, 60 do if S.Required(level) <= skill then best = level end end
  return best
end

-- steps: { { from, to, level, kills } }, skill-ups at 1 / chance per point
function S.Plan(from, to)
  local steps, cur = {}, nil
  for skill = from, to - 1 do
    local level = S.BestLevel(skill)
    local over = skill - S.Required(level)
    local chance = over < 25 and 1 or over < 50 and 0.75 or over < 100 and 0.25 or 0
    if chance > 0 then
      if cur and cur.level == level then
        cur.to = skill + 1; cur.kills = cur.kills + 1 / chance
      else
        cur = { from = skill, to = skill + 1, level = level, kills = 1 / chance }
        steps[#steps + 1] = cur
      end
    end
  end
  for _, s in ipairs(steps) do s.kills = math.ceil(s.kills - 1e-9) end
  return steps
end
return S
