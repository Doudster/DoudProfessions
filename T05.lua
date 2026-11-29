-- T0.5 tab: every item and gold cost of the dungeon set (Tier 0.5) quest chain, per part and quest, with AH prices
-- (Auctionator). Steps and amounts from method.gg's WoW: Forever guide (2026-11-28); item IDs from cmangos classic.
-- Tier 0 pieces are the player's class's (wrist / belt / gloves BoE, the rest BoP dungeon drops). Farmed quest items and
-- drops have no price ("Hide quest items": db.t05HideQuest; "Ignore Tier 0 gear": db.t05NoGear, left out of totals too). Rows grouped under a header per part. Shift+click searches the AH.
local _, FT = ...
FT.Module("Professions", function(...)
local ADDON, ns = ...

local G = 10000
local PARTS = { "Wrists", "Belt & Gloves", "Boots, Legs & Shoulders", "Chest & Helmet" }
-- per class: T0 wrist, belt, gloves, boots, legs, shoulders, chest, helm
local T0 = {
    WARRIOR = { 16735, 16736, 16737, 16734, 16732, 16733, 16730, 16731 },
    PALADIN = { 16722, 16723, 16724, 16725, 16728, 16729, 16726, 16727 },
    HUNTER = { 16681, 16680, 16676, 16675, 16678, 16679, 16674, 16677 },
    ROGUE = { 16710, 16713, 16712, 16711, 16709, 16708, 16721, 16707 },
    PRIEST = { 16697, 16696, 16692, 16691, 16694, 16695, 16690, 16693 },
    SHAMAN = { 16671, 16673, 16672, 16670, 16668, 16669, 16666, 16667 },
    MAGE = { 16683, 16685, 16684, 16682, 16687, 16689, 16688, 16686 },
    WARLOCK = { 16703, 16702, 16705, 16704, 16699, 16701, 16700, 16698 },
    DRUID = { 16714, 16716, 16717, 16715, 16719, 16718, 16706, 16720 },
}
-- { part, quest, item id (or t0 slot index as "t0N", nil = gold), qty, price (copper: gold / vendor; "ah"; "farm"; "drop"), note }
local STEPS = {
    { 1, "An Earnest Proposition", "t01", 1, "ah", "Tier 0 wrists (BoE)" },
    { 1, "An Earnest Proposition", nil, 1, 20 * G },
    { 1, "An Earnest Proposition", "blood", 15, "farm", "Alliance: Winterspring beasts. Horde: Silithus Stonelash, Sand Skitterers, Rock Stalkers" },
    { 2, "The Ectoplasmic Distiller", nil, 1, 40 * G },
    { 2, "The Ectoplasmic Distiller", 16006, 1, "ah", "Engineering craft" },
    { 2, "The Ectoplasmic Distiller", 16203, 4, "ah", "Enchanting" },
    { 2, "The Ectoplasmic Distiller", 13423, 10, "ah", "Alchemy craft" },
    { 2, "The Ectoplasmic Distiller", 22338, 25, "farm", "Volcanic Ash piles, Burning Steppes" },
    { 2, "Hunting for Ectoplasm", 9061, 8, "ah", "1 per Distiller use. Or craft: Firebloom + Volatile Rum" },
    { 2, "Hunting for Ectoplasm", 21935, 12, "farm", "Eastern Plaguelands: Unseen Servant, Hate Shrieker, Eyeless Watcher, Death Singer" },
    { 2, "Hunting for Ectoplasm", 21936, 12, "farm", "Winterspring: Anguished / Suffering Highborne" },
    { 2, "Hunting for Ectoplasm", 21937, 12, "farm", "Silithus: Tortured Sentinel / Druid" },
    { 2, "A Portable Power Source", 21938, 1, "drop", "Magma Lord Bokk, lava pool west of the Pillar of Ash, Burning Steppes" },
    { 2, "A Shifty Merchant", 21939, 1, 40 * G, "Vi'el, first cave in Darkwhisper Gorge, Winterspring (56, 74)" },
    { 2, "Just Compensation", "t02", 1, "ah", "Tier 0 belt (BoE)" },
    { 2, "Just Compensation", "t03", 1, "ah", "Tier 0 gloves (BoE)" },
    { 3, "Anthion's Strange Request", 12810, 20, "ah" },
    { 3, "Anthion's Strange Request", 14342, 3, "ah" },
    { 3, "Anthion's Strange Request", 11371, 3, "ah" },
    { 3, "Anthion's Strange Request", 15407, 4, "ah" },
    { 3, "Falrin's Vendetta", 21982, 25, "farm", "Ogres in Dire Maul North and outside, or Blackrock Spire" },
    { 3, "The Instigator's Enchantment", 20520, 4, "ah" },
    { 3, "The Instigator's Enchantment", 14344, 8, "ah" },
    { 3, "The Instigator's Enchantment", 22224, 1, "farm", "Ghosts in Dire Maul West" },
    { 3, "Anthion's Parting Words", "t04", 1, "drop", "Tier 0 boots (BoP, dungeon drop)" },
    { 3, "Anthion's Parting Words", "t05", 1, "drop", "Tier 0 legs (BoP, dungeon drop)" },
    { 3, "Anthion's Parting Words", "t06", 1, "drop", "Tier 0 shoulders (BoP, dungeon drop)" },
    { 4, "Three Kings of Flame", 22014, 1, 120 * G, "Argent Dawn quartermaster (Honored)" },
    { 4, "I See Alcaz Island In Your Future...", 22094, 20, "farm", "Naga on Alcaz Island (elite)" },
    { 4, "Final Preparations", 13512, 1, "ah" },
    { 4, "Final Preparations", 22138, 40, "farm", "Orcs in Lower and Upper Blackrock Spire" },
    { 4, "Saving the Best for Last", "t07", 1, "drop", "Tier 0 chest (BoP, dungeon drop)" },
    { 4, "Saving the Best for Last", "t08", 1, "drop", "Tier 0 helm (BoP, dungeon drop)" },
}
ns.T05_STEPS, ns.T05_T0 = STEPS, T0    -- tests

function ns.T05Rows()
    local t0 = T0[select(2, UnitClass("player")) or ""] or T0.WARRIOR
    local horde = UnitFactionGroup and UnitFactionGroup("player") == "Horde"
    local rows = {}
    for i, s in ipairs(STEPS) do
        local id, gear = s[3], type(s[3]) == "string" and s[3]:sub(1, 2) == "t0"
        if id == "blood" then id = horde and 22381 or 21928
        elseif type(id) == "string" then id = t0[tonumber(id:sub(3))] end
        local unit = s[5] == "ah" and ns.AHPrice(id) or type(s[5]) == "number" and s[5] or nil
        rows[#rows + 1] = { order = s[1] * 1000 + i, part = s[1], quest = s[2], id = id, qty = s[4], kind = s[5], note = s[6], gear = gear,
            unit = unit, total = unit and unit * s[4] }
    end
    return rows
end

local function Unpriced(r) return r.kind == "farm" or r.kind == "drop" end

-- rows + one header per part (pinned above its rows, Total = the part's cost); hideQuest drops farm / drop rows,
-- noGear drops the Tier 0 pieces (listed and counted: you bring your own)
function ns.T05List(hideQuest, noGear)
    local list, sum = {}, {}
    for _, r in ipairs(ns.T05Rows()) do
        if not (noGear and r.gear) then
            sum[r.part] = (sum[r.part] or 0) + (r.total or 0)
            if not (hideQuest and Unpriced(r)) then list[#list + 1] = r end
        end
    end
    for p in ipairs(PARTS) do list[#list + 1] = { hdr = true, part = p, total = sum[p] or 0 } end
    return list, sum
end

table.insert(ns.tabs, { name = "T0.5", build = function(page)
    local cols = {
        { title = "Item", width = 524, value = function(r) return r.id and ns.ItemName(r.id) or "Gold" end,
          text = function(r)
              if r.hdr then return "|cffffd100" .. PARTS[r.part]:upper() .. "|r" end
              if not r.id then return "|cffffd100Gold|r" end
              local c, n = ns.ItemColor(r.id), ns.ItemName(r.id); return c and c .. n .. "|r" or n
          end, icons = function(r)
              if r.hdr then return {} end
              return { r.id and ns.ItemIcon(r.id) or "Interface\\Icons\\INV_Misc_Coin_01" }
          end },
        { title = "Qty", width = 80, right = true, desc = true, value = function(r) return r.qty end,
          text = function(r) return r.qty or "" end },
        { title = "Unit", width = 160, right = true, desc = true, value = function(r) return r.unit end,
          text = function(r)
              if r.hdr then return "" end
              if Unpriced(r) then return "|cff808080" .. r.kind .. "|r" end
              return ns.Money(r.unit)
          end },
        { title = "Total", width = 190, right = true, desc = true, value = function(r) return r.total end,
          text = function(r)
              if r.hdr then return ns.Money(r.total, "|cffffd100") end
              return Unpriced(r) and "" or ns.Money(r.total)
          end },
    }
    local t = ns.Table(page, cols, 28, nil, 4, true, {
        item = function(r) return r.id end,
        pin = function(r) return r.part * 2 - (r.hdr and 1 or 0) end,    -- each part's header, then its rows (sorted)
        rowTip = function(r)
            if r.hdr then GameTooltip:SetText(PARTS[r.part]); return end
            if r.id and GameTooltip.SetItemByID then GameTooltip:SetItemByID(r.id) else GameTooltip:SetText("Gold") end
            GameTooltip:AddLine("Quest: " .. r.quest, 1, 0.82, 0)
            if r.note then GameTooltip:AddLine(r.note, 1, 1, 1, true) end
        end })
    t:SetPoint("TOPLEFT", 4, -60)
    page.table = t

    -- cost cards: one per part + the total
    local cards = {}
    for i = 1, #PARTS + 1 do
        local c = CreateFrame("Frame", nil, page)
        c:SetSize(150, 46); c:SetPoint("TOPLEFT", 6 + (i - 1) * 158, -4)
        local bg = c:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints()
        bg:SetColorTexture(1, 0.82, 0, i > #PARTS and 0.16 or 0.07)
        c.label = c:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall"); c.label:SetPoint("TOPLEFT", 8, -6)
        c.label:SetText(PARTS[i] or "TOTAL")
        c.value = c:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge"); c.value:SetPoint("BOTTOMLEFT", 8, 6)
        cards[i] = c
    end
    page.cards = cards
    local function Box(key, label, y)
        local kb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        kb:SetSize(22, 22); kb:SetPoint("TOPLEFT", cards[#cards], "TOPRIGHT", 10, y)
        kb:SetChecked(ns.db[key] and true or false)
        kb:SetScript("OnClick", function(self) ns.db[key] = self:GetChecked() and true or nil; page.Refresh() end)
        local kl = page:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        kl:SetPoint("LEFT", kb, "RIGHT", 0, 1); kl:SetText(label)
        return kb
    end
    page.hideBox = Box("t05HideQuest", "Hide quest items", 0)
    page.gearBox = Box("t05NoGear", "Ignore Tier 0 gear", -23)

    page.Refresh = function()
        local list, sum = ns.T05List(ns.db.t05HideQuest, ns.db.t05NoGear)
        t:SetRows(list)
        local all = 0
        for i = 1, #PARTS do all = all + (sum[i] or 0); cards[i].value:SetText(ns.Money(sum[i] or 0)) end
        cards[#cards].value:SetText(ns.Money(all))
    end
    local queued
    ns.On("GET_ITEM_INFO_RECEIVED", function(_, ok)
        if not ok or queued or not page:IsVisible() then return end
        queued = true
        C_Timer.After(1, function() queued = false; if page:IsVisible() then page.Refresh() end end)
    end)
end })

end)
