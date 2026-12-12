-- tools/preview/scene.lua: loads the addon in the smoke test's fake WoW (tests/smoke.lua),
-- opens one screen, and writes everything drawn to a JSON scene for tools/preview/render.js.
--   lua5.1 tools/preview/scene.lua <screen> <out.json> [tall] [clicks]
-- Screens: page:<id> (a page of the main window: home, loot, bis, raids, history, raiders, rolls,
-- sound, look, test, about, news; page:<id>+test in a test raid), and the roll windows in a test
-- raid (/slr test rolls): raid (control, results and the popup together), control, results, popup,
-- derby (the race part way), derby:end (the winner revealed); popup:lock (BIS already won tonight),
-- results:pug (chat rounds), popup:raider (a raider's popup in the leader's group test), popup:nobis
-- (BIS mode off), picks (a raider's "who picked what"), results:assist (an assist watching the roll). Add "@modern" for the roll windows' Modern look.
-- clicks: object ids to click, in turn, after the screen opens ("12,340"): the preview's
-- interactivity (the same run replayed, then those clicks: ids come out the same every time)
local screen, out, tall, clicks = arg[1] or "raid", arg[2] or "scene.json", arg[3] == "tall", arg[4] or ""

PREVIEW = {}
local W, H = 1366, tall and 2600 or 768

-- JSON ---------------------------------------------------------------------------------------
local function encode(v, ids)
	local t = type(v)
	if t == "nil" then return "null" end
	if t == "boolean" then return v and "true" or "false" end
	if t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then return "0" end
		return string.format("%.4f", v):gsub("%.?0+$", "")
	end
	if t == "string" then
		return '"' .. v:gsub('[%c"\\]', function(c)
			if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return "\\n" end
			return string.format("\\u%04x", c:byte())
		end) .. '"'
	end
	if t == "table" then
		if ids and ids[v] then return tostring(ids[v]) end -- (an object: its id)
		if #v > 0 or next(v) == nil then
			local parts = {}
			for i = 1, #v do parts[i] = encode(v[i], ids) end
			return "[" .. table.concat(parts, ",") .. "]"
		end
		local parts = {}
		for k, val in pairs(v) do parts[#parts + 1] = encode(tostring(k)) .. ":" .. encode(val, ids) end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return "null"
end

local KEYS = { "__name", "__w", "__h", "__wset", "__hset", "__scale", "__alpha", "__hid", "__layer", "__sub", "__level",
	"__strata", "__color", "__tex", "__vc", "__grad", "__blend", "__bdc", "__bdb", "__text", "__font", "__fontSize",
	"__flags", "__template", "__tc", "__so", "__jh", "__jv", "__ww", "__round", "__clip", "__vscroll", "__isRoot",
	"__disabled", "__gname", "__nomouse", "__ftemplate", "__checked", "__value", "__min", "__max" }

local function dump(path)
	local ids = {}
	for _, o in ipairs(OBJECTS) do ids[o] = o.__id end
	local list = {}
	for _, o in ipairs(OBJECTS) do
		local e = { id = o.__id, parent = o.__parent and ids[o.__parent] or nil, scrollParent = o.__scrollParent and ids[o.__scrollParent] }
		for _, k in ipairs(KEYS) do
			local v = rawget(o, k)
			if v ~= nil then e[k:sub(3)] = v end
		end
		if o.__backdrop then e.backdrop = { edgeSize = o.__backdrop.edgeSize or 0, bgFile = o.__backdrop.bgFile, edgeFile = o.__backdrop.edgeFile } end
		if o.__scripts and o.__scripts.OnClick then e.click = true end
		local points = {}
		for _, p in ipairs(o.__points or {}) do
			local rel = p.rel
			if type(rel) == "string" then rel = rawget(_G, rel) end
			points[#points + 1] = { point = p.point, rel = rel and ids[rel] or nil, relPoint = p.relPoint, x = p.x, y = p.y }
		end
		if #points > 0 then e.points = points end
		list[#list + 1] = e
	end
	local fh = assert(io.open(path, "w"))
	fh:write(encode({ width = W, height = H, screen = screen, objects = list }))
	fh:close()
end

-- Screens ------------------------------------------------------------------------------------
local function place(f, point, x, y)
	if not f then return end
	f:ClearAllPoints()
	f:SetPoint(point, UIParent, point, x, y)
end

function PREVIEW.run(env)
	local ns, runTimers = env.ns, env.runTimers
	UIParent.__w, UIParent.__h = W, H
	local ui, test = ns.ui, ns.testMode
	local function settle() for _ = 1, 12 do runTimers() end end
	local shown = screen
	if shown:find("@modern", 1, true) then
		shown = shown:gsub("@modern", "")
		ui.setTheme("spicy")
	end
	RAID_CLASS_COLORS = {
		WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, PALADIN = { r = 0.96, g = 0.55, b = 0.73 },
		HUNTER = { r = 0.67, g = 0.83, b = 0.45 }, ROGUE = { r = 1, g = 0.96, b = 0.41 },
		PRIEST = { r = 1, g = 1, b = 1 }, SHAMAN = { r = 0, g = 0.44, b = 0.87 },
		MAGE = { r = 0.25, g = 0.78, b = 0.92 }, WARLOCK = { r = 0.53, g = 0.53, b = 0.93 },
		DRUID = { r = 1, g = 0.49, b = 0.04 },
	}
	ITEM_QUALITY_COLORS = { [3] = { r = 0, g = 0.44, b = 0.87 }, [4] = { r = 0.64, g = 0.21, b = 0.93 }, [5] = { r = 1, g = 0.5, b = 0 } }
	-- SLR_CLEAN=1: no test markers (TEST MODE banner, the popup's TEST line), for listing screenshots
	ns.test.quiet = os.getenv("SLR_CLEAN") == "1"
	local kind, name = shown:match("^([%w]+):?(.*)$")
	local function only(...)
		local keep = {}
		for _, k in ipairs({ ... }) do keep[k] = true end
		for k, f in pairs(ui.windows) do if not keep[k] and f.Hide then f:Hide() end end
	end
	if kind == "page" then
		-- a page of the main window; "page:loot+test" in a test raid
		local id, extra = name:match("^([%w]+)%+?(.*)$")
		if extra == "test" then test.start("rolls"); settle() end
		ns.window.show(id ~= "" and id or "home")
		settle()
		only()
		if tall then ns.window.frame:SetHeight(H / 0.85 - 40); ns.window.show(id ~= "" and id or "home", true) end
	elseif shown == "popup:raider" or shown == "popup:nobis" or shown == "picks" or shown == "results:assist" then
		-- a raider (or an assist) watching the leader's roll: popup:raider in a group test,
		-- popup:nobis with BIS mode off, picks (who picked what), results:assist
		IsInGroup = function() return true end
		IsInRaid = function() return true end
		UnitIsGroupLeader = function(unit) return unit ~= "player" end
		UnitIsGroupAssistant = function() return shown == "results:assist" end
		GetRaidRosterInfo = function(i)
			if i == 1 then return "Tester", 0, 1, 60, "Warrior", "WARRIOR", "Molten Core", true end
			if i == 2 then return "Lead", 2, 1, 60, "Mage", "MAGE", "Molten Core", true end
		end
		local flags = shown == "popup:raider" and "~T" or shown == "popup:nobis" and "~N" or ""
		if shown == "popup:raider" then ns.core.receive("T~Player-1-000000AA~on~Fake players answer and roll.", "RAID", "Lead") end
		ns.core.receive("O~Player-1-000000AA~555111~item:19145~30" .. flags, "RAID", "Lead")
		ns.core.receive("M~Player-1-000000AA~555111~1~1~Player-1-00000001:5:5:0:0:0", "RAID", "Lead")
		ns.core.receive("S~Player-1-000000AA~555111~1~1~2~6~MS~0~Ashveil:MAGE:BIS:71:81:5/5/0:rl,Brannoc:PALADIN:BIS:92:92:0/0/0:al,"
			.. "Nyra:PRIEST:BIS:88:88:0/0/0:el,Lirael:PRIEST:MS:58:73:5/10/0:r,Kestrin:WARLOCK:MS:61:61:0/0/0:cp", "RAID", "Lead")
		ns.core.receive("S~Player-1-000000AA~555111~1~2~2~6~MS~0~Tamsin:WARLOCK:MS:52:57:5/0/0:r,Dorn:DRUID:OS:::0/0/0:,"
			.. "Mirrin:SHAMAN:PASS:::0/0/0:,Quell:ROGUE:PASS:::0/0/0:", "RAID", "Lead")
		settle()
		ns.window.hide()
		local key = shown == "picks" and "picks" or shown == "results:assist" and "results" or "popup"
		ui.open(key)
		only(key)
		place(ui.windows[key], "CENTER", 0, 0)
	elseif kind == "raid" or kind == "control" or kind == "results" or kind == "popup" then
		test.start(name ~= "" and name or "rolls")
		settle()
		if kind == "raid" then
			W, H = 1366, 1260
			UIParent.__w, UIParent.__h = W, H
			ns.window.hide()
			place(ui.windows.control, "TOPLEFT", 20, -20)
			place(ui.windows.results, "TOPRIGHT", -20, -20)
			place(ui.windows.popup, "BOTTOMRIGHT", -20, 20)
		else
			ns.window.hide()
			ui.open(kind)
			only(kind)
			place(ui.windows[kind], "CENTER", 0, 0)
		end
	elseif kind == "derby" then
		test.start("derby")
		settle()
		ns.window.hide()
		local f = ui.windows.derby or rawget(_G, "SpicyLootRolls_derby_1")
		for _, o in ipairs(OBJECTS) do
			if o.__shown and o.__scripts and o.__scripts.OnUpdate and o.__name and tostring(o.__name):find("derby") then f = o end
		end
		if f and f.__scripts.OnUpdate then
			local secs = name == "end" and 5 or 2.4
			for _ = 1, secs * 20 do f.__scripts.OnUpdate(f, 0.05) end
		end
		only()
	elseif kind == "splash" then
		ns.window.hide()
		only()
		if name == "one" then ui.splash("OOF. A 1.", "Ozzle rolled a 1", false)
		else ui.splash("NAT 100!", "Dorn rolled a 100", true) end
	else
		error("unknown screen: " .. tostring(screen))
	end
	for id in clicks:gmatch("%d+") do
		local o = OBJECTS[tonumber(id)]
		if o and o.__scripts.OnClick then
			local ok, err = pcall(o.__scripts.OnClick, o, "LeftButton")
			if not ok then io.stderr:write("click " .. id .. ": " .. tostring(err) .. "\n") end
			settle()
		end
	end
	dump(out)
end

-- Load the addon in the fake WoW, logged in; tests/smoke.lua then calls PREVIEW.run
local here = debug.getinfo(1, "S").source:match("^@(.*)/tools/preview/scene%.lua$") or "."
arg = { here .. "/SpicyLootRolls" }
dofile(here .. "/tests/smoke.lua")
