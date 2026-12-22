local _, ns = ...
local L = ns.L

-- The window of your next piece (Next.lua): at the top how many places can be better, what you play, now or in a few levels;
-- the kinds of sources as chips; on the left your places with the best gain of each, on the right what is better for the one
-- chosen, the best first, each with where it is, what it takes and the way there; at the foot the outings that bring the most.

local W = Wanderer
local U = W and W.Util
local Skin = W and W.Skin
local Clean, Safe = U and U.Clean, U and U.Safe
local Next = ns.Next

local WIDTH, HEIGHT, LEAST_W, LEAST_H = 900, 680, 720, 460
local GAP, PAD = 12, 14
local LIST_LEAST, LIST_MOST = 220, 300
local FIRST = 8 -- (the cards shown at first; the rest asked for by a click)
local OUTINGS = 3
local LEAST_MIDDLE = 250 -- (the height the lists keep before the outings leave)
local ICON = 38

local window, head, chips, list, panel, area, loading, foot
local cards, outings = {}, {}
local view = { places = {}, counts = {}, better = 0, outings = {}, coming = {} }
local opened, all -- the card whose buttons are shown (its offer); every card wanted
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

local function ItemTip(self)
	local offer = self.card.offer
	if not offer then return end
	Skin.ShowGameTip(self, function(tip)
		tip:SetHyperlink(offer.judged.link)
		return true
	end, "ANCHOR_RIGHT")
end

local Draw
local function Card(index)
	local card = cards[index]
	if card then return card end
	card = Skin.Panel(area.canvas)
	-- (the whole card is the item: its tooltip, Shift for the chat, a click for what to do of it)
	local button = CreateFrame("Button", nil, card)
	button.card = card
	button:SetAllPoints()
	button:RegisterForClicks("LeftButtonUp")
	local hover = button:CreateTexture(nil, "HIGHLIGHT")
	hover:SetAllPoints()
	Skin.HoverTint(hover)
	button:SetScript("OnEnter", ItemTip)
	button:SetScript("OnLeave", function(self) Skin.HideTip(self) end)
	button:SetScript("OnClick", function()
		if U.ItemClick(card.offer.judged.link) then return end
		Skin.Play("click")
		opened = card.offer
		Draw()
	end)
	card.button = button
	card.icon = Skin.Icon(card, ICON)
	card.icon:SetPoint("TOPLEFT", card, "TOPLEFT", 10, -10)
	card.gain = Skin.Text(card, "GameFontNormal", "good")
	card.gain:SetPoint("TOPRIGHT", card, "TOPRIGHT", -12, -11)
	card.gain:SetJustifyH("RIGHT")
	card.name = Skin.Text(card, "GameFontNormal", "text")
	card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -1)
	card.name:SetPoint("RIGHT", card.gain, "LEFT", -10, 0)
	card.name:SetJustifyH("LEFT")
	card.name:SetWordWrap(false)
	card.from = Skin.Text(card, "GameTooltipTextSmall", "muted")
	card.from:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -4)
	card.from:SetJustifyH("LEFT")
	card.from:SetWordWrap(true)
	card.note = Skin.Text(card, "GameTooltipTextSmall", "soft")
	card.note:SetPoint("TOPLEFT", card.from, "BOTTOMLEFT", 0, -3)
	card.note:SetJustifyH("LEFT")
	card.note:SetWordWrap(true)
	card.acts = {}
	cards[index] = card
	return card
end

local function FillCard(card, offer, width, level)
	local judged = offer.judged
	card.offer = offer
	card:SetWidth(width)
	card.icon:Set(judged.icon, judged.quality)
	card.name:SetText(judged.name)
	Skin.Quality(card.name, judged.quality)
	card.gain:SetText(GainWords(judged))
	local room = width - ICON - 32
	card.from:SetWidth(room)
	card.note:SetWidth(room)
	card.from:SetText(offer.from or "")
	local note = offer.note or ""
	if offer.need > level then note = L.NEXT_AT_LEVEL:format(offer.need) .. (note ~= "" and " · " .. note or "") end
	card.note:SetText(note)
	local height = 11 + U.Measure(card.name, "GetStringHeight", 14) + 4 + U.Measure(card.from, "GetStringHeight", 12)
		+ (note ~= "" and 3 + U.Measure(card.note, "GetStringHeight", 12) or 0) + 11
	height = math.max(height, ICON + 20)
	-- What to do of it: on the card chosen (the best one at first).
	local acts = offer == opened and offer.actions and offer.actions(offer) or {}
	for index, act in ipairs(acts) do
		local button = card.acts[index]
		if not button then
			button = Skin.SmallButton(card, "", function(self) self.act.run() end, function(self) return self.act and self.act.tip and { self.act.text, self.act.tip } or nil end, 24)
			button:SetFrameLevel(card.button:GetFrameLevel() + 2)
			card.acts[index] = button
		end
		button.act = act
		button:SetLabel(act.text)
		button:Show()
	end
	for index = #acts + 1, #card.acts do card.acts[index]:Hide() end
	if acts[1] then height = height + Skin.Flow(card, card.acts, ICON + 20, height - 3, room, 8, 6) + 8 end
	if card.edges then card.edges.Color(Skin.RGB("gold", offer == opened and 0.45 or 0.07)) end
	card:SetHeight(math.ceil(height))
	card:Show()
	return math.ceil(height)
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

local function DrawList()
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

