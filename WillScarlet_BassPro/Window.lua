-- The window and the minimap button of Will Scarlet's Bass Pro.   /bass   open / close      /bass minimap   show / hide the minimap button
local _, ns = ...
local ROWS, ROWH, ICON = 17, 22, "Interface\\Icons\\Trade_Fishing"
local GOLD, BORDER = { 1, 0.82, 0 }, { 0.65, 0.55, 0.35 }            -- as in Loremaster
local WIDE = 344                        -- the column of the details
local db, f, minimapButton
local list, chosen, search, hereOnly = {}, nil, "", false
local only                              -- the fish of one dish: only these in the list, until a tab or the search is used

local function Size(fr, w, h) fr:SetWidth(w); fr:SetHeight(h) end
local function ShowIf(fr, on) if on then fr:Show() else fr:Hide() end end

-- how good a fish is: here (the best water or school of this zone), or anywhere
local function Chance(fish, here)
    local best
    for _, w in ipairs(ns.Waters(fish)) do
        if (not here or w.here) and (not best or w.chance > best) then best = w.chance end
    end
    for _, school in ipairs(fish.s) do
        local names, isHere = ns.SchoolZones(school)
        if (isHere or not here and #names > 0) and (not best or school[2] > best) then best = school[2] end
    end
    return best
end

local function Fill()
    wipe(list)
    for id, fish in pairs(ns.Fish) do
        if (only and only[id]) or not only and (fish.f or db.other) and (search == "" or fish.t:lower():find(search, 1, true)) then
            local chance = Chance(fish, hereOnly)
            if chance then list[#list + 1] = { id = id, fish = fish, chance = chance } end
        end
    end
    table.sort(list, function(a, b)
        if hereOnly and a.chance ~= b.chance then return a.chance > b.chance end
        if a.fish.t ~= b.fish.t then return a.fish.t < b.fish.t end
        return a.id < b.id
    end)
end

local function DrawList()
    FauxScrollFrame_Update(f.scroll, #list, ROWS, ROWH)
    local offset = FauxScrollFrame_GetOffset(f.scroll)
    for i, row in ipairs(f.rows) do
        local e = list[i + offset]
        row.e = e
        ShowIf(row, e)
        if e then
            row.icon:SetTexture(GetItemIcon(e.id))
            row.text:SetText(e.fish.t)
            row.right:SetText(ns.Percent(e.chance))
            row.mark:SetAlpha(e.id == chosen and 0.25 or 0)
        end
    end
    f.none:SetText(#list > 0 and "" or hereOnly and "Nothing bites here." or "Nothing found.")
end

-- ------------------------------------------------------------------------------------------------ the details: sections of striped lines
local function Text(parent, font, x, y, w)
    local t = parent:CreateFontString(nil, "OVERLAY", font)
    t:SetPoint("TOPLEFT", x, y); t:SetWidth(w); t:SetJustifyH("LEFT")
    return t
end

local function Rule(parent, x, y, w)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetTexture("Interface\\Buttons\\WHITE8X8"); t:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.45)
    Size(t, w, 1); t:SetPoint("TOPLEFT", x, y)
    return t
end

local heads, lines, used, lined, bottom = {}, {}, 0, 0, 0      -- frames made so far, how many are in use, how far down the column is filled

local function Section(title, hint)
    used = used + 1
    local h = heads[used]
    if not h then
        h = CreateFrame("Frame", nil, f.column); Size(h, WIDE, 22)
        h.title = Text(h, "GameFontNormal", 4, -3, 160)
        h.hint = h:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); h.hint:SetPoint("TOPRIGHT", -6, -5)
        Rule(h, 0, -20, WIDE)
        heads[used] = h
    end
    if bottom > 0 then bottom = bottom + 12 end
    h:ClearAllPoints(); h:SetPoint("TOPLEFT", 0, -bottom)
    h.title:SetText(title); h.hint:SetText(hint)
    h:Show()
    bottom = bottom + 23
end

local function Line(name, chance, below, stripe, more)
    lined = lined + 1
    local l = lines[lined]
    if not l then
        l = CreateFrame("Frame", nil, f.column); l:SetWidth(WIDE)
        l.stripe = l:CreateTexture(nil, "BACKGROUND"); l.stripe:SetAllPoints(); l.stripe:SetTexture("Interface\\Buttons\\WHITE8X8")
        l.name = Text(l, "GameFontHighlightSmall", 8, -4, WIDE - 70)
        l.chance = l:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); l.chance:SetPoint("TOPRIGHT", -6, -4)
        l.more = l:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); l.more:SetPoint("TOPRIGHT", -52, -4); l.more:SetTextColor(0.69, 0.56, 0.31)
        l.below = Text(l, "GameFontDisableSmall", 8, -17, WIDE - 70)
        lines[lined] = l
    end
    l:ClearAllPoints(); l:SetPoint("TOPLEFT", 0, -bottom)
    l.stripe:SetVertexColor(1, 1, 1, stripe and 0.05 or 0)
    l.name:SetWidth(more and 165 or WIDE - 70); l.more:SetText(more or "")
    l.name:SetText(name); l.chance:SetText(chance); l.below:SetText(below or "")
    local high = below and below ~= "" and 22 + math.max(10, l.below:GetHeight()) or 20
    l:SetHeight(high)
    l:Show()
    bottom = bottom + high
