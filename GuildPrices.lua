-- Guild prices: guildmates running this module swap the Auctionator prices it uses, and each item takes the newest price,
-- ours or a mate's (wraps ns.AHPrice / ns.PriceAge from Recipes.lua). Prices carry the server day they were seen.
-- Addon messages on prefix "DoudProf", GUILD channel:
--   "H<day>"                       hello: my newest price day (login, AH closed). A mate with newer prices answers with
--                                  them (random 1-6s delay, dropped if another mate answers first); a mate who is
--                                  behind says its own H back so the sender answers it too.
--   "D<day>@<time> id:price ..."  prices (copper) seen that day; time = the sender's newest scan, its own or relayed
--                                  (v1.3.0 sent no @time; old clients skip it).
-- ProfessionsDB.guild[id] = { price, day } (mates' prices, kept 21 days like Auctionator), ProfessionsDB.priceIds[id] = true
-- (every item the module ever priced or received: what we share), ProfessionsDB.guildScan = newest
-- mate scan time received. Item tooltips get a "Guild price" line when a mate's price is newer than Auctionator's. Only what this module prices goes out, not the whole scan.
local _, FT = ...
FT.Module("Professions", function(...)
local ADDON, ns = ...

local PREFIX, KEEP = "DoudProf", 21
local localPrice, localAge = ns.AHPrice, ns.PriceAge
local function Today() return math.floor(GetServerTime() / 86400) end
local function Guild(id) return ns.db and ns.db.guild and ns.db.guild[id] end

-- newest price of id and its day; ours wins ties
local function Best(id)
    local p = localPrice(id)
    local a = p and localAge(id)
    local mine = a and Today() - math.floor(a)
    local g = Guild(id)
    if g and (not mine or g[2] > mine) then return g[1], g[2] end
    return p, mine
end
ns.BestPrice = Best

function ns.AHPrice(id)
    if not id then return end
    if ns.db and ns.db.priceIds then ns.db.priceIds[id] = true end
    if not Guild(id) then return localPrice(id) end
    return (Best(id))
end
function ns.PriceAge(id)
    if not Guild(id) then return localAge(id) end
    local _, day = Best(id)
    return day and Today() - day
end

-- newest Auctionator scan time (its saved scan stamps, local time())
local SCANS = { "TimeOfLastBrowseScan", "TimeOfLastReplicateScan", "TimeOfLastGetAllScan" }
local function OwnScan()
    local v, best = AUCTIONATOR_SAVEDVARS, 0
    if type(v) == "table" then for _, k in ipairs(SCANS) do if type(v[k]) == "number" and v[k] > best then best = v[k] end end end
    return best
end
local function ScanTime() return math.max(OwnScan(), ns.db and ns.db.guildScan or 0) end
-- "last sync 5 min" (+ "guild" when a mate's scan is the newest) for the window header
function ns.SyncText()
    local own, best = OwnScan(), ScanTime()
    if best == 0 then return "|cffff4040last sync never|r" end
    local d = math.max(0, time() - best)
    local col = d > 3600 and "|cffff4040" or d > 1800 and "|cffff9900" or "|cff909090"
    local n, u = math.max(1, math.floor(d / 60)), "min"
    if d >= 86400 then n, u = math.floor(d / 86400), "day" elseif d >= 3600 then n, u = math.floor(d / 3600), "hour" end
    return ("%slast sync %d %s%s%s|r"):format(col, n, u, u ~= "min" and n ~= 1 and "s" or "", best > own and " (guild)" or "")
end

local newest = 0    -- newest price day we hold
local function Newest()
    local n = 0
    for id in pairs(ns.db.priceIds) do local _, d = Best(id); if d and d > n then n = d end end
    return n
end

-- one message a second (the client throttles addon messages)
local queue, ticker = {}, nil
local function Pump()
    local m = table.remove(queue, 1)
    if m then C_ChatInfo.SendAddonMessage(PREFIX, m, "GUILD") end
    if #queue == 0 and ticker then ticker:Cancel(); ticker = nil end
end
local function Send(m)
    queue[#queue + 1] = m
    ticker = ticker or C_Timer.NewTicker(1, Pump)
end

-- every price newer than day t, packed per day into <=250-byte messages. dry: count only -> messages, items
function ns.GuildSendSince(t, dry)
    local byDay, n, items = {}, 0, 0
    local function Out(m) n = n + 1; if not dry then Send(m) end end
    for id in pairs(ns.db.priceIds) do
        local p, day = Best(id)
        if p and day and day > t then
            byDay[day] = byDay[day] or {}
            table.insert(byDay[day], string.format("%d:%d", id, p))
            items = items + 1
        end
    end
    local st = ScanTime()
    local head = st > 0 and "@" .. st or ""
    for day, list in pairs(byDay) do
        local m = "D" .. day .. head
        for _, e in ipairs(list) do
            if #m + #e + 1 > 250 then Out(m); m = "D" .. day .. head end
            m = m .. " " .. e
        end
        Out(m)
    end
    return n, items
end

local since         -- lowest day a mate asked for while our answer waits; nil = nothing to answer
local lastBehind = -60
local function Answer(t)
    local waiting = since
    since = math.min(since or t, t)
    if waiting then return end
    C_Timer.After(1 + math.random() * 5, function()
        if since then ns.GuildSendSince(since) end
        since = nil
    end)
end

local function Hello()
    if not IsInGuild() then return end
    newest = Newest()
    Send("H" .. newest)
end

local selfTest     -- item id while /dprof guildtest waits for its own message to come back
function ns.GuildReceive(msg, sender)
    if Ambiguate(sender, "none") == UnitName("player") then
        if not (selfTest and msg:find(" " .. selfTest .. ":", 1, true)) then return end
        FT.Print("guild test: message came back through the guild channel.")
    end
    local kind, day, rest = msg:match("^([HD])(%d+)(.*)")
    day = tonumber(day)
    if not day or day > Today() + 1 then return end
    if kind == "H" then
        if newest > day then Answer(day)
        elseif day > newest and GetTime() - lastBehind > 60 then lastBehind = GetTime(); Send("H" .. newest) end
        return
    end
    if day >= newest then since = nil end     -- a mate as fresh as us is answering
    local got
    for sid, sp in rest:gmatch("(%d+):(%d+)") do
        local id, p = tonumber(sid), tonumber(sp)
        local _, mine = Best(id)
        if p > 0 and (not mine or day > mine) then ns.db.guild[id] = { p, day }; ns.db.priceIds[id] = true; got = true end
    end
    local st = tonumber(rest:match("^@(%d+)"))
    if got and st and st <= time() + 3600 and st > (ns.db.guildScan or 0) then ns.db.guildScan = st end
    if day > newest then newest = day end
    if selfTest then
        local n, items = ns.GuildSendSince(-1, true)
        FT.Print(string.format("%s now shows %s (fake, x2). Sharing all your prices = %d items in %d messages (~%ds). /dprof guildtest clear to undo.",
            ns.ItemName(selfTest), ns.Money(ns.AHPrice(selfTest)), items, n, n))
        selfTest = nil
    end
end

-- /dprof guildtest [clear]: send ourselves a fake doubled price dated tomorrow (wins over any scan) through the real guild
-- channel; clear (or the next login) drops it. Fake prices could reach a mate who asks meanwhile.
function ns.GuildTest(clear)
    if not (ns.db and ns.db.guild) then return end
    if clear then
        for id, g in pairs(ns.db.guild) do if g[2] > Today() then ns.db.guild[id] = nil end end
        newest = Newest()
        FT.Print("guild test price removed.")
        return
    end
    if not IsInGuild() then FT.Print("guild test: you're not in a guild.") return end
    local id, p
    for i in pairs(ns.db.priceIds) do p = localPrice(i); if p then id = i; break end end
    if not id then FT.Print("guild test: no Auctionator prices yet, scan the AH first.") return end
    selfTest = id
    FT.Print("guild test: sending a fake price for " .. ns.ItemName(id) .. "...")
    Send(string.format("D%d %d:%d", Today() + 1, id, p * 2))
    C_Timer.After(10, function()
        if selfTest == id then selfTest = nil; FT.Print("guild test: nothing came back after 10s, the guild channel may be blocked.") end
    end)
end

ns.On("CHAT_MSG_ADDON", function(prefix, msg, channel, sender)
    if prefix == PREFIX and channel == "GUILD" and ns.db and ns.db.guild then ns.GuildReceive(msg, sender) end
end)
ns.On("AUCTION_HOUSE_CLOSED", function() if ns.db and ns.db.guild then Hello() end end)
local started
ns.On("PLAYER_ENTERING_WORLD", function()
    if started then return end
    started = true
    ns.db.guild, ns.db.priceIds = ns.db.guild or {}, ns.db.priceIds or {}
    if not next(ns.db.priceIds) then    -- first run: every recipe's output and reagents
        for _, r in pairs(ns.Recipes) do
            for i = 3, #r, 2 do if r[i] ~= 0 then ns.db.priceIds[r[i]] = true end end
        end
    end
    local old = Today() - KEEP
    for id, g in pairs(ns.db.guild) do if g[2] < old or g[2] > Today() then ns.db.guild[id] = nil end end
    C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
    C_Timer.After(15, Hello)
end)

-- item tooltips: a "Guild price" line when a mate's price is newer than ours (Auctionator's own line stays)
function ns.GuildTip(tip, id)
    local g = Guild(id)
    if not g then return end
    local p, day = Best(id)
    if day ~= g[2] or p ~= g[1] then return end
    local d = Today() - day
    tip:AddDoubleLine("Guild price", ns.Money(p) .. (d <= 0 and " (today)" or d == 1 and " (1 day old)" or " (" .. d .. " days old)"),
        1, 0.82, 0, 1, 1, 1)
end
if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip, data)
        if data and data.id and ns.db and ns.db.guild then pcall(ns.GuildTip, tip, data.id) end
    end)
end

-- /dprof here too (Doud's UI has no slash of its own; in the standalone this replaces the Shim's toggle-only one)
SLASH_DOUDPROFESSIONS1, SLASH_DOUDPROFESSIONS2 = "/dprof", "/doudprofessions"
SlashCmdList.DOUDPROFESSIONS = function(msg)
    local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.*)")
    if cmd == "guildtest" then ns.GuildTest(arg == "clear") else ns.Toggle() end
end

end)
