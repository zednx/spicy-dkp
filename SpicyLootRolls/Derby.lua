-- Spicy Loot Rolls: the Murloc Derby. When an item is handed out, the top contenders race as named
-- murlocs, then a banner reveals the winner. Pure theatre: the result is decided first and the winner
-- always crosses the line first.
local _, ns = ...
local derby = {}
ns.derby = derby
local core, T = ns.core, ns.theme

local MURLOC = "Interface\\Icons\\INV_Misc_Head_Murloc_01"
local RACE, HOLD = 4.6, 4.5 -- seconds racing, seconds the banner stays
local LANE_W = 400 -- (worked out from the window's width in build)

local frame

local function build()
  local W, H = 560, 316
  local f = T.window("derby", W, H, "THE MURLOC DERBY", " ")
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  local pad = f.pad
  LANE_W = W - pad * 2 - 104 - 30 - 8 -- names, the track, the murloc at the line
  f.lanes = {}
  for i = 1, 4 do
    local lane = CreateFrame("Frame", nil, f)
    lane:SetSize(W - pad * 2, 44)
    lane:SetPoint("TOPLEFT", pad, f.top - 4 - (i - 1) * 46)
    lane.name = T.text(lane, 13, "text")
    lane.name:SetPoint("TOPRIGHT", lane, "TOPLEFT", 96, -6)
    lane.name:SetJustifyH("RIGHT")
    lane.score = T.text(lane, 10, "muted")
    lane.score:SetPoint("TOPRIGHT", lane.name, "BOTTOMRIGHT", 0, -2)
    local track = lane:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("BOTTOMLEFT", 104, 4)
    track:SetSize(LANE_W + 30, 1)
    track:SetColorTexture(1, 1, 1, 0.18)
    lane.murloc = lane:CreateTexture(nil, "ARTWORK")
    lane.murloc:SetTexture(MURLOC)
    lane.murloc:SetSize(30, 30)
    lane.murloc:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.lanes[i] = lane
  end
  -- the finish line
  f.finish = f:CreateTexture(nil, "ARTWORK")
  f.finish:SetColorTexture(1, 1, 1, 0.8)
  f.finish:SetSize(3, 4 * 46)
  f.finish:SetPoint("TOPLEFT", pad + 104 + LANE_W + 30, f.top - 4)
  -- the banner
  f.banner = CreateFrame("Frame", nil, f, "BackdropTemplate")
  T.paint(f.banner, "strong")
  f.banner:SetSize(380, 116)
  f.banner:SetPoint("CENTER", 0, -14)
  f.banner:SetFrameLevel(f:GetFrameLevel() + 20)
  f.shout = T.head(f.banner, 34, "MRGLGLGL!")
  f.shout:SetPoint("TOP", 0, -12)
  f.who = T.text(f.banner, 16, "text")
  f.who:SetPoint("TOP", f.shout, "BOTTOM", 0, -6)
  f.what = T.text(f.banner, 12, "text")
  f.what:SetPoint("TOP", f.who, "BOTTOM", 0, -4)
  f.how = T.text(f.banner, 11, "muted")
  f.how:SetPoint("TOP", f.what, "BOTTOM", 0, -4)
  f.skip = T.button(f, "Skip", "secondary", function() f:Hide() end, 70, 22)
  f.skip:SetPoint("BOTTOMRIGHT", -pad, pad - 4)
  return f
end

function derby.reset()
  if frame then frame:Hide() end
  frame = nil
end

-- Each runner's progress at time t (0..1). The winner finishes first; the others start faster, so
-- the lead changes hands on the way.
local function progress(i, t)
  local finish = RACE - 0.9 + (i - 1) * 0.3 -- the winner (i = 1) arrives first
  local x = math.min(1, t / finish)
  if i == 1 then return x * x * (3 - 2 * x) * 0.85 + x * 0.15 end -- slow start, strong finish
  local wobble = math.sin(t * (2 + i)) * 0.03 * (1 - x)
  return math.min(1, math.max(0, 1 - (1 - x) ^ (1.6 + i * 0.2) + wobble))
end

-- d = { winner, class, info, tier, roll, total, mods, runners = { { name, class, total }, ... } }
function derby.play(d)
  frame = frame or build()
  local f = frame
  local runners = d.runners or {}
  -- lanes in a shuffled order, so the winner isn't always on top
  local order = {}
  for i = 1, #runners do order[i] = i end
  for i = #order, 2, -1 do local j = math.random(1, i); order[i], order[j] = order[j], order[i] end
  for lane = 1, 4 do
    local l = f.lanes[lane]
    local idx = order[lane]
    local r = idx and runners[idx]
    l:SetShown(r ~= nil)
    if r then
      l.runner = idx
      local cr, cg, cb = core.classColor(r.class)
      l.name:SetText(r.name)
      l.name:SetTextColor(cr, cg, cb)
      l.score:SetText(r.total or "")
    end
  end
  f.finish:SetHeight(#runners * 46)
  f.sub:SetText((d.info and d.info.link or "") .. ((d.test and not ns.test.quiet) and "  |cff888888(test)|r" or ""))
  f.banner:Hide()
  local cr, cg, cb = core.classColor(d.class)
  f.who:SetText(string.format("|cff%02x%02x%02x%s|r wins", math.floor(cr * 255), math.floor(cg * 255), math.floor(cb * 255), d.winner or "?"))
  f.what:SetText(d.info and d.info.link or "")
  local how = (d.tier or "") .. " · " .. tostring(d.roll or "")
  if d.mods and d.mods ~= "" then how = how .. " " .. d.mods end
  f.how:SetText(how .. " = " .. tostring(d.total or ""))
  f:Show()
  core.sound("derby")
  local t, revealed = 0, false
  f:SetScript("OnUpdate", function(self, el)
    t = t + el
    for _, l in ipairs(f.lanes) do
      if l:IsShown() then
        local p = progress(l.runner, t)
        local bob = math.abs(math.sin(t * 11 + l.runner)) * 4
        l.murloc:ClearAllPoints()
        l.murloc:SetPoint("BOTTOMLEFT", l, "BOTTOMLEFT", 104 + p * LANE_W, 4 + bob)
      end
    end
    if t >= RACE and not revealed then
      revealed = true
      f.banner:Show()
      core.sound("award")
    end
    if t >= RACE + HOLD then self:SetScript("OnUpdate", nil); self:Hide() end
  end)
end