end

local function Green(name) return name == GetRealZoneText() and "|cff4dff4d" .. name .. "|r" or name end

local function DrawDetail()
    local fish = chosen and ns.Fish[chosen]
    used, lined, bottom = 0, 0, 0
    ShowIf(f.icon, fish)
    f.name:SetText(fish and fish.t or "")
    f.note:SetText(fish and fish.n or "")
    f.name:ClearAllPoints(); f.name:SetPoint("TOPLEFT", 62, fish and fish.n and -13 or -21)     -- in the middle of the icon when there is no note
    if fish then
        f.icon.texture:SetTexture(GetItemIcon(chosen))
        if #fish.s > 0 then
            Section("Schools", "never any junk")
            for i, school in ipairs(fish.s) do
                local names = ns.SchoolZones(school)
                for k, name in ipairs(names) do names[k] = Green(name) end
                Line("|cff66ccff" .. school[1] .. "|r", ns.Percent(school[2]), table.concat(names, ", "), i % 2 == 0)
            end
        end
        local waters = ns.Waters(fish)
        if #waters > 0 then
            Section("Open water", "chance for each cast")
            for i, w in ipairs(waters) do
                Line(Green(w.zone), ns.Percent(w.chance), w.part, i % 2 == 0, w.less and ns.Percent(w.best) .. " with fishing " .. w.full)
            end
        end
    end
    for i = used + 1, #heads do heads[i]:Hide() end
    for i = lined + 1, #lines do lines[i]:Hide() end
    f.column:SetHeight(math.max(10, bottom + 4))
    f.detail:UpdateScrollChildRect()
end

local function Refresh()
    if not f or not f:IsShown() then return end
    local skill = ns.Skill()
    f.status:SetText(skill and "Your fishing: |cffffffff" .. skill .. "|r" or "You have not learned fishing")
    f.where:SetText("|cff4dff4d" .. (GetRealZoneText() or "") .. "|r")
    if hereOnly then f.near:LockHighlight(); f.all:UnlockHighlight() else f.all:LockHighlight(); f.near:UnlockHighlight() end      -- as in Loremaster
    Fill()
    if not chosen and list[1] then chosen = list[1].id end
    DrawList(); DrawDetail()
end

local function ToTop()
    f.scroll.offset = 0
    _G[f.scroll:GetName() .. "ScrollBar"]:SetValue(0)
end

local function Panel(x, y, w, h)
    local p = CreateFrame("Frame", nil, f)
    Size(p, w, h); p:SetPoint("TOPLEFT", x, y)
    p:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    p:SetBackdropColor(0, 0, 0, 0.6); p:SetBackdropBorderColor(BORDER[1], BORDER[2], BORDER[3], 1)
    return p
end