local function DrawCards()
	local place, level = ChosenPlace(), Clean(Safe(UnitLevel, "player")) or 1
	local offers = view.places[place[1]] or {}
	panel.title:SetText(PlaceName(place))
	local names = Wear(place)
	panel.worn:SetText(names[1] and L.NEXT_WORN:format(table.concat(names, ", ")) or L.NEXT_WORN_NONE)
	local compared = W.ComparisonOn()
	-- (nothing to show yet: said so, never "nothing better" before every source has answered)
	local waiting = compared and not offers[1] and (Next.Busy() or not Next.Known())
	if waiting then loading:Start(L.NEXT_LOADING) else loading:Stop() end
	local none
	if not compared then none = L.NEXT_COMPARE_OFF
	elseif not offers[1] and not waiting then
		local coming = not Next.Prefs().later and view.coming[place[1]]
		none = coming and L.NEXT_COMING:format(coming) or Next.Prefs().later and L.NEXT_NOTHING_LATER or L.NEXT_NOTHING
	end
	panel.none:SetShown(none ~= nil)
	panel.none:SetText(none or "")
	local there = false
	for _, offer in ipairs(offers) do there = there or offer == opened end
	if not there then opened = offers[1] end
	local width = inner - Skin.SCROLL_WIDTH - 6
	local shown = compared and ((all or #offers <= FIRST + 1) and #offers or FIRST) or 0
	local y = 0
	for index = 1, shown do
		local card = Card(index)
		card:ClearAllPoints()
		card:SetPoint("TOPLEFT", area.canvas, "TOPLEFT", 0, -y)
		y = y + FillCard(card, offers[index], width, level) + 8
	end
	for index = shown + 1, #cards do
		cards[index].offer = nil
		cards[index]:Hide()
	end
	area.more:SetShown(shown > 0 and shown < #offers)
	if area.more:IsShown() then
		area.more:SetLabel(L.NEXT_MORE:format(#offers - shown))
		area.more:ClearAllPoints()
		area.more:SetPoint("TOPLEFT", area.canvas, "TOPLEFT", 0, -y)
		y = y + 32
	end
	area:SetTotal(y)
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
	local room, y = width - 2 * margin, Skin.GameWindows() and 34 or 60
	-- The heading: its words on the left, what you play and when on the right (under them when they do not fit side by side).
	head.title:SetWidth(room)
	head.title:ClearAllPoints()
	head.title:SetPoint("TOPLEFT", window, "TOPLEFT", margin, -y)
	y = y + math.ceil(U.Measure(head.title, "GetStringHeight", 20)) + 8
	y = y + math.ceil(Skin.Flow(window, { head.play, head.sub }, margin, y, room - head.when:GetWidth() - GAP, 10, 6)) + 10
	head.when:ClearAllPoints()
	head.when:SetPoint("BOTTOMRIGHT", window, "TOPLEFT", width - margin, -(y - 8))
	y = y + math.ceil(Skin.Flow(window, chips, margin, y, room, 6, 6)) + GAP
	-- The outings, when the lists keep their room.
	local footH, boxH = 0, 0
	local shown = {}
	for index = 1, foot.count or 0 do shown[index] = outings[index] end
	if shown[1] then
		local each = math.floor((room - (OUTINGS - 1) * GAP) / OUTINGS)
		boxH = Skin.StatRow(shown, each)
		footH = math.ceil(U.Measure(foot, "GetStringHeight", 14)) + 6 + boxH + GAP
		if height - y - footH - margin < LEAST_MIDDLE then footH = 0 end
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
	local left = math.max(LIST_LEAST, math.min(LIST_MOST, math.floor(room * 0.35)))
	list:ClearAllPoints()
	list:SetPoint("TOPLEFT", window, "TOPLEFT", margin, -y)
	list:Resize(left, bottom - y)
	panel:ClearAllPoints()
	panel:SetPoint("TOPLEFT", window, "TOPLEFT", margin + left + GAP, -y)
	panel:SetSize(room - left - GAP, bottom - y)
	inner = room - left - GAP - 2 * PAD
	panel.worn:SetWidth(inner)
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
		opened, all = nil, nil
		area:ScrollTo(0)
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
	list = Skin.Table(self, { width = LIST_LEAST, rows = 8, most = #Next.PLACES, rowHeight = Skin.ROW.normal, titles = false, nameLeast = 70,
		columns = { { key = "gain", width = 74 } },
		onClick = function(entry)
			Next.Prefs().place = entry.place[1]
			opened, all = nil, nil
			area:ScrollTo(0)
			Draw()
		end,
		onDraw = function() if area then DrawList() end end })
	panel = Skin.Panel(self)
	panel.title = Skin.Text(panel, "GameTooltipHeaderText", "gold")
	panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -12)
	panel.worn = Skin.Text(panel, "GameTooltipTextSmall", "muted")
	panel.worn:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -5)
	panel.worn:SetJustifyH("LEFT")
	panel.worn:SetWordWrap(true)
	panel.rule = Skin.Rule(panel, false, 0.14)
	area = Skin.Scroller(panel, { inside = true })
	area.more = Skin.SmallButton(area.canvas, "", function()
		all = true
		Draw()
	end, nil, 24)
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
ns.NextWindow = function() return window, { head = head, chips = chips, list = list, panel = panel, area = area, loading = loading, cards = cards, outings = outings, foot = foot } end
ns.NextDraw = function() Draw() end
