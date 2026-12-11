local _, ns = ...

-- The game's own keys for its character pages (reputation, currency, skills, PvP) open Wanderer's sheet with its side
-- pane on that page, a second press closing the pane. Done with replacement bindings of ours (never a hook that hides the
-- game's window after it opened): one button of ours for each page, bound to the keys the player gave those actions,
-- put again when the bindings change, taken away when Outfits or its sheet is turned off. Out of a fight only (a
-- binding cannot change in one); in a fight the key still reaches the game's own page.

local W = Wanderer
local U = W and W.Util
local Safe = U and U.Safe

-- (the game's actions and the page each one shows; skills, honor and rank have the classic ones too)
local ACTIONS = { TOGGLECHARACTER1 = "skills", TOGGLECHARACTER2 = "reputation", TOGGLECHARACTER3 = "pvp", TOGGLECHARACTER4 = "pvp",
	TOGGLECURRENCY = "currency" }
local FRAMES = { skills = "SkillsFrame", reputation = "ReputationFrame", pvp = "PVPRankFrame", currency = "TokenFrame" }
local NAMES = { skills = "WandererOutfitsKeySkills", reputation = "WandererOutfitsKeyReputation", pvp = "WandererOutfitsKeyPvP",
	currency = "WandererOutfitsKeyCurrency" }

local holder, pending
local bound = {} -- the keys bound now (each taken away by its own: nothing of the game's or the controller's is touched)

-- A key pressed: the sheet with the pane on that page, or the game's own page when it cannot be (a fight, the game's
-- sheet chosen, anything the pane refuses).
function ns.SideKey(page)
	local function Game()
		local toggle = rawget(_G, "ToggleCharacter")
		if toggle then Safe(toggle, FRAMES[page]) end
	end
	if InCombatLockdown() or not ns.SideWanted() or ns.DB().sheetGame == true then return Game() end
	if ns.SideIsOpen() and ns.SidePage() == page then return ns.SideClose() end
	local sheet = ns.Sheet and ns.Sheet()
	local instant = false
	if not (sheet and sheet:IsShown()) then
		-- (the way the game's key opens the sheet: its equipment page, Wanderer's sheet taking its place; the pane
		-- is there with it, not sliding out of it)
		instant = true
		local toggle = rawget(_G, "ToggleCharacter")
		if toggle then Safe(toggle, "PaperDollFrame", true) end
		sheet = ns.Sheet and ns.Sheet()
	end
	if sheet and sheet:IsShown() and ns.SideOpen(page, instant) then return end
	Game()
end

function ns.SideKeysApply()
	if not holder then return end
	if InCombatLockdown() then
		pending = true
		return
	end
	pending = false
	for key in pairs(bound) do Safe(SetOverrideBinding, holder, false, key, nil) end
	bound = {}
	if not ns.SideWanted() then return end
	for action, page in pairs(ACTIONS) do
		for _, key in ipairs({ GetBindingKey(action) }) do
			if type(key) == "string" and key ~= "" then
				Safe(SetOverrideBindingClick, holder, false, key, NAMES[page], "LeftButton")
				bound[key] = true
			end
		end
	end
end

function ns.SideKeysPending() return pending end

function ns.InitSideKeys()
	if holder or not (W and ns.Settings) then return end
	holder = CreateFrame("Frame", "WandererOutfitsKeys", UIParent)
	for page, name in pairs(NAMES) do
		local button = CreateFrame("Button", name, UIParent)
		button:SetScript("OnClick", function() ns.SideKey(page) end)
	end
	for _, event in ipairs({ "UPDATE_BINDINGS", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do pcall(holder.RegisterEvent, holder, event) end
	holder:SetScript("OnEvent", function() ns.SideKeysApply() end)
	ns.SideKeysFrame = function() return holder end -- (tests)
	if ns.OnChanged then ns.OnChanged(ns.SideKeysApply) end
	ns.SideKeysApply()
end

-- (started with the sheet, once Wanderer's check has passed)
local init = ns.InitSheet
if init then
	function ns.InitSheet(...)
		init(...)
		ns.InitSideKeys()
	end
end