local function Button(parent, text, x, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    Size(b, 126, 24); b:SetPoint("TOPLEFT", x, -6); b:SetText(text); b:SetScript("OnClick", onClick)
    return b
end

local function LinkInChat(id)
    local link = IsModifiedClick("CHATLINK") and select(2, GetItemInfo(id))
    if link then ChatEdit_InsertLink(link) end
    return link
end

-- the cog left of the X, as in the collectors: a small menu that closes on any click outside it, on Esc (with the window) or when the window closes
local OPTIONS = { { "Hide tooltips", "hideTooltips" } }          -- text, saved as
local function MakeOptions(close)
    local cog = CreateFrame("Button", nil, f)
    f.cog = cog
    Size(cog, 20, 20); cog:SetPoint("RIGHT", close, "LEFT", 4, 0)
    cog:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton"); cog:SetPushedTexture("Interface\\Buttons\\UI-OptionsButton")
    cog:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    cog:GetPushedTexture():SetVertexColor(0.7, 0.7, 0.7)
    local menu = CreateFrame("Frame", nil, UIParent)
    f.menu = menu
    menu:SetFrameStrata("FULLSCREEN_DIALOG"); menu:SetFrameLevel(20); menu:Hide()
    menu:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    menu:EnableMouse(true)
    local catcher = CreateFrame("Button", nil, UIParent)          -- invisible, covers the screen behind the menu
    catcher:SetAllPoints(UIParent); catcher:SetFrameStrata("FULLSCREEN_DIALOG"); catcher:SetFrameLevel(10); catcher:Hide()
    catcher:RegisterForClicks("AnyUp")
    catcher:SetScript("OnClick", function() menu:Hide() end)
    menu:SetScript("OnShow", function() catcher:Show() end)
    menu:SetScript("OnHide", function() catcher:Hide() end)
    f:SetScript("OnHide", function() menu:Hide() end)
    menu.checks = {}
    for n, o in ipairs(OPTIONS) do
        local name = "BassProOption" .. n
        local cb = CreateFrame("CheckButton", name, menu, "UICheckButtonTemplate")
        Size(cb, 22, 22); cb:SetPoint("TOPLEFT", 8, -6 - (n - 1) * 22)
        _G[name .. "Text"]:SetText(o[1]); _G[name .. "Text"]:SetFontObject(GameFontNormalSmall)
        cb:SetScript("OnClick", function(self) db[o[2]] = self:GetChecked() and true or false end)
        menu.checks[n] = cb
    end
    Size(menu, 140, 14 + #OPTIONS * 22)
    cog:SetScript("OnClick", function(self)
        if menu:IsShown() then menu:Hide() return end
        for n, o in ipairs(OPTIONS) do menu.checks[n]:SetChecked(db[o[2]]) end
        menu:ClearAllPoints(); menu:SetPoint("TOPRIGHT", self, "BOTTOMRIGHT", 6, -2)
        menu:Show()
    end)
    cog:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText("Options"); GameTooltip:Show() end)
    cog:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Build()
    f = CreateFrame("Frame", "BassProFrame", UIParent)
    Size(f, 700, 520); f:SetPoint("CENTER"); f:SetFrameStrata("HIGH")
    f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 } })
    f:EnableMouse(true); f:SetMovable(true); f:SetClampedToScreen(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, "BassProFrame")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", -4, -4)
    MakeOptions(close)
    local banner = f:CreateTexture(nil, "ARTWORK"); banner:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header"); Size(banner, 300, 64); banner:SetPoint("TOP", f, "TOP", 0, 12)
    local head = f:CreateFontString(nil, "OVERLAY", "GameFontNormal"); head:SetPoint("TOP", banner, "TOP", 0, -14); head:SetText("Bass Pro")

    -- left: the tabs, the fish, the search
    local left = Panel(18, -34, 270, 468)
    f.all = Button(left, "All Fish", 6, function() hereOnly, only = false, nil; ToTop(); Refresh() end)
    f.near = Button(left, "This Zone", 138, function() hereOnly, only = true, nil; ToTop(); Refresh() end)
    f.search = CreateFrame("EditBox", "BassProSearch", left, "InputBoxTemplate")
    Size(f.search, 110, 20); f.search:SetPoint("BOTTOMLEFT", 14, 14); f.search:SetAutoFocus(false); f.search:SetMaxLetters(30)
    local hint = f.search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"); hint:SetPoint("LEFT", 2, 0); hint:SetText("Search...")
    f.search:SetTextInsets(0, 18, 0, 0)
    f.clear = CreateFrame("Button", nil, left, "UIPanelCloseButton"); Size(f.clear, 22, 22); f.clear:SetPoint("RIGHT", f.search, "RIGHT", 2, 0)      -- as in the collectors
    f.clear:SetFrameLevel(f.search:GetFrameLevel() + 2); f.clear:Hide()
    f.clear:SetScript("OnClick", function() f.search:SetText(""); f.search:ClearFocus(); hint:Show() end)
    f.search:SetScript("OnEditFocusGained", function() hint:Hide() end)
    f.search:SetScript("OnEditFocusLost", function(self) ShowIf(hint, self:GetText() == "") end)
    f.search:SetScript("OnEscapePressed", f.search.ClearFocus); f.search:SetScript("OnEnterPressed", f.search.ClearFocus)
    f.search:SetScript("OnTextChanged", function(self)
        local text = self:GetText():lower():gsub("^%s+", ""):gsub("%s+$", "")
        ShowIf(f.clear, self:GetText() ~= "")
        if text ~= search then search, only = text, nil; ToTop(); Refresh() end
    end)
    local other = CreateFrame("CheckButton", "BassProOther", left, "UICheckButtonTemplate")
    Size(other, 22, 22); other:SetPoint("BOTTOMLEFT", 134, 13)
    BassProOtherText:SetFontObject("GameFontNormalSmall"); BassProOtherText:SetText("Trophies, crates...")
    other:SetChecked(db.other)
    other:SetScript("OnClick", function(self) db.other = self:GetChecked() and true or false; only = nil; ToTop(); Refresh() end)

    Rule(left, 6, -34, 258)
    Rule(left, 6, -419, 258)
    f.scroll = CreateFrame("ScrollFrame", "BassProScroll", left, "FauxScrollFrameTemplate")
    f.scroll:SetPoint("TOPLEFT", 6, -40); Size(f.scroll, 232, ROWS * ROWH)
    f.scroll:SetScript("OnVerticalScroll", function(self, offset) FauxScrollFrame_OnVerticalScroll(self, offset, ROWH, DrawList) end)
    f.rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, left)
        Size(row, 232, ROWH); row:SetPoint("TOPLEFT", 6, -40 - (i - 1) * ROWH)
        row.stripe = row:CreateTexture(nil, "BACKGROUND"); row.stripe:SetAllPoints(); row.stripe:SetTexture("Interface\\Buttons\\WHITE8X8"); row.stripe:SetVertexColor(1, 1, 1, i % 2 == 0 and 0.05 or 0)
        row.mark = row:CreateTexture(nil, "BORDER"); row.mark:SetAllPoints(); row.mark:SetTexture("Interface\\Buttons\\WHITE8X8"); row.mark:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
        row.icon = row:CreateTexture(nil, "ARTWORK"); Size(row.icon, 18, 18); row.icon:SetPoint("LEFT", 4, 0)
        row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"); row.text:SetPoint("LEFT", 27, 0); Size(row.text, 158, 12); row.text:SetJustifyH("LEFT")
        row.right = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); row.right:SetPoint("RIGHT", -4, 0)
        row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row:SetScript("OnClick", function(self)
            if not self.e then return end
            if LinkInChat(self.e.id) then return end
            chosen = self.e.id
            BassProDetailScrollBar:SetValue(0)
            DrawList(); DrawDetail(); f.again = 1
        end)
        f.rows[i] = row
    end
    f.none = Text(left, "GameFontDisable", 16, -52, 220)

    -- right: the fish, its schools and waters, and at the foot what the chances are for
    local right = Panel(294, -34, 388, 468)
    f.icon = CreateFrame("Button", nil, right); Size(f.icon, 36, 36); f.icon:SetPoint("TOPLEFT", 14, -10)       -- pointed at: the fish itself; shift-click: into the chat line
    f.icon.texture = f.icon:CreateTexture(nil, "ARTWORK"); f.icon.texture:SetAllPoints()
    local rim = f.icon:CreateTexture(nil, "OVERLAY"); rim:SetTexture("Interface\\Buttons\\UI-Quickslot2"); Size(rim, 60, 60); rim:SetPoint("CENTER", 0, -1)
    f.icon:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    f.icon:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink("item:" .. chosen); GameTooltip:Show() end)
    f.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.icon:SetScript("OnClick", function() LinkInChat(chosen) end)
    f.name = Text(right, "GameFontNormalLarge", 62, -13, 312)
    f.note = Text(right, "GameFontHighlightSmall", 62, -32, 312); f.note:SetTextColor(1, 0.6, 0.2)
    f.detail = CreateFrame("ScrollFrame", "BassProDetail", right, "UIPanelScrollFrameTemplate")
    f.detail:SetPoint("TOPLEFT", 10, -60); Size(f.detail, WIDE, 372)
    f.column = CreateFrame("Frame", nil, f.detail); Size(f.column, WIDE, 10)
    f.detail:SetScrollChild(f.column)
    Rule(right, 6, -53, 376)
    Rule(right, 6, -439, 376)
    f.status = Text(right, "GameFontNormalSmall", 14, -448, 180)
    f.where = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); f.where:SetPoint("TOPRIGHT", -14, -448)
    f:SetScript("OnShow", function(self)
        for _, name in ipairs({ "LMFrame", "BMFrame", "PetCollectorFrame", "RecipeCollectorFrame", "BookwormFrame", "KeymasterFrame", "BassProFrame" }) do     -- only one of these windows at a time
            local other = _G[name]
            if other and other ~= self and other:IsShown() then other:Hide() end
        end
        Refresh(); self.again = 2
    end)
    f:SetScript("OnUpdate", function(self)              -- the client only knows how high a text is once it was drawn: the first two frames set the lines again
        if not self.again then return end
        self.again = self.again > 1 and self.again - 1 or nil
        DrawDetail()
    end)
