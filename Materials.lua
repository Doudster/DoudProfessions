-- Materials tab: every reagent no recipe makes (raw / bought materials), with what a vendor charges for it (Auctionator's
-- merchant cache, else our vendor list), what a vendor pays for it, and its AH price (Auctionator). Hovering a row shows the
-- item tooltip + where it comes from (ns.MaterialSource, cmangos classic drop rates). Shift+click searches the AH.
local _, FT = ...
FT.Module("Professions", function(...)
local ADDON, ns = ...

function ns.Materials()
    local all, made, seen, list = ns.AllRecipes(), {}, {}, {}
    for _, r in pairs(all) do if r[3] ~= 0 then made[r[3]] = true end end
    for _, r in pairs(all) do
        for i = 5, #r, 2 do
            local id = r[i]
            if not seen[id] and not made[id] then
                seen[id] = true
                list[#list + 1] = { id = id, vendor = ns.VendorPrice(id), sell = ns.ItemSell(id), ah = ns.AHPrice(id) }
            end
        end
    end
    return list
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
    local t = ns.Table(page, cols, 29, nil, 1, false, { item = function(r) return r.id end, rowTip = function(r)
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(r.id) end
        local src = ns.MaterialSource and ns.MaterialSource[r.id]
        if src then
            GameTooltip:AddLine(" "); GameTooltip:AddLine("Source |cff808080(classic data, Forever may differ)|r")
            for _, l in ipairs(src) do GameTooltip:AddLine(l, 1, 1, 1) end
        end
    end })
    t:SetPoint("TOPLEFT", 4, -44)
    page.table = t
    page.Refresh = function()
        local list = ns.Materials()
        t:SetRows(list)
        note:SetText(("%d materials no recipe makes, per unit. Shift+click: search the AH."):format(#list)
            .. (Auctionator and "" or "  |cffff6060Auctionator not loaded: no AH prices.|r"))
    end
    local queued    -- item info arriving in bursts: one refresh a second (as Flip)
    ns.On("GET_ITEM_INFO_RECEIVED", function(_, ok)
        if not ok or queued or not page:IsVisible() then return end
        queued = true
        C_Timer.After(1, function() queued = false; if page:IsVisible() then page.Refresh() end end)
    end)
end })

end)
