-- Guild prices: guildmates running this module swap the Auctionator prices it uses, and each item takes the newest price,
-- ours or a mate's (wraps ns.AHPrice / ns.PriceAge from Recipes.lua). Prices carry the time of the scan that saw them
-- (only the day when unknown: single searches, v1.4 and older mates).
-- Addon messages on prefix "DoudProf", GUILD channel:
--   "H<day>@<time>"               hello: the newest scan I hold (login, AH closed). A mate whose scan is 30+ min newer answers
--                                  (random 1-6s delay, dropped if another mate answers first); a mate who is behind says
--                                  its own H back so the sender answers it too. v1.4 and older: no @time, day only.
--   "D<day>[@<time>] id:price ..." prices (copper) seen that day / by that scan, newest first.
--   "E<time>:<since>"             end of an answer: everything newer than since, up to the scan at time, was sent.
-- ProfessionsDB.guild[id] = { price, day, scan time or nil } (mates' prices, kept 21 days like Auctionator),
-- ProfessionsDB.priceIds[id] = true (every item the module ever priced or received: what we share), ProfessionsDB.guildScan =
-- newest mate scan received (header), guildFull = newest one received to the end (what H says; a cut transfer is re-asked).
-- Item tooltips get a "Guild price" line when a mate's price is newer than Auctionator's. Only what this module prices goes out, not the whole scan.
local _, FT = ...
FT.Module("Professions", function(...)
local ADDON, ns = ...

local PREFIX, KEEP, DAY, GAP = "DoudProf", 21, 86400, 1800
local localPrice, localAge = ns.AHPrice, ns.PriceAge
local function Today() return math.floor(GetServerTime() / 86400) end
local function Guild(id) return ns.db and ns.db.guild and ns.db.guild[id] end

-- newest Auctionator scan time (its saved scan stamps, local time())
local SCANS = { "TimeOfLastBrowseScan", "TimeOfLastReplicateScan", "TimeOfLastGetAllScan" }
local function OwnScan()
    local v, best = AUCTIONATOR_SAVEDVARS, 0
    if type(v) == "table" then for _, k in ipairs(SCANS) do if type(v[k]) == "number" and v[k] > best then best = v[k] end end end
    return best
end
ns.AucScanTime = OwnScan
local function ScanTime() return math.max(OwnScan(), ns.db and ns.db.guildScan or 0) end

-- newest price of id and when it was seen; ours wins ties
local DAY0    -- Auctionator's day 0 (its ages count local days)
local function Best(id)
    local p = localPrice(id)
    local a = p and localAge(id)
    local mine
    if a then
        a = math.floor(a)
        DAY0 = DAY0 or time({ year = 2020, month = 1, day = 1, hour = 0 })
        local own = OwnScan()
        -- last seen on our scan's day: that scan; else only the day is known
        mine = math.floor((time() - DAY0) / DAY) - a == math.floor((own - DAY0) / DAY) and own or (Today() - a) * DAY
    end
    local g = Guild(id)
    local t = g and (g[3] or g[2] * DAY)
    if t and (not mine or t > mine) then return g[1], t, true end
    return p, mine
end

function ns.AHPrice(id)
    if not id then return end
    if ns.db and ns.db.priceIds then ns.db.priceIds[id] = true end
    if not Guild(id) then return localPrice(id) end
    return (Best(id))
end
function ns.PriceAge(id)
    if not Guild(id) then return localAge(id) end
    local _, t, guild = Best(id)
    if not guild then return localAge(id) end
    return Today() - math.floor(t / DAY)
end

-- "last sync 5 min" (+ "guild" when a mate's scan is the newest) for the window header
function ns.SyncText()
    -- Advanced Market Tool: its own last full scan or the newest shared scan it received whole
    local m = AdvancedMarketTool and AdvancedMarketTool.market
    local amt = type(m) == "table" and math.max(tonumber(m.lastFull) or 0, tonumber(m.syncedTo) or 0) or 0
    local own = math.max(OwnScan(), amt)
    local best = math.max(own, ScanTime())
    if best == 0 then return "|cffff4040last sync never|r" end
    local d = math.max(0, time() - best)
    local col = d > 3600 and "|cffff4040" or d > 1800 and "|cffff9900" or "|cff909090"
    local n, u = math.max(1, math.floor(d / 60)), "min"
    if d >= 86400 then n, u = math.floor(d / 86400), "day" elseif d >= 3600 then n, u = math.floor(d / 3600), "hour" end
    return ("%slast sync %d %s%s%s|r"):format(col, n, u, u ~= "min" and n ~= 1 and "s" or "", best > own and " (guild)" or "")
end

local newest = 0    -- newest scan we hold in full (as of the last hello: a running scan does not count yet)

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

-- every price newer than t, packed per scan into <=250-byte messages, newest first. dry: count only -> messages, items
function ns.GuildSendSince(t, dry)
    local groups, times, n, items = {}, {}, 0, 0
    local function Out(m) n = n + 1; if not dry then Send(m) end end
    for id in pairs(ns.db.priceIds) do
        local p, seen = Best(id)
        if p and seen and seen > t then
            if not groups[seen] then groups[seen] = {}; times[#times + 1] = seen end
            table.insert(groups[seen], string.format("%d:%d", id, p))
            items = items + 1
        end
    end
    table.sort(times, function(a, b) return a > b end)
    for _, seen in ipairs(times) do
        local head = "D" .. math.floor(seen / DAY) .. (seen % DAY ~= 0 and "@" .. seen or "")
        local m = head
        for _, e in ipairs(groups[seen]) do
            if #m + #e + 1 > 250 then Out(m); m = head end
            m = m .. " " .. e
        end
        Out(m)
    end
    if newest > 0 then Out("E" .. newest .. ":" .. math.max(0, t)) end
    return n, items
end

local since         -- oldest scan time a mate asked from while our answer waits; nil = nothing to answer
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
    newest = math.max(OwnScan(), ns.db.guildFull or 0)
    Send("H" .. math.floor(newest / DAY) .. "@" .. newest)
end

local selfTest     -- item id while /dprof guildtest waits for its own message to come back
function ns.GuildReceive(msg, sender)
    if Ambiguate(sender, "none") == UnitName("player") then
        if not (selfTest and msg:find(" " .. selfTest .. ":", 1, true)) then return end
        FT.Print("guild test: message came back through the guild channel.")
    end
    local endT, from = msg:match("^E(%d+):(%d+)$")
    if endT then
        endT, from = tonumber(endT), tonumber(from)
        if from <= newest and endT > newest and endT <= time() + 3600 then newest = endT; ns.db.guildFull = endT end
        return
    end
    local kind, day, rest = msg:match("^([HD])(%d+)(.*)")
    day = tonumber(day)
    if not day or day > Today() + 1 then return end
    local st = tonumber(rest:match("^@(%d+)"))
    if st and st > time() + 3600 then st = nil end
    if kind == "H" then
        -- a v1.4 mate only tells the day: compare days
        local theirs = st or (day + 1) * DAY - 1
        if st and newest > st + GAP or not st and newest > theirs then Answer(theirs)
        elseif (st and st > newest + GAP or not st and day * DAY > newest) and GetTime() - lastBehind > 60 then
            lastBehind = GetTime()
            Send("H" .. math.floor(newest / DAY) .. "@" .. newest)
        end
        return
    end
    local exact = st and math.floor(st / DAY) == day and st or nil    -- v1.4: st = sender's newest scan, on every day's prices
    local t = exact or day * DAY
    if t >= newest then since = nil end     -- a mate as fresh as us is answering
    local got
    for sid, sp in rest:gmatch("(%d+):(%d+)") do
        local id, p = tonumber(sid), tonumber(sp)
        local _, mine = Best(id)
        if p > 0 and (not mine or t > mine) then ns.db.guild[id] = { p, day, exact }; ns.db.priceIds[id] = true; got = true end
    end
    if got and st and st > (ns.db.guildScan or 0) then ns.db.guildScan = st end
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
    local p, t, guild = Best(id)
    if not guild then return end
    local d = Today() - math.floor(t / DAY)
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