end

local function Toggle()
    if not f then Build() end
    ShowIf(f, not f:IsShown())
end

-- opens at these fish (of an Alt-click): one is shown in the full list, those of a dish are a list of their own
function ns.Open(ids)
    if not f then Build() end
    hereOnly, search, only, chosen = false, "", nil, ids[1]
    if #ids > 1 then
        only = {}
        for _, id in ipairs(ids) do only[id] = true end
    end
    f.search:SetText(""); f.search:ClearFocus()
    f:Show(); f:Raise()
    ToTop(); BassProDetailScrollBar:SetValue(0)
    Refresh()
    for r, e in ipairs(list) do
        if e.id == chosen then BassProScrollScrollBar:SetValue(math.max(0, r - 6) * ROWH) break end
    end
end

-- ------------------------------------------------------------------------------------------------ minimap button, as in the Master and Collector addons
local function PlaceButton(btn)
    local a = math.rad(db.minimapPos)
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
    btn:SetFrameLevel(10 + math.floor((db.minimapPos % 360) / 4))        -- a drawing level for every place, or the rings of buttons that touch get mixed up
end

local function MakeMinimapButton()
    local btn = CreateFrame("Button", "BassProMinimapButton", Minimap)
    minimapButton = btn
    Size(btn, 31, 31); btn:SetFrameStrata("MEDIUM")
    local icon = btn:CreateTexture(nil, "BACKGROUND"); icon:SetTexture(ICON); Size(icon, 20, 20); icon:SetPoint("CENTER", 0, 1)
    local border = btn:CreateTexture(nil, "OVERLAY"); border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder"); Size(border, 54, 54); border:SetPoint("TOPLEFT")
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    btn:RegisterForClicks("LeftButtonUp"); btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnClick", Toggle)
    btn:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", function(s)
        local mx, my = Minimap:GetCenter(); local px, py = GetCursorPosition(); local sc = Minimap:GetEffectiveScale()
        db.minimapPos = math.deg(math.atan2(py / sc - my, px / sc - mx)); PlaceButton(s) end) end)
    btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    btn:SetScript("OnEnter", function(self) self:SetFrameLevel(110); GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:AddLine("Bass Pro"); GameTooltip:AddLine("Click to open. Drag to move.", 1, 1, 1); GameTooltip:Show() end)
    btn:SetScript("OnLeave", function(self) GameTooltip:Hide(); PlaceButton(self) end)
    PlaceButton(btn)
    ShowIf(btn, db.minimap)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN"); ev:RegisterEvent("ZONE_CHANGED_NEW_AREA"); ev:RegisterEvent("SKILL_LINES_CHANGED")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        BASSPRO_DB = BASSPRO_DB or {}
        db = BASSPRO_DB
        if db.minimap == nil then db.minimap = true end
        db.minimapPos = db.minimapPos or 284
        MakeMinimapButton()
    else
        Refresh()
    end
end)

SLASH_BASSPRO1, SLASH_BASSPRO2 = "/bass", "/basspro"
SlashCmdList.BASSPRO = function(msg)
    if (msg or ""):lower():find("minimap") then
        db.minimap = not db.minimap
        ShowIf(minimapButton, db.minimap)
    else
        Toggle()
    end
end
