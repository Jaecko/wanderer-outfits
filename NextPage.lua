local _, ns = ...
local L = ns.L

-- The window of your next piece (Next.lua): at the top how many places can be better, what you play, now or in a few levels;
-- the kinds of sources as chips; two tabs, by where they are worn or by where they are (zones, dungeons, raids, the rest); on the left your places with the best gain of each (or the places of the world, with their pieces), on the right what is better for the one
-- chosen, the best first, each with where it is, what it takes and the way there; at the foot the outings that bring the most.

local W = Wanderer
local U = W and W.Util
local Skin = W and W.Skin
local Clean, Safe = U and U.Clean, U and U.Safe
local Next = ns.Next

local WIDTH, HEIGHT, LEAST_W, LEAST_H = 900, 712, 720, 480
local GAP, PAD = 12, 14
local LIST_LEAST, LIST_MOST = 220, 300
local OUTINGS = 3
local LEAST_MIDDLE = 250 -- (the height the lists keep before the outings leave)
local RAID_ICON = "Interface\\Icons\\INV_Misc_Head_Dragon_01"

local window, head, chips, tabs, list, panel, area, loading, foot
local outings = {}
local view = { places = {}, counts = {}, better = 0, outings = {}, coming = {}, sites = {}, site = {} }
local inner = 400

-- Words -----------------------------------------------------------------------------------------------------------------------

local function PlaceName(place) return U.SlotName(place[2][1]) end

local function GainWords(judged)
	if judged.state == "better" then return L.NEXT_GAIN:format(W.UpgradePercent(judged.percent or 0)) end
	return judged.state == "new" and L.NEXT_EMPTY or L.NEXT_USEFUL
end

local function ChosenPlace()
	local prefs = Next.Prefs()
	for _, place in ipairs(Next.PLACES) do if place[1] == prefs.place then return place end end
	-- (never chosen: the first one with something better)
	for _, place in ipairs(Next.PLACES) do if view.places[place[1]] then return place end end
	return Next.PLACES[1]
end

local function PlaceByKey(key) for _, place in ipairs(Next.PLACES) do if place[1] == key then return place end end end

-- The place of the world shown (nil: none has anything): the one chosen, else the one that brings the most.
local function ChosenSite()
	local site, best = view.site[Next.Prefs().site or ""], nil
	if site then return site end
	for _, one in ipairs(view.sites) do if not best or one.sum > best.sum then best = one end end
	return best
end

