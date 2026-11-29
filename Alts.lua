-- Every character's professions and skill levels (c.profs, used by the Recipes tab), recorded at login, on skill
-- changes and when a trade skill opens.
local _, FT = ...
FT.Module("Professions", function(...)
local ADDON, ns = ...

function ns.RecordProfessions()
    if not GetProfessions then return end
    local profs = {}
    for i = 1, 6 do       -- prof1, prof2, archaeology, fishing, cooking, first aid (nil = none)
        local idx = select(i, GetProfessions())
        if idx then
            local name, _, rank, max = GetProfessionInfo(idx)
            if name then profs[#profs + 1] = { name, rank or 0, max or 0 } end
        end
    end
    local c = ns.Char()
    c.profs, c.profsAt = profs, time()
end
ns.On("PLAYER_ENTERING_WORLD", ns.RecordProfessions)
ns.On("SKILL_LINES_CHANGED", ns.RecordProfessions)
ns.On("TRADE_SKILL_SHOW", ns.RecordProfessions)


end)
