-- Will Scarlet's Bass Pro (WotLK 3.3.5a): where a fish is best caught. This file: the reckoning, the line in tooltips and the Alt-click. The window is Window.lua.
-- The places come from Data.lua (the server's own tables, tools/make-data.py).
-- The chances are for YOUR fishing skill: below (skill of the water + 95) part of the casts brings up junk, exactly as the server works it out. A school never does.
local _, ns = ...
local CAPITALS = { ["Stormwind City"] = "Alliance", ["Ironforge"] = "Alliance", ["Darnassus"] = "Alliance", ["The Exodar"] = "Alliance",
    ["Orgrimmar"] = "Horde", ["Undercity"] = "Horde", ["Thunder Bluff"] = "Horde", ["Silvermoon City"] = "Horde" }

local known                             -- the list of skills has nothing to tell while its header is closed: the last value stays
function ns.Skill()
    local fishing = GetSpellInfo(7620)
    for i = 1, GetNumSkillLines() do
        local name, header, _, rank, temporary, bonus = GetSkillLineInfo(i)
        if name == fishing and not header then known = rank + (temporary or 0) + (bonus or 0) end
    end
    return known
end

function ns.Percent(c)
    return (c >= 9.95 and "%.0f%%" or c >= 0.95 and "%.1f%%" or "%.2f%%"):format(c)
end

function ns.Reachable(zone)
    local side = CAPITALS[zone[1]]
    return not side or side == UnitFactionGroup("player")
end

-- the waters of a fish, the best for this player first
function ns.Waters(fish)
    local skill, here, land = ns.Skill(), GetRealZoneText()
    for _, zone in ipairs(ns.Zones) do if zone[1] == here then land = zone[2] end end
    local waters, any = {}, #fish.s > 0
    for _, w in ipairs(fish.w) do any = any or ns.Reachable(ns.Zones[w[1]]) end
    for _, w in ipairs(fish.w) do
        local zone, full = ns.Zones[w[1]], w[3] + 95
        if ns.Reachable(zone) or not any then       -- one that lives only in a city of the other side is still told
            local catch = skill and math.min(1, math.max(0.01, (skill / full) ^ 2)) or 1
            waters[#waters + 1] = { name = zone[1] .. (w[4] and " (" .. w[4] .. ")" or ""), zone = zone[1], part = w[4], chance = w[2] * catch, best = w[2], full = full, less = catch < 1, here = zone[1] == here,
                near = zone[1] == here and 0 or zone[2] == land and 1 or zone[2] >= 0 and 2 or 3 }
        end
    end
    table.sort(waters, function(a, b)
        if a.chance ~= b.chance then return a.chance > b.chance end
        if a.near ~= b.near then return a.near < b.near end
        if a.full ~= b.full then return a.full < b.full end
        return a.name < b.name
    end)
    return waters, skill
end

-- the zones of a school, those with the most of them first
function ns.SchoolZones(school)
    local names, here = {}, false
    for _, z in ipairs(school[3]) do
        if ns.Reachable(ns.Zones[z]) then names[#names + 1] = ns.Zones[z][1] end
        here = here or ns.Zones[z][1] == GetRealZoneText()
    end
    return names, here
end

local function Add(tooltip)
    tooltip:AddDoubleLine("Bass Pro", "Alt-click to see where", 1, 0.82, 0, 1, 1, 1)
    tooltip:Show()
end

local function Says(tooltip, text)
    for i = 2, tooltip:NumLines() do
        local line = _G[tooltip:GetName() .. "TextLeft" .. i]
        if line and (line:GetText() or ""):find(text, 1, true) then return true end
    end
end

local function Hidden() return BASSPRO_DB and BASSPRO_DB.hideTooltips end

local calls, done = {}, {}              -- of the recipe a tooltip shows now
local function OnItem(tooltip)
    if Hidden() then return end
    local name, link = tooltip:GetItem()
    local id = link and tonumber(link:match("item:(%d+)"))
    if not id then return end
    if ns.Fish[id] then return Add(tooltip) end
    if ns.Dish[id] then
        local first = _G[tooltip:GetName() .. "TextLeft1"]
        if first and name and (first:GetText() or ""):find(": " .. name, 1, true) then return end       -- the dish inside the tooltip of its recipe
        return Add(tooltip)
    end
    if ns.Scroll[id] and not done[tooltip] then
        -- the client tells of a recipe twice: when the dish is in the tooltip, and when all of it is. Ours belongs under all of it, below the ingredients
        calls[tooltip] = (calls[tooltip] or 0) + 1
        if calls[tooltip] > 1 or Says(tooltip, ns.Fish[ns.Scroll[id][1]].t) then
            done[tooltip] = true
            Add(tooltip)
        end
    end
end

local function OnSpell(tooltip)
    if Hidden() then return end
    local _, _, id = tooltip:GetSpell()
    if id and ns.Cooking[id] then Add(tooltip) end
end

for _, tooltip in ipairs({ GameTooltip, ItemRefTooltip }) do
    tooltip:HookScript("OnTooltipSetItem", OnItem)
    tooltip:HookScript("OnTooltipSetSpell", OnSpell)
    tooltip:HookScript("OnTooltipCleared", function(self) calls[self], done[self] = nil, nil end)
end

-- Alt-click on a fish, a dish or a recipe, wherever the game knows modified clicks (bags, bank, vendors, auctions, cooking window, chat links): the window opens at the fish
hooksecurefunc("HandleModifiedItemClick", function(link)
    if not link or not IsAltKeyDown() then return end
    local item, spell = tonumber(link:match("item:(%d+)")), tonumber(link:match("enchant:(%d+)") or link:match("spell:(%d+)"))
    local list = item and (ns.Fish[item] and { item } or ns.Dish[item] or ns.Scroll[item]) or spell and ns.Cooking[spell]
    if list then ns.Open(list) end
end)
