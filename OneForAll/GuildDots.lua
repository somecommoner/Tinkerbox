-- Tinkerbox section, OneForAll: one guild dot per guildmate on the world
-- map, in the style you pick. KinFolk and OneForAll both draw guildmates
-- there, each only for people who run it, so someone with both showed twice
-- and the two kinds of dot looked and worked differently.
--
--   OneForAll style (the default): every guildmate is drawn by OneForAll
--   (the game's party blip in class colour, overlapping dots sharing one
--   tooltip). Guildmates only KinFolk knows about are handed to OneForAll,
--   and KinFolk's own world map dots are held back. Only while OneForAll's
--   "Guild members" option is on, or nobody would be drawn. KinFolk's
--   minimap dots and zone count markers are left alone.
--
--   KinFolk style: a guildmate with a KinFolk dot gets no OneForAll dot.
--   Guildmates with only OneForAll (or OpenMap) still show through it.
--
-- OneForAll keeps its guild map list in OneForAll.MapGuild._members (and
-- _openMap for OpenMap users) and draws it in MapGuild.Refresh. This wraps
-- Refresh: entries are added or set aside while it draws and put straight
-- back after, so nothing else in OneForAll changes. KinFolk's dots are read
-- and held back through KinFolk/Pins.lua.

local _, ns = ...

local M = ns.Section({
    module = "oneforall",
    key = "kinfolkOneForAllDots",   -- its key from before it moved here
    title = "Guild dots",
    desc = "Guildmates who run KinFolk and OneForAll showed twice on the world map, and the two dots looked"
        .. " and worked differently. This shows one dot per guildmate, in the style picked below."
        .. " OneForAll style needs OneForAll's \"Guild members\" option on; KinFolk's minimap dots stay as they are.",
    needs = { "KinFolk" },  -- reads KinFolk's dots (KinFolk/Pins.lua)
})
if not M then
    return
end

local Pins = ns.KinFolkPins
local OFA = type(OneForAll) == "table" and OneForAll or nil
local GM = OFA and OFA.MapGuild
if type(GM) ~= "table" or type(GM.Refresh) ~= "function" or type(GM._members) ~= "table" then
    M:Fail("OneForAll's guild map looks different")
    return
end

local function Style()
    return M:Get("style", "oneforall")
end

-- OneForAll's own "Guild members" switch (qol.guildMap).
local function OneForAllMapOn()
    local qol = OFA.QoL
    if type(qol) ~= "table" or type(qol.Get) ~= "function" then
        return false
    end
    local ok, on = pcall(qol.Get, "guildMap")
    return ok and on and true or false
end

-- OneForAll draws KinFolk's guildmates: hold KinFolk's world dots back.
local function Takeover()
    return M:IsOn() and Style() == "oneforall" and OneForAllMapOn()
end

Pins.AddFilter(function(_, kindName)
    return kindName == "world" and Takeover()
end)

-- Guild roster: KinFolk key -> { name, cls, lvl }, read again when stale.
local roster, rosterAt, rosterDirty = {}, -1000, true

local function Roster()
    local t = GetTime()
    if not rosterDirty and t - rosterAt < 30 then
        return roster
    end
    rosterDirty, rosterAt = false, t
    wipe(roster)
    local count = GetNumGuildMembers and GetNumGuildMembers() or 0
    for i = 1, count do
        local ok, name, _, _, level, _, _, _, _, _, _, classFile = pcall(GetGuildRosterInfo, i)
        local key = ok and Pins.Key(name)
        if key then
            roster[key] = { name = name, cls = classFile, lvl = level }
        end
    end
    return roster
end

