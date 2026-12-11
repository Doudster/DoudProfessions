-- Materials tab: every item that is not gear or a quest item, white or better (ns.MaterialItems, gen.py), with what a vendor charges for it (Auctionator's
-- merchant cache, else our vendor list), what a vendor pays for it, and its AH price (Auctionator). Hovering a row shows the
-- item tooltip + where it comes from (ForeverDB when installed, else ns.MaterialSource, cmangos classic drop rates). Shift+click searches the AH.
-- Filters: hide items from mining / herbalism / skinning / disenchanting, crafted ones, recipes, vendor-sold, fishing, dungeon-only drops (db.matHide[bit] = true, same bits as the data) and per
-- quality (db.matQHide[q] = true).
-- ForeverDB (separate GPL-3 LoadOnDemand addon, optional): when installed it is loaded on first use and read at runtime only,
-- never copied in. It gives the Forever sources (drops with Forever rates, vendors, quests, objects, skinning), adds the
-- vendor / skinning flags, and lists Forever-only items (data flag 512) once it knows a source for them.
local _, FT = ...
FT.Module("Professions", function(...)
local ADDON, ns = ...

local FDB
function ns.ForeverDB()
    if FDB ~= nil and FDB ~= (ForeverDB or false) then FDB = nil end    -- loaded later by another addon / gone
    if FDB == nil then
        FDB = false
        local load = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if load then pcall(load, "ForeverDB") end
        if type(ForeverDB) == "table" and ForeverDB.drop then FDB = ForeverDB end
    end
    return FDB or nil
end
local function has(f, b) return math.floor(f / b) % 2 == 1 end

-- data flags + what ForeverDB knows; nil = not listed (Forever-only item with no source)
function ns.MaterialFlags(id)
    local v = ns.MaterialItems and ns.MaterialItems[id]
    if not v then return end
    local q, f, D = math.floor(v / 1024), v % 1024, ns.ForeverDB()
    if D then
        if D.vend and D.vend[id] and not has(f, 64) then f = f + 64 end
        if D.skin and D.skin[id] and not has(f, 4) then f = f + 4 end
        if has(f, 512) then
            for _, k in ipairs({ "drop", "odrop", "idrop", "vend", "rew", "skin" }) do
                if D[k] and D[k][id] then f = f - 512; break end
            end
        end
    end
    if has(f, 512) then return end
    return q, f
end

function ns.Materials(search)    -- search: lower-case text the item name must contain
    local hide, qh, list = ns.db.matHide or {}, ns.db.matQHide or {}, {}
    for id in pairs(ns.MaterialItems or {}) do
        local q, f = ns.MaterialFlags(id)
        local skip = not q or qh[q]
        for b in pairs(hide) do skip = skip or has(f, b) end
        if not skip and search and search ~= "" then skip = not ns.ItemName(id):lower():find(search, 1, true) end
        if not skip then
            list[#list + 1] = { id = id, vendor = ns.VendorPrice(id), sell = ns.ItemSell(id), ah = ns.AHPrice(id) }
        end
    end
    return list
end

-- source lines from ForeverDB: flat {id, chance per 10000, ...} lists, best first
local function best(t, n)
    local out = {}
    for i = 1, #(t or {}), 2 do out[#out + 1] = { t[i], t[i + 1] or 0 } end
    table.sort(out, function(a, b) return a[2] > b[2] end)
    return out, #out > n and ("+%d more"):format(#out - n) or nil
end
local function rate(c) return c > 0 and (" %s%%"):format((("%.2f"):format(c / 100):gsub("%.?0+$", ""))) or "" end
function ns.ForeverSource(id)
    local D, L = ns.ForeverDB(), {}
    if not D then return end
    local function name(t, k, i) local r = D[t] and D[t][k]; return r and r[i or 1] or (t .. " " .. k) end
    local d, more = best(D.drop and D.drop[id], 5)
    for i = 1, math.min(5, #d) do
        local n = D.npc and D.npc[d[i][1]]
        L[#L + 1] = ("Drop: %s%s%s"):format(n and n[1] or ("npc " .. d[i][1]), rate(d[i][2]), n and n[4] and (" (lvl %d)"):format(n[4]) or "")
    end
    if more then L[#L + 1] = more .. " mobs" end
    local sk = best(D.skin and D.skin[id], 3)
    for i = 1, math.min(3, #sk) do L[#L + 1] = "Skinning: " .. name("npc", sk[i][1]) .. rate(sk[i][2]) end
    local o = best(D.odrop and D.odrop[id], 3)
    for i = 1, math.min(3, #o) do L[#L + 1] = "Gathered / chest: " .. name("obj", o[i][1]) .. rate(o[i][2]) end
    local c = best(D.idrop and D.idrop[id], 2)
    for i = 1, math.min(2, #c) do L[#L + 1] = "Inside: " .. name("item", c[i][1]) .. rate(c[i][2]) end
    for k, t, lab in ("vend npc Vendor rew quest Quest"):gmatch("(%a+) (%a+) (%a+)") do
        local ids = D[k] and D[k][id] or {}
        for i = 1, math.min(2, #ids) do L[#L + 1] = lab .. ": " .. name(t, ids[i]) .. (i == 2 and #ids > 2 and (" +%d more"):format(#ids - 2) or "") end
    end
    return #L > 0 and L or nil
end

table.insert(ns.tabs, { name = "Materials", build = function(page)
    local cols = {
        { title = "Material", width = 434, value = function(r) return ns.ItemName(r.id) end,
          text = function(r) local c, n = ns.ItemColor(r.id), ns.ItemName(r.id); return c and c .. n .. "|r" or n end,
          icons = function(r) return { ns.ItemIcon(r.id) } end },
        { title = "Vendor buy", width = 160, right = true, desc = true, value = function(r) return r.vendor end,
          text = function(r) return r.vendor and ns.Money(r.vendor) or "" end },
        { title = "Vendor sell", width = 160, right = true, desc = true, value = function(r) return r.sell end,
          text = function(r) return r.sell and r.sell > 0 and ns.Money(r.sell) or "" end },
        { title = "AH price", width = 200, right = true, desc = true, value = function(r) return r.ah end,
          text = function(r) return ns.Money(r.ah) end },
    }
    local note = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", 8, -12)
    local x, y = 4, -32
    local function Box(label, get, set)
        local kb = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
        kb:SetSize(22, 22); kb:SetPoint("TOPLEFT", x, y)
        kb:SetChecked(get())
        kb:SetScript("OnClick", function(self) set(self:GetChecked()); page.Refresh() end)
        local kl = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        kl:SetPoint("LEFT", kb, "RIGHT", 0, 1); kl:SetText(label)
        x = x + 26 + kl:GetStringWidth() + 10
        if x > 900 then x, y = 4, y - 22 end    -- wrap
    end
    for _, f in ipairs({ { 1, "Hide Mining" }, { 2, "Hide Herbalism" }, { 4, "Hide Skinning" }, { 8, "Hide Disenchanting" }, { 16, "Hide Crafted" }, { 32, "Hide Recipes" },
                         { 64, "Hide Vendor" }, { 128, "Hide Fishing" }, { 256, "Hide Dungeons" } }) do
        Box(f[2], function() return ns.db.matHide and ns.db.matHide[f[1]] or false end,
            function(on) ns.db.matHide = ns.db.matHide or {}; ns.db.matHide[f[1]] = on or nil end)
    end
    if x > 4 then x, y = 4, y - 22 end    -- qualities on their own row
    for q = 1, 5 do
        local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
        Box((c and c.hex or "") .. (_G["ITEM_QUALITY" .. q .. "_DESC"] or q) .. "|r",
            function() return not (ns.db.matQHide and ns.db.matQHide[q]) end,
            function(on) ns.db.matQHide = ns.db.matQHide or {}; ns.db.matQHide[q] = not on or nil end)
    end
    local t = ns.Table(page, cols, 26, nil, 1, false, { item = function(r) return r.id end, rowTip = function(r)
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(r.id) end
        local src, from = ns.ForeverSource(r.id), "ForeverDB"
        if not src then src, from = ns.MaterialSource and ns.MaterialSource[r.id], "classic data, Forever may differ" end
        if src then
            GameTooltip:AddLine(" "); GameTooltip:AddLine("Source |cff808080(" .. from .. ")|r")
            for _, l in ipairs(src) do GameTooltip:AddLine(l, 1, 1, 1) end
        end
    end })
    t:SetPoint("TOPLEFT", 4, -104)
    page.table = t
    local ok, box = pcall(CreateFrame, "EditBox", nil, page, "SearchBoxTemplate")
    if not ok or not box then box = CreateFrame("EditBox", nil, page, "InputBoxTemplate") end
    box:SetSize(240, 20); box:SetPoint("TOPRIGHT", -10, -10); box:SetAutoFocus(false)
    box:HookScript("OnTextChanged", function() page.Refresh() end)
    page.search = box
    page.Refresh = function()
        local list = ns.Materials((box:GetText() or ""):lower())
        t:SetRows(list)
        note:SetText(("%d items (no gear, no quest items), per unit. Shift+click: search the AH."):format(#list)
            .. (Auctionator and "" or "  |cffff6060Auctionator not loaded: no AH prices.|r")
            .. (ns.ForeverDB() and "  |cff808080Sources: ForeverDB.|r"
                -- ponytail: ForeverDB 0.90 keeps its data addon-private (no global table): nothing to read until it shares one again
                or C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("ForeverDB") and "  |cff808080Sources: classic data (ForeverDB no longer shares its data).|r"
                or "  |cff808080Install ForeverDB for Forever sources + items.|r"))
    end
    local queued    -- item info arriving in bursts: one refresh a second (as Flip)
    ns.On("GET_ITEM_INFO_RECEIVED", function(_, ok)
        if not ok or queued or not page:IsVisible() then return end
        queued = true
        C_Timer.After(1, function() queued = false; if page:IsVisible() then page.Refresh() end end)
    end)
end })

end)
