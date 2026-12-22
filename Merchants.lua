local _, ns = ...
local L = ns.L

-- The gear merchants sell (MerchantData.lua), as one of the family's gear sources (Wanderer's GearSources.lua): for each piece your
-- class compares, the nearest merchant of your side who has it, its price, the standing it asks.

local W = Wanderer
local U = W and W.Util
local Clean, Safe = U and U.Clean, U and U.Safe

local SIDES = { Alliance = 1, Horde = 2 }
local FAR = 1e9 -- (another continent, or a place the game cannot measure: after every other)

local spots = {} -- merchant -> { x, y, continent } in the world, or false

local function Spot(id)
	if spots[id] == nil then
		local x, y, continent = U.MapToWorld(unpack(ns.MERCHANTS[id], 1, 3))
		spots[id] = x and { x, y, continent } or false
	end
	return spots[id]
end

-- How far a merchant is, from where you stand (here: { x, y, continent, map }).
local function Far(id, here)
	if ns.MERCHANTS[id][1] == here[4] then return 0 end
	local spot = Spot(id)
	if not (spot and here[1] and spot[3] == here[3]) then return FAR end
	return math.sqrt((spot[1] - here[1]) ^ 2 + (spot[2] - here[2]) ^ 2)
end

local function Nearest(row, side, here)
	local best, least
	for index = 2, #row do
		local one = ns.MERCHANTS[row[index]]
		if one and (not one[4] or one[4] == side) then
			local far = Far(row[index], here)
			if not least or far < least then best, least = one, far end
		end
	end
	return best
end

-- What it costs, what you lack for it: the words, and true when it cannot be yours now.
local function Price(row, money)
	if row.swap then
		local words, short = {}, false
		for index = 1, #row.swap, 2 do
			local id, count = row.swap[index], row.swap[index + 1]
			local have = U.ItemCount(id) or 0
			words[#words + 1] = L.NEXT_SWAP:format(math.min(have, count), count, U.ItemName(id) or "...")
			short = short or have < count
		end
		return table.concat(words, ", "), short
	end
	if row[1] > money then return L.NEXT_SHORT:format(U.Coins(row[1]), U.Coins(row[1] - money)), true end
	return U.Coins(row[1]), false
end

local function Offers()
	if not ns.On() then return nil end
	local list = {}
	local side = SIDES[Clean(Safe(UnitFactionGroup, "player")) or ""]
	local money = Clean(Safe(GetMoney)) or 0
	local x, y, continent = U.Here()
	local here = { x, y, continent, (U.HereOnMap()) }
	for id, row in pairs(ns.SOLD) do
		local seller = W.GearFits(id) and Nearest(row, side, here)
		if seller then
			local note, later = Price(row, money)
			if row.rep then
				local name, standing = U.Faction(row.rep[1])
				if (standing or 0) < row.rep[2] then
					local asked = Clean(rawget(_G, "FACTION_STANDING_LABEL" .. row.rep[2])) or "?"
					note, later = L.NEXT_STANDING:format(asked, name or "?") .. " · " .. note, true
				end
			end
			if row.few then note = note .. ", " .. L.NEXT_FEW end
			local place = U.MapName(seller[1], seller[2], seller[3]) or "?"
			list[#list + 1] = { item = id, from = L.NEXT_MERCHANT:format(place), note = note, later = later, price = row[1], actions = function()
				return { { text = L.NEXT_GO, tip = L.NEXT_GO_DESC, run = function()
					if not U.Go(seller[1], seller[2], seller[3], L.NEXT_MERCHANT:format(place)) then W.Print(L.NEXT_NO_WAY) end
				end } }
			end }
		end
	end
	return list
end

function ns.InitMerchants() W.RegisterGearSource("merchant", { addon = L.ADDON, offers = Offers }) end
