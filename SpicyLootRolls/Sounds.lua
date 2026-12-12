-- Spicy Loot Rolls: sounds. A library to pick from (the game's own sounds that Spicy Kill Streaks uses,
-- and its four stinger sets), and which one plays at each moment (Settings).
local _, ns = ...
local sounds = {}
ns.sounds = sounds

-- file: a game sound by file ID; kit: a SOUNDKIT name; media: one of ours under Media\
sounds.LIBRARY = {
  { key = "none", label = "None" },
  { key = "toast_legendary", label = "Legendary item toast", file = 1489461 },
  { key = "toast_azerite", label = "Azerite loot toast", file = 2174248 },
  { key = "challenge", label = "Challenge complete", file = 1600378 }, -- artifact forge: final trait unlocked
  { key = "trait", label = "Trait unlocked", file = 1489460 }, -- artifact forge: trait unlock
  { key = "chime", label = "Chime", file = 4191882 },
  { key = "flag", label = "Flag captured", file = 567423 },
  { key = "warmode_on", label = "War Mode on", file = 2177534 },
  { key = "warmode_off", label = "War Mode off", file = 2177533 },
  { key = "sizzle", label = "Sizzle", file = 566261 },
  { key = "drum", label = "Alarm drum", file = 1487136 },
  { key = "wardrum", label = "War drum", file = 567275 },
  { key = "readycheck", label = "Ready check", kit = "READY_CHECK" },
  { key = "raidwarning", label = "Raid warning", file = 567397 },
  { key = "murloc", label = "Murloc gurgle", path = "Sound\\Creature\\Murloc\\mMurlocAggroOld.ogg" },
  { key = "fanfare", label = "Fanfare", media = "Fanfare\\fanfare.ogg" }, -- ours: tools/make_fanfare.py
  { key = "sad", label = "Sad trombone", media = "Fanfare\\sad.ogg" },
}
sounds.STINGER_SETS = { { "stars", "Stars" }, { "inferno", "Inferno" }, { "blaster", "Blaster" }, { "synth", "Synth" } }
for _, set in ipairs(sounds.STINGER_SETS) do
  for level = 1, 5 do
    table.insert(sounds.LIBRARY, {
      key = set[1] .. level, label = set[2] .. " stinger " .. level,
      media = "Stingers\\" .. set[1] .. "\\" .. level .. ".ogg",
    })
  end
end

-- The moments, in the order Settings lists them, and what each plays by default
sounds.MOMENTS = {
  { key = "open", label = "A roll opens for you", default = "chime" },
  { key = "counted", label = "Your roll is counted", default = "stars2" },
  { key = "round", label = "A chat round starts", default = "wardrum" },
  { key = "derby", label = "The Murloc Derby starts", default = "murloc" },
  { key = "award", label = "An item is handed out", default = "toast_legendary" },
  { key = "won", label = "You win an item", default = "toast_azerite" },
  { key = "hundred", label = "Someone rolls a 100", default = "fanfare" },
  { key = "one", label = "Someone rolls a 1", default = "sad" },
}

function sounds.find(key)
  for _, s in ipairs(sounds.LIBRARY) do if s.key == key then return s end end
end

function sounds.choice(moment)
  local core = ns.core
  local picked = core.db and core.db.profile.sounds and core.db.profile.sounds[moment]
  if picked and sounds.find(picked) then return picked end
  for _, m in ipairs(sounds.MOMENTS) do if m.key == moment then return m.default end end
  return "none"
end

-- Play one library sound. Returns true if the game said it would play.
function sounds.playKey(key)
  local s = sounds.find(key)
  if not s or s.key == "none" then return false end
  local channel = "Master"
  local ok, played
  if s.file then ok, played = pcall(PlaySoundFile, s.file, channel)
  elseif s.path then ok, played = pcall(PlaySoundFile, s.path, channel)
  elseif s.media then ok, played = pcall(PlaySoundFile, ns.core.MEDIA .. s.media, channel)
  elseif s.kit then
    local id = type(SOUNDKIT) == "table" and SOUNDKIT[s.kit]
    if type(id) == "number" then ok, played = pcall(PlaySound, id, channel) end
  end
  return ok and played ~= false
end

-- Play the sound for a moment ("open", "counted", ...), unless sounds are off.
function sounds.play(moment)
  local core = ns.core
  if not core.db or not core.db.profile.sound then return end
  sounds.playKey(sounds.choice(moment))
end