local function Wear(place)
	local names, icon = {}, nil
	for _, slot in ipairs(place[2]) do
		local link = Clean(Safe(GetInventoryItemLink, "player", slot))
		if link then
			names[#names + 1] = Skin.Colorize(U.LinkName(link) or "?", "soft")
			icon = icon or { U.ItemIcon(link), (select(3, U.ItemInfo(link))) }
		end
	end
	return names, icon
end

-- The cards -------------------------------------------------------------------------------------------------------------------

local Draw
-- An offer in words (Skin.Offers' cards).
local function Words(offer)
	local judged, note = offer.judged, offer.note or ""
	if offer.need > (Clean(Safe(UnitLevel, "player")) or 1) then note = L.NEXT_AT_LEVEL:format(offer.need) .. (note ~= "" and " · " .. note or "") end
	return { icon = judged.icon, quality = judged.quality, name = judged.name, link = judged.link, gain = GainWords(judged), note = note,
		from = (Next.Prefs().sites and PlaceName(PlaceByKey(offer.place)) .. " · " or "") .. (offer.from or "") }
end

-- Drawn -----------------------------------------------------------------------------------------------------------------------

local function DrawHead()
	local prefs = Next.Prefs()
	local known, compared = Next.Known(), W.ComparisonOn()
	if not compared then head.title:SetText(L.NEXT_TITLE)
	elseif not known then head.title:SetText(L.NEXT_LOADING)
	elseif view.better == 0 then head.title:SetText(prefs.later and L.NEXT_NONE_LATER or L.NEXT_NONE)
	else head.title:SetText(U.Plural(view.better, L.NEXT_PLACE_ONE, L.NEXT_PLACES)) end
	head.sub:SetText(L.NEXT_LEVEL:format(Clean(Safe(UnitLevel, "player")) or 1) .. (known and Next.Busy() and " · " .. L.NEXT_BUSY or ""))
	head.play:Refresh()
	head.when:Select(prefs.later and "later" or "now")
	tabs:Select(prefs.sites and "sites" or "worn")
	for _, chip in ipairs(chips) do
		local source, count = Next.Source(chip.kind.key), view.counts[chip.kind.key] or 0
		chip.absent = known and not (source and source.on)
		local on = not prefs.off[chip.kind.key] and not chip.absent
		chip:Set(chip.absent and chip.kind.words or chip.kind.words .. " " .. count, on and "gold" or "grey")
		chip:SetHeight(24)
		chip:SetWidth(chip:GetWidth() + 8)
		chip:SetAlpha(on and 1 or 0.6)
	end
end

-- The places of the world by group, each group's title over them; the raids left aside: said, a click brings them.
local function DrawSites()
	local lines = {}
	local aside = Next.Prefs().off.raid and view.counts.raid or 0
	for _, one in ipairs(Next.GROUPS) do
		local group, first = one[1], true
		for _, site in ipairs(view.sites) do
			if site.group == group then
				if first then lines[#lines + 1] = { header = one[2] } end
				first = false
				lines[#lines + 1] = { name = site.name, icon = site.offers[1].judged.icon, quality = site.offers[1].judged.quality, site = site, color = { Skin.RGB("text") } }
			end
		end
		if group == "raid" and aside > 0 then
			if first then lines[#lines + 1] = { header = one[2] } end
			lines[#lines + 1] = { name = L.NEXT_SHOW_RAIDS, raids = true, icon = RAID_ICON, color = { Skin.RGB("muted") }, tip = L.NEXT_SHOW_RAIDS_DESC, n = aside }
		end
	end
	local chosen, offset = ChosenSite(), list:Clamp(#lines)
	for index, row in ipairs(list.rows) do
		local line = index <= list.count and lines[index + offset] or nil
		row:Fill(line, line and line.site and line.site == chosen, line and not line.header
			and { gain = Skin.Colorize(U.Plural(line.n or line.site.pieces, L.NEXT_COUNT_ONE, L.NEXT_COUNT), line.site and "good" or "muted") } or nil)
	end
end

local function DrawList()
	if Next.Prefs().sites then return DrawSites() end
	local chosen = ChosenPlace()
	local offset = list:Clamp(#Next.PLACES)
	for index, row in ipairs(list.rows) do
		local place = index <= list.count and Next.PLACES[index + offset] or nil
		if place then
			local offers = view.places[place[1]]
			local names, icon = Wear(place)
			local words = offers and Skin.Colorize(offers[1].judged.state == "new" and L.NEXT_SHORT_EMPTY or GainWords(offers[1].judged), "good")
				or Skin.Colorize(names[1] and L.NEXT_FINE or L.NEXT_SHORT_EMPTY, "muted")
			row:Fill({ name = PlaceName(place), icon = icon and icon[1] or ns.EmptyIcon(place[2][1]), quality = icon and icon[2] or 0, place = place,
				color = offers and { Skin.RGB("text") } or { Skin.RGB("muted") } }, place == chosen, { gain = Next.Known() and words or "" })
		else
			row:Fill(nil)
		end
	end
end

-- The level of the next known piece, wherever it goes.
local function Soonest()
	local least
	for _, level in pairs(view.coming) do least = math.min(least or level, level) end
	return least
end

local function DrawCards()
	local bySite = Next.Prefs().sites
	local place, site = not bySite and ChosenPlace() or nil, bySite and ChosenSite() or nil
	local offers = site and site.offers or place and view.places[place[1]] or {}
	if bySite then
		panel.title:SetText(site and site.name or L.NEXT_BY_SITE)
		panel.worn:SetText(site and L.NEXT_SITE_LINE:format(U.Plural(site.pieces, L.NEXT_PIECE_ONE, L.NEXT_PIECES), U.Plural(site.places, L.NEXT_WHERE_ONE, L.NEXT_WHERE))
			.. (site.note and " · " .. site.note or "") or "")
	else
		local names = Wear(place)
		panel.title:SetText(PlaceName(place))
		panel.worn:SetText(names[1] and L.NEXT_WORN:format(table.concat(names, ", ")) or L.NEXT_WORN_NONE)
	end
	panel.open.site = site
	panel.open:SetShown(site ~= nil and site.open ~= nil)
	local compared = W.ComparisonOn()
	-- (nothing to show yet: said so, never "nothing better" before every source has answered)
	local waiting = compared and not offers[1] and (Next.Busy() or not Next.Known())
	if waiting then loading:Start(L.NEXT_LOADING) else loading:Stop() end
	local none
	if not compared then none = L.NEXT_COMPARE_OFF
	elseif not offers[1] and not waiting then
		local coming = not Next.Prefs().later and (place and view.coming[place[1]] or not place and Soonest())
		none = coming and L.NEXT_COMING:format(coming) or Next.Prefs().later and L.NEXT_NOTHING_LATER or L.NEXT_NOTHING
	end
	panel.none:SetShown(none ~= nil)
	panel.none:SetText(none or "")
	area:Deal(compared and offers or {}, inner)
end

local function DrawOutings()
	foot.count = 0
	for index, box in ipairs(outings) do
		local one = view.outings[index]
		box.outing = one
		if one then
			foot.count = index
			local value, note
			if one.say then value, note = one.say(one.offers) end
			value = value or U.Plural(one.pieces, L.NEXT_PIECE_ONE, L.NEXT_PIECES)
			if not one.say and one.tasks > 0 then value = value .. ", " .. U.Plural(one.tasks, L.NEXT_TASK_ONE, L.NEXT_TASKS) end
			box:Set(one.name, value, note or one.note or "", "good")
		end
	end
end

local function Place()
	if not (window and window.laidW) then return end
	local width, height, margin = window.laidW, window.laidH, Skin.Margin() + 6
	local room, y = width - 2 * margin, Skin.GameWindows() and 34 or math.max(60, window.bodyTop or 0)
	-- The heading: its words on the left, what you play and when on the right (under them when they do not fit side by side).
	head.title:SetWidth(room)
	head.title:ClearAllPoints()
	head.title:SetPoint("TOPLEFT", window, "TOPLEFT", margin, -y)
	y = y + math.ceil(U.Measure(head.title, "GetStringHeight", 20)) + 8
	y = y + math.ceil(Skin.Flow(window, { head.play, head.sub }, margin, y, room - head.when:GetWidth() - GAP, 10, 6)) + 10
	head.when:ClearAllPoints()
	head.when:SetPoint("BOTTOMRIGHT", window, "TOPLEFT", width - margin, -(y - 8))
	y = y + math.ceil(Skin.Flow(window, chips, margin, y, room, 6, 6)) + GAP
	tabs:ClearAllPoints()
	tabs:SetPoint("TOPLEFT", window, "TOPLEFT", margin, -y)
	y = y + math.ceil(tabs:GetHeight()) + (Skin.GameWindows() and 0 or 6)
	-- The outings, when the lists keep their room.
	local footH, boxH = 0, 0
	local shown = {}
	for index = 1, foot.count or 0 do shown[index] = outings[index] end
	if shown[1] then
		local each = math.floor((room - (OUTINGS - 1) * GAP) / OUTINGS)
		boxH = Skin.StatRow(shown, each)
		footH = math.ceil(U.Measure(foot, "GetStringHeight", 14)) + 6 + boxH + GAP
		-- (by places: the list already says it, what brings the most first)
		if Next.Prefs().sites or height - y - footH - margin < LEAST_MIDDLE then footH = 0 end
	end
	local bottom = height - margin - footH
	foot:SetShown(footH > 0)
	foot:ClearAllPoints()
	foot:SetPoint("TOPLEFT", window, "TOPLEFT", margin, -(bottom + GAP))
	for index, box in ipairs(outings) do
		box:SetShown(footH > 0 and shown[index] ~= nil)
		box:ClearAllPoints()
		box:SetPoint("TOPLEFT", window, "TOPLEFT", margin + (index - 1) * (math.floor((room - (OUTINGS - 1) * GAP) / OUTINGS) + GAP), -(height - margin - boxH))
	end
	-- The places, the pieces.
	-- (a place of the world has a longer name than one of yours)
	local more = Next.Prefs().sites and 50 or 0
	local left = math.max(LIST_LEAST + more, math.min(LIST_MOST + more, math.floor(room * 0.35) + more))
	list:ClearAllPoints()
	list:SetPoint("TOPLEFT", window, "TOPLEFT", margin, -y)
	list:Resize(left, bottom - y)
	panel:ClearAllPoints()
	panel:SetPoint("TOPLEFT", window, "TOPLEFT", margin + left + GAP, -y)
	panel:SetSize(room - left - GAP, bottom - y)
	inner = room - left - GAP - 2 * PAD
	panel.worn:SetWidth(inner)
	panel.title:SetWidth(math.max(80, inner - (panel.open:IsShown() and panel.open:GetWidth() + 10 or 0)))
	local under = math.ceil(12 + U.Measure(panel.title, "GetStringHeight", 16) + 5 + U.Measure(panel.worn, "GetStringHeight", 12) + 10)
	panel.rule:ClearAllPoints()
	panel.rule:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -under)
	panel.rule:SetPoint("RIGHT", panel, "RIGHT", -PAD, 0)
	area:ClearAllPoints()
	area:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -(under + 10))
	area:SetSize(inner, math.max(40, bottom - y - under - 20))
	panel.none:SetWidth(math.max(80, inner - 40))
	loading:SetWidth(math.max(80, inner - 40))
end

local drawing
function Draw()
	if drawing or not (window and window:IsShown() and window.laidW) then return end
	drawing = true
	view = Next.View()
	DrawHead()
	DrawCards()
	DrawOutings()
	Place()
	-- (the cards again, at the room they have now)
	DrawCards()
	DrawList()
	drawing = false
end

-- Built -----------------------------------------------------------------------------------------------------------------------

local function ChipTip(chip)
	local kind, source = chip.kind, Next.Source(chip.kind.key)
	if chip.absent then return { kind.words, L.NEXT_WITH:format(kind.addon or L.ADDON) } end
	return { kind.words, source and source.say or L["NEXT_TIP_" .. kind.key:upper()], L.NEXT_CHIP_CLICK }
end

local function Build(self)
	window = self
	head = { title = Skin.Text(self, "GameFontNormalLarge", "gold"), sub = Skin.Text(self, "GameTooltipText", "soft") }
	head.title:SetJustifyH("LEFT")
	head.play = Skin.Dropdown(self, W.PlayChoices, function() return (W.PlayChoice()) end, function(id) W.PlayChoice(id) end, L.NEXT_PLAY, 150, 260, L.NEXT_PLAY_DESC)
	head.when = Skin.Choices(self, { { "now", L.NEXT_NOW }, { "later", L.NEXT_LATER } }, function(key)
		Next.Prefs().later = key == "later"
		area:Reset()
		Draw()
	end)
	chips = {}
	for index, kind in ipairs(Next.KINDS) do
		local chip = Skin.Chip(self, ChipTip, function(chip)
			if chip.absent then return end
			local off = Next.Prefs().off
			off[kind.key] = not off[kind.key] or nil
			Draw()
		end)
		chip.kind = kind
		chips[index] = chip
	end
	tabs = Skin.Choices(self, { { "worn", L.NEXT_BY_SLOT }, { "sites", L.NEXT_BY_SITE } }, function(key)
		Next.Prefs().sites = key == "sites" or nil
		list.offset = 0
		area:Reset()
		Draw()
	end, 26, { tabs = true })
	list = Skin.Table(self, { width = LIST_LEAST, rows = 8, most = 30, rowHeight = Skin.ROW.normal, titles = false, nameLeast = 70,
		columns = { { key = "gain", width = 74 } },
		onClick = function(entry)
			local prefs = Next.Prefs()
			if entry.raids then prefs.off.raid = nil
			elseif entry.site then prefs.site = entry.site.key
			else prefs.place = entry.place[1] end
			area:Reset()
			Draw()
		end,
		onDraw = function() if area then DrawList() end end })
	panel = Skin.Panel(self)
	panel.title = Skin.Text(panel, "GameTooltipHeaderText", "gold")
	panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -12)
	panel.title:SetJustifyH("LEFT")
	panel.title:SetWordWrap(true)
	panel.open = Skin.SmallButton(panel, L.NEXT_SEE_PLACE, function(button) button.site.open() end, L.NEXT_SEE_PLACE_DESC, 24)
	panel.open:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -9)
	panel.worn = Skin.Text(panel, "GameTooltipTextSmall", "muted")
	panel.worn:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -5)
	panel.worn:SetJustifyH("LEFT")
	panel.worn:SetWordWrap(true)
	panel.rule = Skin.Rule(panel, false, 0.14)
	area = Skin.Offers(panel, { words = Words, more = L.NEXT_MORE, onDraw = function() Draw() end })
	panel.none = Skin.Text(area, "GameTooltipText", "muted")
	panel.none:SetPoint("TOP", area, "TOP", 0, -30)
	panel.none:SetJustifyH("CENTER")
	panel.none:SetWordWrap(true)
	loading = Skin.Loading(area)
	loading:SetPoint("TOP", area, "TOP", 0, -36)
	foot = Skin.Caps(self, L.NEXT_OUTINGS)
	for index = 1, OUTINGS do
		local box = Skin.StatBox(self, function(one) if one.outing and one.outing.open then one.outing.open() end end)
		-- (its value is words here, not a figure: on two lines when the box is narrow)
		box.value:SetPoint("RIGHT", box, "RIGHT", -8, 0)
		box.value:SetWordWrap(true)
		outings[index] = box
	end
end

function ns.OpenNext()
	if not ns.On() then return ns.SayOff() end
	if not window then
		Skin.Window({ name = "WandererOutfitsNext", title = L.NEXT_TITLE, settings = "ext:outfits", help = L.NEXT_HELP, helpPad = L.NEXT_HELP_PAD,
			point = { "CENTER", UIParent, "CENTER", 0, 20 }, save = "outfitsNextPos", key = "outfitsNext", width = WIDTH, height = HEIGHT,
			minWidth = LEAST_W, minHeight = LEAST_H, maxWidth = 1400, maxHeight = 1100, Build = Build,
			Layout = function(self, width, height)
				self.laidW, self.laidH = width, height
				Draw()
			end, Refresh = function() Draw() end })
		window:HookScript("OnShow", function() Next.Watch(true) Draw() end)
		window:HookScript("OnHide", function() Next.Watch(false) end)
		Next.OnChanged(function() Draw() end)
		ns.OnChanged(function() if not ns.On() then window:Hide() end end)
	end
	window:Open()
end
function ns.ToggleNext() if window and window:IsShown() then window:Hide() else ns.OpenNext() end end

-- (tests)
ns.NextWindow = function() return window, { head = head, chips = chips, tabs = tabs, list = list, panel = panel, area = area, loading = loading, cards = area and area.cards, outings = outings, foot = foot } end
ns.NextDraw = function() Draw() end
