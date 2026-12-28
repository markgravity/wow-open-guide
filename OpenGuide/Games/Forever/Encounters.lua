-- Open Guide: dungeon bosses of WoW Forever. Inside an instance the game hides unit GUIDs, so a boss death is heard from
-- BOSS_KILL / ENCOUNTER_END, which name an encounter and no npc: encounter id (client DB2 DungeonEncounter) -> npc id.
if OpenGuide.Game.key ~= "forever" then return end
OpenGuide.ENCOUNTERS = {
  -- Wailing Caverns (map 43)
  [585] = 3671, -- Lady Anacondra
  [586] = 3669, -- Lord Cobrahn
  [587] = 3653, -- Kresh
  [588] = 3670, -- Lord Pythas
  [589] = 3674, -- Skum
  [590] = 3673, -- Lord Serpentis
  [591] = 5775, -- Verdan the Everliving
  [592] = 3654, -- Mutanus the Devourer
}