-- Where a KinFolk spot is in the world (for OneForAll's continent map),
-- worked out once per spot.
local worldCache = {}   -- key -> { map, x, y, cont, world }

local function WorldPos(key, map, x, y)
    local c = worldCache[key]
    if c and c.map == map and c.x == x and c.y == y then
        return c.cont, c.world
    end
    c = { map = map, x = x, y = y }
    if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local ok, cont, world = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
        if ok and cont and world then
            c.cont, c.world = cont, world
        end
    end
    worldCache[key] = c
    return c.cont, c.world
end

-- Wrapping OneForAll's Refresh ---------------------------------------------

local original = GM.Refresh
local lists = { GM._members, GM._openMap }
local changes = {}      -- list, name, old entry (nil = added), ...
local wasTakeover

local function Change(list, name, entry)
    changes[#changes + 1] = list
    changes[#changes + 1] = name
    changes[#changes + 1] = list[name] or false
    list[name] = entry
end

local function Restore()
    for i = #changes - 2, 1, -3 do
        changes[i][changes[i + 1]] = changes[i + 2] or nil
    end
    wipe(changes)
end

-- KinFolk style: leave out OneForAll's dot for anyone KinFolk shows.
local function SetAsideDoubles()
    for _, list in ipairs(lists) do
        if type(list) == "table" then
            local names = {}
            for name in pairs(list) do
                if Pins.HasWorldDot(name) then
                    names[#names + 1] = name
                end
            end
            for _, name in ipairs(names) do
                Change(list, name, nil)
            end
        end
    end
end

-- OneForAll style: hand OneForAll the guildmates only KinFolk shows.
local function AddKinFolkOnly()
    local known = {}
    for _, list in ipairs(lists) do
        if type(list) == "table" then
            for name in pairs(list) do
                local key = Pins.Key(name)
                if key then
                    known[key] = true
                end
            end
        end
    end
    local people = Roster()
    local t = GetTime()
    Pins.EachWorldDot(function(key, map, x, y)
        if not key or known[key] or type(map) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
            return
        end
        known[key] = true
        local who = people[key]
        local name = who and who.name or (key:gsub("^%l", string.upper))
        local cont, world = WorldPos(key, map, x, y)
        Change(GM._members, name, {
            map = map, x = x, y = y, t = t, cont = cont, world = world,
            cls = who and who.cls, lvl = who and who.lvl,
        })
    end)
end

-- Replaced now, while add-ons load: OneForAll hooks the world map with
-- GM.Refresh at login, so it picks this up.
GM.Refresh = function(...)
    local takeover = Takeover()
    if takeover ~= wasTakeover then
        -- (OneForAll's switch or ours changed: KinFolk's dots follow.)
        wasTakeover = takeover
        Pins.Refilter()
    end
    if M:IsOn() then
        if takeover then
            AddKinFolkOnly()
        elseif Style() == "kinfolk" then
            SetAsideDoubles()
        end
    end
    local ok, err = pcall(original, ...)
    Restore()
    if not ok then
        error(err, 0)
    end
end

-- Redraw once, soon, if the map is open: after a switch or style change,
-- or when a KinFolk dot comes or goes (so nothing lingers until
-- OneForAll's next 5 second tick).
local pending = false
local function Redraw()
    if pending or not (WorldMapFrame and WorldMapFrame:IsShown()) then
        return
    end
    pending = true
    C_Timer.After(0, function()
        pending = false
        GM.Refresh()
    end)
end

local function Update()
    wasTakeover = Takeover()
    Pins.Refilter()
    Redraw()
end

function M:OnToggle()
    Update()
end

Pins.OnChange(function(kindName)
    if kindName == "world" and M:IsOn() then
        Redraw()
    end
end)

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("GUILD_ROSTER_UPDATE")
frame:SetScript("OnEvent", function(_, event)
    if event == "GUILD_ROSTER_UPDATE" then
        rosterDirty = true
        return
    end
    local ok, why = Pins.Start()
    if not ok then
        M:Fail(why)
        return
    end
    Update()
end)

-- Options ---------------------------------------------------------------

function M:BuildOptions(body, below)
    local UI = ns.UI
    local choices = {
        { value = "oneforall", label = "OneForAll style: OneForAll draws everyone, KinFolk's map dots are hidden" },
        { value = "kinfolk", label = "KinFolk style: KinFolk's dot stays, OneForAll's double is hidden" },
    }
    local checks = {}
    local previous = below
    for i, choice in ipairs(choices) do
        local check = UI.Check(body)
        check:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", i == 1 and 0 or 0, i == 1 and -8 or 2)
        local label = UI.Text(body, "GameFontHighlight", choice.label)
        label:SetPoint("LEFT", check, "RIGHT", 2, 0)
        check:SetScript("OnClick", function()
            M:Set("style", choice.value)
            for _, other in ipairs(checks) do
                other:SetChecked(other.value == choice.value)
            end
            Update()
        end)
        check.value = choice.value
        checks[#checks + 1] = check
        previous = check
    end
    body:HookScript("OnShow", function()
        for _, check in ipairs(checks) do
            check:SetChecked(check.value == Style())
        end
    end)
    return 8 + 26 * #choices
end
