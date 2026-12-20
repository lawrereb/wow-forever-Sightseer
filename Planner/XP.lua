local addonName, ns = ...

-- Level simulation. Quest XP comes from QuestieDB's QuestXP table; the level curve is the
-- Classic one, which is an assumption for Forever until checked against UnitXPMax in game.
local XP = {}
ns.XP = XP

XP.MAX_LEVEL = 60

local toNextLevel = {
    400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600,
    8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400, 21300, 23200,
    25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400,
    50800, 54500, 58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700,
    95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500,
    153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800,
}

function XP.ToNextLevel(level)
    return toNextLevel[level]
end

-- Same scaling as Questie's Forever branch: grey quests still pay half.
function XP.QuestReward(baseXP, questLevel, charLevel)
    if charLevel >= XP.MAX_LEVEL or not baseXP or baseXP <= 0 then return 0 end
    local multiplier = 2 * (questLevel - charLevel) + 20
    if multiplier < 5 then multiplier = 5 elseif multiplier > 10 then multiplier = 10 end
    local xp = baseXP * multiplier / 10
    if xp <= 100 then
        xp = 5 * math.floor((xp + 2) / 5)
    elseif xp <= 500 then
        xp = 10 * math.floor((xp + 5) / 10)
    elseif xp <= 1000 then
        xp = 25 * math.floor((xp + 12) / 25)
    else
        xp = 50 * math.floor((xp + 25) / 50)
    end
    return xp
end

-- Highest mob level that is grey (gives no XP) to a character of this level. Classic rule.
function XP.GreyLevel(level)
    if level <= 5 then return 0 end
    if level < 40 then return level - math.floor(level / 10) - 5 end
    if level < 60 then return level - math.floor(level / 5) - 1 end
    return 51
end

-- Highest mob level that is green, i.e. below yellow. Classic: two levels or more below you.
function XP.GreenTop(level)
    return level - 3
end

-- Adds XP to a {level, xp} state, levelling up as needed.
function XP.Gain(state, amount)
    state.xp = state.xp + amount
    while state.level < XP.MAX_LEVEL and state.xp >= toNextLevel[state.level] do
        state.xp = state.xp - toNextLevel[state.level]
        state.level = state.level + 1
    end
    if state.level >= XP.MAX_LEVEL then state.xp = 0 end
end

-- Level with a fraction, for display (e.g. 23.4).
function XP.Fractional(state)
    if state.level >= XP.MAX_LEVEL then return XP.MAX_LEVEL end
    return state.level + state.xp / toNextLevel[state.level]
end
