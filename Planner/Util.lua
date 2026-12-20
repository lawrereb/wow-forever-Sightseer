local addonName, ns = ...

-- Pure Lua 5.1 helpers shared by the planner. No WoW API here: the planner also runs offline.
local Util = {}
ns.Util = Util

-- Deterministic Park-Miller generator. Every intermediate stays below 2^53, so plain doubles
-- give exact results on any Lua 5.1 build without bit operations.
local MODULUS = 2147483647
local MULTIPLIER = 16807

-- a * b mod MODULUS without leaving exact double range (every product stays below 2^47).
local function mulmod(a, b)
    local high, low = math.floor(b / 65536), b % 65536
    return ((a * high) % MODULUS * 65536 + a * low) % MODULUS
end

-- Nonlinear scramble so neighbouring seeds end up unrelated.
local function mix(x)
    for round = 1, 4 do
        x = (mulmod(x, x) + 1013904223 + round) % MODULUS
    end
    return x
end

function Util.NewRNG(seed)
    local state = mix(math.floor(seed or 1) % MODULUS)
    if state <= 0 then state = state + MODULUS - 1 end
    local rng = {}
    function rng.next()
        state = (state * MULTIPLIER) % MODULUS
        return (state - 1) / (MODULUS - 1)
    end
    return rng
end

function Util.HashString(text)
    local h = 5381
    for i = 1, #text do
        h = (h * 33 + text:byte(i)) % MODULUS
    end
    return h
end

-- Tests one bit of a mask that may exceed 32 bits (Skyborne races use bits 32 and 33).
function Util.HasBit(mask, bit)
    if not mask or mask == 0 then return true end
    return math.floor(mask / bit) % 2 == 1
end

function Util.Median(list)
    if #list == 0 then return nil end
    local copy = {}
    for i = 1, #list do copy[i] = list[i] end
    table.sort(copy)
    return copy[math.floor((#copy + 1) / 2)]
end

function Util.Percentile(sorted, p)
    if #sorted == 0 then return nil end
    local index = math.max(1, math.min(#sorted, math.floor(#sorted * p + 0.5)))
    return sorted[index]
end

-- Picks a key from scores with a softmax. temperature 0 means always the best score.
function Util.SoftmaxPick(candidates, scoreOf, temperature, rng)
    local best, bestScore
    for _, c in ipairs(candidates) do
        local s = scoreOf(c)
        if not bestScore or s > bestScore then best, bestScore = c, s end
    end
    if not best or temperature <= 0 then return best end
    local weights, total = {}, 0
    for i, c in ipairs(candidates) do
        local w = math.exp((scoreOf(c) - bestScore) / temperature)
        weights[i] = w
        total = total + w
    end
    local roll = rng.next() * total
    for i, c in ipairs(candidates) do
        roll = roll - weights[i]
        if roll <= 0 then return c end
    end
    return best
end
