local _, ns = ...

-- Opening the game's pages and sheet WITHOUT our code doing it. Whatever our code calls (ToggleCharacter, ShowUIPanel,
-- HideUIPanel, CharacterFrame:Show) runs the game's whole opening of its character frame, and what it does then (a status
-- bar reading secret numbers), under our taint: errors, and a game that blocks its own actions after. So no call of
-- ours ever opens or closes the sheet; a button of the game's (the micro button of the character, a tab of its sheet)
-- is clicked by a secure button of ours, the game answering in its own clean run; our code only comes after (PostClick):
-- the drawer opened, a sound. Attributes of a secure button cannot change in a fight: set out of one, left as they are
-- in one, put again at its end (never wrong: they only ever click a button of the game's that is there).
--
-- Here: that helper, and the game's own keys for its character pages (reputation, currency, skills, PvP) opening
-- Wanderer's sheet with the drawer on that page, a second press shutting the drawer. Done with replacement bindings of
-- ours (never a hook that hides the game's window after it opened): one button of ours for each page, bound to the keys the
-- player gave those actions, put again when the bindings change, taken away when Outfits or its sheet is turned off. Out of
-- a fight only; in a fight the key stays the game's.

local W = Wanderer
local U = W and W.Util
local Safe = U and U.Safe

-- Secure buttons -------------------------------------------------------------------------------------------------------

local secure = setmetatable({}, { __mode = "k" }) -- button -> its target: function() -> the game's button to click, or nil
local later = false -- attributes waiting for the end of a fight

-- Whether the game acts on the press of a key (else on its release): its setting, the half of a press its buttons answer.
function ns.UseKeyDown()
	local value = Safe(GetCVar, "ActionButtonUseKeyDown")
	return value == true or value == 1 or value == "1"
end

-- The game's button that opens its character frame (a click on it is a press of the key of the sheet).
function ns.GameOpener()
	return rawget(_G, "CharacterMicroButton")
end

-- The game's tab for one of its pages ("ReputationFrame"...): its sheet's own modes, made by it and named by what they show.
function ns.GameTab(frameName)
	local sheet = rawget(_G, "CharacterFrame")
	local modes = sheet and type(sheet.ModeTabs) == "table" and sheet.ModeTabs.Tabs
	if type(modes) ~= "table" then return nil end
	for _, tab in ipairs(modes) do
		if type(tab) == "table" and tab.frameName == frameName then return tab end
	end
	return nil
end

-- A button's attributes as its target wants them now (a click on the game's button, or nothing: only our PostClick).
function ns.SecureSet(button)
	if InCombatLockdown() then
		later = true
		return
	end
	local target = secure[button] and secure[button]()
	if target then
		button:SetAttribute("type", "click")
		button:SetAttribute("clickbutton", target)
	else
		button:SetAttribute("type", nil)
		button:SetAttribute("clickbutton", nil)
	end
end

function ns.SecureRefresh()
	for button in pairs(secure) do ns.SecureSet(button) end
end

-- A secure button: target() says which button of the game's it clicks (nil: none now); post(button, ...) runs after.
function ns.SecureButton(name, parent, target, post)
	local ok, button = pcall(CreateFrame, "Button", name, parent, "SecureActionButtonTemplate")
	if not ok or not button then return nil end
	button:RegisterForClicks("AnyUp", "AnyDown")
	secure[button] = target
	-- A secure button registered for both halves of a press (the game decides which one acts: its cvar ActionButtonUseKeyDown)
	-- gets our PostClick for both: ours acts on that one half only, never twice for one press.
	button:SetScript("PostClick", function(self, which, down)
		if down ~= nil and (down and true or false) ~= ns.UseKeyDown() then return end
		if post then post(self, which, down) end
	end)
	ns.SecureSet(button)
	return button
end

-- A secure button laid over another (ours, a cross, an action): it takes the click, the hover still reaches the one below.
-- (named: a controller's key clicks a secure button by its name, the only press the game takes there)
local overs = 0
function ns.SecureOver(under, target, post)
	overs = overs + 1
	local button = ns.SecureButton("WandererOutfitsOver" .. overs, under:GetParent() or under, target, post)
	if not button then return nil end
	button.padPrimary = "LeftButton"
	button:SetAllPoints(under)
	button:SetFrameLevel((under:GetFrameLevel() or 1) + 4)
	for _, script in ipairs({ "OnEnter", "OnLeave" }) do
		button:HookScript(script, function() local run = under:GetScript(script) if run then run(under) end end)
	end
	button.under = under
	return button
end

-- The keys ---------------------------------------------------------------------------------------------------------------

-- (the game's actions and the page each one shows; skills, honor and rank have the classic ones too)
local ACTIONS = { TOGGLECHARACTER1 = "skills", TOGGLECHARACTER2 = "reputation", TOGGLECHARACTER3 = "pvp", TOGGLECHARACTER4 = "pvp",
	TOGGLECURRENCY = "currency" }
local NAMES = { skills = "WandererOutfitsKeySkills", reputation = "WandererOutfitsKeyReputation", pvp = "WandererOutfitsKeyPvP",
	currency = "WandererOutfitsKeyCurrency" }

local holder, pending
local bound = {} -- the keys bound now (each taken away by its own: nothing of the game's or the controller's is touched)

local function SheetShown()
	local sheet = ns.Sheet and ns.Sheet()
	return sheet ~= nil and sheet:IsShown()
end

-- Whether the keys are ours now: the pane wanted, the game's whole sheet not chosen.
local function Ours()
	return ns.SideWanted() and ns.DB().sheetGame ~= true
end

-- The press, after the game's click (the sheet opened by it when it was shut): the drawer on the page, or shut.
local function Pressed(page)
	if InCombatLockdown() or not Ours() then return end
	if ns.SideIsOpen() and ns.SidePage() == page and SheetShown() then return ns.SideClose() end
	local wasShut = not ns.SideIsOpen()
	local function Open()
		if SheetShown() then ns.SideOpen(page, wasShut and true or false) end
	end
	if SheetShown() then return Open() end
	-- (the sheet comes with the game's own opening, a frame later at most)
	C_Timer.After(0, Open)
end
ns.SideKeyPressed = Pressed

function ns.SideKeysApply()
	if not holder then return end
	if InCombatLockdown() then
		pending = true
		return
	end
	pending = false
	later = false
	for key in pairs(bound) do Safe(SetOverrideBinding, holder, false, key, nil) end
	bound = {}
	ns.SecureRefresh()
	if not Ours() then return end
	for action, page in pairs(ACTIONS) do
		for _, key in ipairs({ GetBindingKey(action) }) do
			if type(key) == "string" and key ~= "" then
				Safe(SetOverrideBindingClick, holder, false, key, NAMES[page], "LeftButton")
				bound[key] = true
			end
		end
	end
end

function ns.SideKeysPending() return pending or later end

function ns.InitSideKeys()
	if holder or not (W and ns.Settings) then return end
	holder = CreateFrame("Frame", "WandererOutfitsKeys", UIParent)
	for page, name in pairs(NAMES) do
		-- (the sheet shut: the click goes to the game's button that opens it; open: nothing of the game's, our drawer only)
		ns.SecureButton(name, UIParent, function()
			if SheetShown() or not Ours() then return nil end
			return ns.GameOpener()
		end, function() Pressed(page) end)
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
