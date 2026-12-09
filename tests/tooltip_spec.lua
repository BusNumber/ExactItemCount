-- tests/tooltip_spec.lua -- the render path, end to end: fake TooltipData in, recorded
-- AddLine text out, driven through the post-call Tooltip.lua registered at load.
local T = ...
local test, assertTrue, assertEq = T.test, T.assertTrue, T.assertEq
local loadAddon, H = T.loadAddon, T.H

local DOT = " \194\183 " -- the suffix separator (UTF-8 middle dot)

-- Plain-item world: Acorn owned bags 1 + warband 3 + alt Liara 1. Total 5.
local function plainDB(S)
	S.defineItem(301, { name = "Acorn" })
	return H.db({
		chars = {
			[H.OWN] = H.charStore({ bags = H.dbItems({ { id = 301, count = 1 } }) }),
			["Liara-RealmA"] = H.charStore({ bags = H.dbItems({ { id = 301, count = 1 } }) }),
		},
		warband = H.dbItems({ { id = 301, count = 3 } }),
	})
end

-- All six source kinds for one plain item: bags 1 + bank 2 + warband 3 + equipped 4
-- + mail 2 + alts Liara 5, Bram 1. Total 18.
local function suffixDB(S)
	S.defineItem(301, { name = "Acorn" })
	return H.db({
		chars = {
			[H.OWN] = H.charStore({
				bags = H.dbItems({ { id = 301, count = 1 } }),
				bank = H.dbItems({ { id = 301, count = 2 } }),
				equipped = H.dbItems({ { id = 301, count = 4 } }),
				mail = H.dbItems({ { id = 301, count = 2 } }),
			}),
			["Liara-RealmA"] = H.charStore({ bags = H.dbItems({ { id = 301, count = 5 } }) }),
			["Bram-RealmA"] = H.charStore({ bags = H.dbItems({ { id = 301, count = 1 } }) }),
		},
		warband = H.dbItems({ { id = 301, count = 3 } }),
	})
end

-- Four alts with distinct counts, for the detail-mode shapes. Total 12.
local function altsDB(S)
	S.defineItem(301, { name = "Acorn" })
	local function one(n)
		return H.charStore({ bags = H.dbItems({ { id = 301, count = n } }) })
	end
	return H.db({ chars = {
		[H.OWN] = one(1),
		["Alva-R"] = one(5), ["Bea-R"] = one(3), ["Cal-R"] = one(2), ["Dee-R"] = one(1),
	} })
end

-- Quality world: "Rousing Fiber", silver (201) own bags 3 + warband 2, gold (202)
-- alt Liara 5. Total 10. qLink = the hovered silver link.
local qLink
local function qualityDB(S)
	S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
	S.defineItem(202, { name = "Rousing Fiber", reagent = 2 })
	qLink = S.link(201, "s")
	return H.db({
		chars = {
			[H.OWN] = H.charStore({ bags = H.dbItems({ { id = 201, count = 3, link = qLink } }) }),
			["Liara-RealmA"] = H.charStore({
				bags = H.dbItems({ { id = 202, count = 5, link = S.link(202, "g") } }),
			}),
		},
		warband = H.dbItems({ { id = 201, count = 2, link = S.link(201, "s2") } }),
	})
end

-- ---------------------------------------------------------------- routing

test("post_call_registered_for_item_data_type", function()
	local _, S = loadAddon({ noPEW = true })
	assertEq(S.itemPostCallType, _G.Enum.TooltipDataType.Item)
end)

test("plain_item_total_with_suffix", function()
	loadAddon({ noPEW = true, db = plainDB })
	local tip = H.hover({ id = 301 })
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 5 (bags 1" .. DOT .. "warband 3" .. DOT .. "Liara 1)",
	})
	H.assertSectionInvariant(tip)
end)

test("zero_total_renders_bare_line", function()
	loadAddon({ noPEW = true, db = plainDB })
	local tip = H.hover({ id = 999 }) -- owned nowhere
	assertEq(H.plainLines(tip), { " ", "Total items owned: 0" })
end)

test("hidezero_suppresses_section_and_spacer", function()
	local ns = loadAddon({ noPEW = true, db = plainDB })
	ns.GetSettings().hideZero = true
	assertEq(#H.hover({ id = 999 }).lines, 0) -- nothing strays, not even the spacer
	assertEq(#H.hover({ id = 301 }).lines, 2) -- owned items are unaffected
end)

test("forbidden_tooltip_untouched", function()
	loadAddon({ noPEW = true, db = plainDB })
	assertEq(#H.hover({ id = 301 }, { forbidden = true }).lines, 0)
end)

test("missing_data_or_id_bails", function()
	loadAddon({ noPEW = true, db = plainDB })
	assertEq(#H.hover(nil).lines, 0)
	assertEq(#H.hover({}).lines, 0) -- neither id nor a resolvable link
end)

test("recipe_id_link_disagreement_drops_link", function()
	local productLink
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(310, { name = "Recipe: Feast" })      -- NO classID: not recipe-class
		S.defineItem(311, { name = "Feast", reagent = 2 }) -- the embedded item
		productLink = S.link(311, "prod")
		return H.db({ chars = { [H.OWN] = H.charStore({ bags = H.dbItems({
			{ id = 310, count = 2 },
			{ id = 311, count = 7, link = S.link(311, "owned") },
		}) }) } })
	end })
	-- The tooltip data carries one id but resolves another item's link: the link must be
	-- dropped and the count keyed off the id -- otherwise the embedded item's quality
	-- would hijack the section onto the wrong item. And since the hovered item is NOT
	-- recipe-class, the mismatch must not fabricate a product sub-section either.
	local tip = H.hover({ id = 310, hyperlink = productLink })
	H.assertSectionInvariant(tip)
	assertEq(H.plainLines(tip)[2], "Total items owned: 2 (bags 2)")
	for _, raw in ipairs(H.plainLines(tip)) do
		assertTrue(raw:find("Crafted items", 1, true) == nil,
			"a non-recipe id/link mismatch never grows a product sub-section")
	end
end)

test("gear_id_without_link_tolerated", function()
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(101, { name = "Forged Chest", equipLoc = "INVTYPE_CHEST" })
		return H.db({ chars = { [H.OWN] = H.charStore({ bags = H.dbItems({
			{ id = 101, count = 2, ilvl = 645, link = S.link(101, "r4", { ilvl = 645, crafted = 4 }) },
		}) }) } })
	end })
	-- TooltipData's id and hyperlink are both optional: an id can arrive with no link at
	-- all. No hovered ilvl then -- the owned rows must still render without erroring
	-- (the stub hard-errors if a nil link ever reaches GetDetailedItemLevelInfo).
	local tip = H.hover({ id = 101 })
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	assertEq(plain[2], "Total items owned: 2 (bags 2)")
	assertTrue(plain[3]:find("645", 1, true) ~= nil, "the owned ilvl row still renders")
end)

test("link_only_data_derives_id_and_displayed_fallback", function()
	local l645
	local _, S = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(101, { name = "Forged Chest", equipLoc = "INVTYPE_CHEST" })
		l645 = S.link(101, "r4", { ilvl = 645, crafted = 4 })
		return H.db({ chars = { [H.OWN] = H.charStore({ bags = H.dbItems({
			{ id = 101, count = 2, ilvl = 645, link = l645 },
		}) }) } })
	end })
	-- No id at all: it derives from the hyperlink.
	local tip = H.hover({ hyperlink = l645 })
	assertEq(H.parseLine(tip.lines[2]), 2)
	-- An id with no hyperlink: TooltipUtil.GetDisplayedItem supplies the hovered link
	-- (and it agrees with the id, so it is kept -- the hovered row highlights).
	S.displayedLink = l645
	tip = H.hover({ id = 101 })
	assertTrue(tip.lines[3]:find("|cffffd100", 1, true) ~= nil,
		"hovered ilvl resolved via the displayed-item fallback")
end)

-- ---------------------------------------------------------------- gear path

test("gear_rows_highest_first_with_invariants", function()
	local l645
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(101, { name = "Forged Chest", equipLoc = "INVTYPE_CHEST" })
		l645 = S.link(101, "r4", { ilvl = 645, crafted = 4 })
		local l658 = S.link(101, "r5", { ilvl = 658, crafted = 5 })
		return H.db({ chars = { [H.OWN] = H.charStore({
			bags = H.dbItems({ { id = 101, count = 2, ilvl = 645, link = l645 } }),
			bank = H.dbItems({ { id = 101, count = 1, ilvl = 658, link = l658 } }),
		}) } })
	end })
	local tip = H.hover({ id = 101, hyperlink = l645 })
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	assertEq(#plain, 4) -- spacer, total, one row per ilvl
	-- highest first; ilvl leads, the rank star trails as a badge
	assertEq(plain[3], "  658 {Professions-ChatIcon-Quality-Tier5}: 1 (bank 1)")
	assertEq(plain[4], "  645 {Professions-ChatIcon-Quality-Tier4}: 2 (bags 2)")
	-- hovered 645: gold label + white count; the other row dim
	assertTrue(tip.lines[4]:find("|cffffd100", 1, true) ~= nil, "hovered row gold")
	assertTrue(tip.lines[4]:find("|cffffffff2|r", 1, true) ~= nil, "hovered count white")
	assertTrue(tip.lines[3]:find("|cffb3b3b3", 1, true) ~= nil, "non-hovered row dim")
end)

test("gear_hovered_unowned_rank_gets_zero_row", function()
	local l671
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(101, { name = "Forged Chest", equipLoc = "INVTYPE_CHEST" })
		l671 = S.link(101, "r5hi", { ilvl = 671, crafted = 5 })
		return H.db({ chars = { [H.OWN] = H.charStore({ bags = H.dbItems({
			{ id = 101, count = 2, ilvl = 645, link = S.link(101, "r4", { ilvl = 645, crafted = 4 }) },
		}) }) } })
	end })
	local tip = H.hover({ id = 101, hyperlink = l671 }) -- the rank about to be crafted
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	assertEq(plain[3], "  671 {Professions-ChatIcon-Quality-Tier5}: 0") -- synthetic: no suffix
	assertTrue(tip.lines[3]:find("|cffffd100", 1, true) ~= nil, "the zero row is the hovered one")
	assertEq(plain[4], "  645 {Professions-ChatIcon-Quality-Tier4}: 2 (bags 2)")
end)

test("gear_zero_total_collapses_to_total_line", function()
	local l645
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(101, { name = "Forged Chest", equipLoc = "INVTYPE_CHEST" })
		l645 = S.link(101, "r4", { ilvl = 645, crafted = 4 })
		return H.db({}) -- owned nowhere: no synthetic row either
	end })
	assertEq(H.plainLines(H.hover({ id = 101, hyperlink = l645 })), { " ", "Total items owned: 0" })
end)

test("gear_row_label_shapes", function()
	local lTrack
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(102, { name = "Dropped Helm", equipLoc = "INVTYPE_HEAD" })
		lTrack = S.link(102, "t", { ilvl = 613 })
		return H.db({ chars = { [H.OWN] = H.charStore({ bags = H.dbItems({
			{ id = 102, count = 1, ilvl = 613, link = lTrack,
				track = { name = "Hero", step = 2, max = 6 } },
			{ id = 102, count = 1, ilvl = 600, link = S.link(102, "p", { ilvl = 600 }) },
		}) }) } })
	end })
	local tip = H.hover({ id = 102, hyperlink = lTrack })
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	assertEq(plain[3], "  613 (H 2/6): 1 (bags 1)") -- upgrade track: first letter + progress
	assertEq(plain[4], "  ilvl 600: 1 (bags 1)")    -- trackless plain gear: bare-number prefix
end)

test("gear_synthetic_row_track_from_hovered_lines", function()
	local lHover
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(102, { name = "Dropped Helm", equipLoc = "INVTYPE_HEAD" })
		lHover = S.link(102, "hi", { ilvl = 626 })
		return H.db({ chars = { [H.OWN] = H.charStore({ bags = H.dbItems({
			{ id = 102, count = 1, ilvl = 613, link = S.link(102, "lo", { ilvl = 613 }),
				track = { name = "Hero", step = 2, max = 6 } },
		}) }) } })
	end })
	-- The synthetic owned-0 row has no stored group; its track comes from the hovered
	-- tooltip's own lines. "\195\137" = "É": the badge takes the first UTF-8 character
	-- whole, never a mojibake first byte.
	local tip = H.hover({ id = 102, hyperlink = lHover, lines = {
		{ leftText = "Upgrade Level: \195\137claireur 3/6" },
	} })
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	assertEq(plain[3], "  626 (\195\137 3/6): 0")
	assertEq(plain[4], "  613 (H 2/6): 1 (bags 1)")
end)

-- ---------------------------------------------------------------- quality path

test("quality_rows_best_first_with_invariants", function()
	loadAddon({ noPEW = true, db = qualityDB })
	local tip = H.hover({ id = 201, hyperlink = qLink })
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	assertEq(plain[2], "Total items owned: 10 (bags 3" .. DOT .. "warband 2" .. DOT .. "Liara 5)")
	assertEq(plain[3], "  {Professions-ChatIcon-Quality-12-Tier2}: 5 (Liara 5)") -- gold first
	assertEq(plain[4], "  {Professions-ChatIcon-Quality-12-Tier1}: 5 (bags 3" .. DOT .. "warband 2)")
	-- hovering silver: only the emphasis moves, never the order
	assertTrue(tip.lines[4]:find("|cffffd100", 1, true) ~= nil, "hovered tier gold")
	assertTrue(tip.lines[3]:find("|cffb3b3b3", 1, true) ~= nil, "other tier dim")
end)

test("quality_hovered_tier_owned_zero_row", function()
	local lGold
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
		S.defineItem(202, { name = "Rousing Fiber", reagent = 2 })
		lGold = S.link(202, "g")
		return H.db({ chars = { [H.OWN] = H.charStore({ bags = H.dbItems({
			{ id = 201, count = 3, link = S.link(201, "s") },
		}) }) } })
	end })
	local tip = H.hover({ id = 202, hyperlink = lGold }) -- hovering the unowned gold tier
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	assertEq(plain[3], "  {Professions-ChatIcon-Quality-12-Tier2}: 0") -- shown even at 0
	assertTrue(tip.lines[3]:find("|cffffd100", 1, true) ~= nil, "hovered zero row gold")
	assertEq(plain[4], "  {Professions-ChatIcon-Quality-12-Tier1}: 3 (bags 3)")
end)

test("quality_same_name_and_tier_merge_counts_and_sources", function()
	local lS
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
		S.defineItem(204, { name = "Rousing Fiber", reagent = 1 }) -- same name AND tier
		lS = S.link(201, "s")
		return H.db({ chars = { [H.OWN] = H.charStore({
			bags = H.dbItems({ { id = 201, count = 3, link = lS } }),
			bank = H.dbItems({ { id = 204, count = 2, link = S.link(204, "x") } }),
		}) } })
	end })
	local tip = H.hover({ id = 201, hyperlink = lS })
	H.assertSectionInvariant(tip) -- the merged row's suffix must still sum to its count
	local plain = H.plainLines(tip)
	assertEq(plain[2], "Total items owned: 5 (bags 3" .. DOT .. "bank 2)")
	assertEq(plain[3], "  {Professions-ChatIcon-Quality-12-Tier1}: 5 (bags 3" .. DOT .. "bank 2)")
	assertEq(#plain, 3) -- one row: counts AND sources merged
end)

test("quality_unresolvable_sibling_all_or_nothing", function()
	local lS
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
		-- 202: alt-owned, never seen this session -- no name, no quality; only its stored
		-- link (bracket name, no resolvable tier) represents it.
		local lCold = S.link(202, "cold", { name = "Rousing Fiber" })
		-- 203: an unrelated same-name item -- name resolves, but it has no quality.
		S.defineItem(203, { name = "Rousing Fiber" })
		lS = S.link(201, "s")
		return H.db({
			chars = {
				[H.OWN] = H.charStore({ bags = H.dbItems({ { id = 201, count = 3, link = lS } }) }),
				["Liara-RealmA"] = H.charStore({ bags = H.dbItems({
					{ id = 202, count = 5, link = lCold },
					{ id = 203, count = 7, link = S.link(203, "dup") },
				}) }),
			},
		})
	end })
	local tip = H.hover({ id = 201, hyperlink = lS })
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	-- Neither the cold-cache sibling nor the namesake may inflate the total: membership
	-- is all-or-nothing, so total == sum of rows under every cache state.
	assertEq(plain[2], "Total items owned: 3 (bags 3)")
	assertEq(#plain, 3)
end)

test("quality_request_load_once_per_rejected_id", function()
	local lS, lCold
	local _, S = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
		lCold = S.link(202, "cold", { name = "Rousing Fiber" })
		-- 205 joins by name via GetItemNameByID but has NO stored link: already-cached
		-- item data, nothing to request.
		S.defineItem(205, { name = "Rousing Fiber" })
		lS = S.link(201, "s")
		return H.db({
			chars = {
				[H.OWN] = H.charStore({ bags = H.dbItems({ { id = 201, count = 3, link = lS } }) }),
				["Liara-RealmA"] = H.charStore({ bags = H.dbItems({
					{ id = 202, count = 5, link = lCold },
					{ id = 205, count = 1 },
				}) }),
			},
		})
	end })
	H.hover({ id = 201, hyperlink = lS })
	H.hover({ id = 201, hyperlink = lS }) -- second hover in the SAME session
	-- One cache-prime per id per session, passing the stored link (string-typed API);
	-- nothing for the linkless id.
	assertEq(S.calls.requestLoad, { lCold })
end)

test("quality_hovered_item_is_always_a_member", function()
	-- The hovered item's tier comes from the link in hand. Its stored entry may carry no
	-- link at all, and the item by itself may not say its tier (here only the hovered
	-- link does): it still belongs to its own total.
	local lHover
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber" })
		lHover = S.link(201, "h", { reagent = 1 })
		return H.db({ chars = { [H.OWN] = H.charStore({
			bags = H.dbItems({ { id = 201, count = 3 } }), -- stored without a link
		}) } })
	end })
	local tip = H.hover({ id = 201, hyperlink = lHover })
	H.assertSectionInvariant(tip)
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 3 (bags 3)",
		"  {Professions-ChatIcon-Quality-12-Tier1}: 3 (bags 3)",
	})
end)

test("quality_linkless_sibling_joins_and_plain_namesake_stays_out", function()
	-- A sibling tier stored with no link resolves its tier from the item itself and
	-- joins. An unrelated item of the same name has no tier however it is asked, so it
	-- still contributes nothing -- and nothing is requested for either (a linkless id
	-- matched by name is already in the item cache).
	local lS
	local _, S = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
		S.defineItem(202, { name = "Rousing Fiber", reagent = 2 })
		S.defineItem(203, { name = "Rousing Fiber" })
		lS = S.link(201, "s")
		return H.db({ chars = {
			[H.OWN] = H.charStore({ bags = H.dbItems({ { id = 201, count = 3, link = lS } }) }),
			["Liara-RealmA"] = H.charStore({ bags = H.dbItems({
				{ id = 202, count = 5 }, { id = 203, count = 9 },
			}) }),
		} })
	end })
	local tip = H.hover({ id = 201, hyperlink = lS })
	H.assertSectionInvariant(tip)
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 8 (bags 3" .. DOT .. "Liara 5)",
		"  {Professions-ChatIcon-Quality-12-Tier2}: 5 (Liara 5)",
		"  {Professions-ChatIcon-Quality-12-Tier1}: 3 (bags 3)",
	})
	assertEq(S.calls.requestLoad, {})
end)

test("quality_hover_without_a_link_still_joins_its_tiers", function()
	-- Tooltip data that names only the item: its tier is read from the item itself, so
	-- the section is the same one the full link gets.
	loadAddon({ noPEW = true, db = qualityDB })
	local tip = H.hover({ id = 201 })
	H.assertSectionInvariant(tip)
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 10 (bags 3" .. DOT .. "warband 2" .. DOT .. "Liara 5)",
		"  {Professions-ChatIcon-Quality-12-Tier2}: 5 (Liara 5)",
		"  {Professions-ChatIcon-Quality-12-Tier1}: 5 (bags 3" .. DOT .. "warband 2)",
	})
	assertEq(H.plainLines(H.hover({ id = 201, hyperlink = qLink })), H.plainLines(tip))
end)

test("quality_real_shaped_cold_siblings_join_or_are_asked_to_load", function()
	-- Real quality links carry the tier icon inside the brackets. Two siblings whose
	-- item data is not loaded are known only by such links: one link resolves its tier
	-- and joins; the other cannot, so it is left out and asked to load -- which only
	-- happens because its name, read past the icon markup, matched in the first place.
	local lS, lCold
	local _, S = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
		lS = S.qualityLink(201, "s", 1)
		lCold = S.qualityLink(204, "c", 2, { name = "Rousing Fiber" })
		return H.db({ chars = {
			[H.OWN] = H.charStore({ bags = H.dbItems({ { id = 201, count = 3, link = lS } }) }),
			["Liara-RealmA"] = H.charStore({ bags = H.dbItems({
				{ id = 202, count = 5,
					link = S.qualityLink(202, "g", 2, { name = "Rousing Fiber", reagent = 2 }) },
				{ id = 204, count = 9, link = lCold },
			}) }),
		} })
	end })
	local tip = H.hover({ id = 201, hyperlink = lS })
	H.assertSectionInvariant(tip)
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 8 (bags 3" .. DOT .. "Liara 5)",
		"  {Professions-ChatIcon-Quality-12-Tier2}: 5 (Liara 5)",
		"  {Professions-ChatIcon-Quality-12-Tier1}: 3 (bags 3)",
	})
	assertEq(S.calls.requestLoad, { lCold })
end)

test("quality_zero_total_collapse_and_hidezero", function()
	local lS
	local ns = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
		lS = S.link(201, "s")
		return H.db({}) -- owned nowhere
	end })
	local tip = H.hover({ id = 201, hyperlink = lS })
	assertEq(H.plainLines(tip), { " ", "Total items owned: 0" }) -- no tier rows at zero
	ns.GetSettings().hideZero = true
	assertEq(#H.hover({ id = 201, hyperlink = lS }).lines, 0)
end)

-- ---------------------------------------------------------------- recipe product

-- Recipe world: recipe 310 (recipe-class) owned bags 1, crafting the two-tier "Feast" --
-- silver (311) own bags 4, gold (312) alt Liara 8. Product total 12. rLink = the
-- embedded product link a recipe tooltip resolves (the gold tier).
local rLink
local function recipeDB(S)
	S.defineItem(310, { name = "Recipe: Feast", classID = 9 })
	S.defineItem(311, { name = "Feast", reagent = 1 })
	S.defineItem(312, { name = "Feast", reagent = 2 })
	rLink = S.link(312, "prod")
	return H.db({
		chars = {
			[H.OWN] = H.charStore({ bags = H.dbItems({
				{ id = 310, count = 1 },
				{ id = 311, count = 4, link = S.link(311, "s") },
			}) }),
			["Liara-RealmA"] = H.charStore({ bags = H.dbItems({
				{ id = 312, count = 8, link = S.link(312, "g") },
			}) }),
		},
	})
end

test("recipe_renders_recipe_line_then_product_section", function()
	loadAddon({ noPEW = true, db = recipeDB })
	local tip = H.hover({ id = 310, hyperlink = rLink })
	H.assertSectionInvariant(tip) -- product rows sum to the product lead, per scope
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 1 (bags 1)",
		"Crafted items: 12 (bags 4" .. DOT .. "Liara 8)",
		"  {Professions-ChatIcon-Quality-12-Tier2}: 8 (Liara 8)",
		"  {Professions-ChatIcon-Quality-12-Tier1}: 4 (bags 4)",
	})
end)

test("recipe_product_no_hovered_variant", function()
	local pLink
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(310, { name = "Recipe: Feast", classID = 9 })
		S.defineItem(311, { name = "Feast", reagent = 1 })
		S.defineItem(312, { name = "Feast", reagent = 2 })
		pLink = S.link(312, "prod")
		-- 313: alt-owned name sibling, never seen this session -- tier unresolvable.
		local lCold = S.link(313, "cold", { name = "Feast" })
		return H.db({ chars = {
			[H.OWN] = H.charStore({ bags = H.dbItems({
				{ id = 310, count = 1 },
				{ id = 311, count = 4, link = S.link(311, "s") },
			}) }),
			["Liara-RealmA"] = H.charStore({ bags = H.dbItems({
				{ id = 313, count = 9, link = lCold },
			}) }),
		} })
	end })
	local tip = H.hover({ id = 310, hyperlink = pLink })
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	-- The embedded link is the gold tier, owned 0: nothing in the product block is under
	-- the cursor, so no synthetic 0-row and no gold emphasis anywhere. The cold-cache
	-- sibling stays all-or-nothing: it inflates neither the count nor the rows.
	assertEq(plain[3], "Crafted items: 4 (bags 4)")
	assertEq(plain[4], "  {Professions-ChatIcon-Quality-12-Tier1}: 4 (bags 4)")
	assertEq(#plain, 4)
	for _, raw in ipairs(tip.lines) do
		assertTrue(raw:find("|cffffd100", 1, true) == nil, "no gold emphasis in the section")
	end
end)

test("recipe_product_gear_breakdown", function()
	local pLink
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(320, { name = "Plans: Forged Chest", classID = 9 })
		S.defineItem(101, { name = "Forged Chest", equipLoc = "INVTYPE_CHEST" })
		pLink = S.link(101, "r5hi", { ilvl = 671, crafted = 5 })
		return H.db({ chars = { [H.OWN] = H.charStore({
			bags = H.dbItems({
				{ id = 320, count = 1 },
				{ id = 101, count = 2, ilvl = 645, link = S.link(101, "r4", { ilvl = 645, crafted = 4 }) },
			}),
			bank = H.dbItems({
				{ id = 101, count = 1, ilvl = 658, link = S.link(101, "r5", { ilvl = 658, crafted = 5 }) },
			}),
		}) } })
	end })
	local tip = H.hover({ id = 320, hyperlink = pLink })
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	assertEq(plain[2], "Total items owned: 1 (bags 1)")
	assertEq(plain[3], "Crafted items: 3 (bags 2" .. DOT .. "bank 1)")
	-- gear product: per-ilvl rows highest first, all dim -- and no synthetic row for the
	-- embedded link's own 671 (owned 0), because nothing in the block is hovered
	assertEq(plain[4], "  658 {Professions-ChatIcon-Quality-Tier5}: 1 (bank 1)")
	assertEq(plain[5], "  645 {Professions-ChatIcon-Quality-Tier4}: 2 (bags 2)")
	assertEq(#plain, 5)
	for _, raw in ipairs(tip.lines) do
		assertTrue(raw:find("|cffffd100", 1, true) == nil, "no gold emphasis in the product block")
	end
end)

test("product_hovered_directly_single_section", function()
	loadAddon({ noPEW = true, db = recipeDB })
	local tip = H.hover({ id = 312, hyperlink = rLink }) -- the product itself, not the recipe
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	assertEq(plain[2], "Total items owned: 12 (bags 4" .. DOT .. "Liara 8)")
	assertTrue(tip.lines[3]:find("|cffffd100", 1, true) ~= nil, "hovered tier gold as usual")
	for _, raw in ipairs(plain) do
		assertTrue(raw:find("Crafted items", 1, true) == nil, "exactly one normal section")
	end
end)

test("recipe_without_product_link_recipe_only", function()
	local _, S = loadAddon({ noPEW = true, db = recipeDB })
	-- No link at all (and no displayed-item fallback): the product is unknowable.
	assertEq(H.plainLines(H.hover({ id = 310 })), { " ", "Total items owned: 1 (bags 1)" })
	-- A link that agrees with the id (the recipe's own): likewise no product sub-section.
	local tip = H.hover({ id = 310, hyperlink = S.link(310, "self") })
	assertEq(H.plainLines(tip), { " ", "Total items owned: 1 (bags 1)" })
end)

test("recipe_product_mode_tristate", function()
	local ns, S = loadAddon({ noPEW = true, db = recipeDB })
	ns.GetSettings().recipeProductMode = "never"
	assertEq(#H.hover({ id = 310, hyperlink = rLink }).lines, 2) -- recipe line only
	ns.GetSettings().recipeProductMode = "modifier"
	assertEq(#H.hover({ id = 310, hyperlink = rLink }).lines, 2) -- key up: hidden
	S.keys.ALT = true
	local tip = H.hover({ id = 310, hyperlink = rLink })
	assertTrue(H.plainLines(tip)[3]:find("Crafted items", 1, true) ~= nil,
		"product sub-section appears while the key is held")
	H.assertSectionInvariant(tip)
end)

test("recipe_product_nil_settings_shows", function()
	-- No settings layer loaded: the product sub-section defaults to shown, matching the
	-- "always" default the sanitizer would fill.
	loadAddon({ noPEW = true, without = { ["Settings.lua"] = true }, db = recipeDB })
	local tip = H.hover({ id = 310, hyperlink = rLink })
	assertTrue(H.plainLines(tip)[3]:find("Crafted items", 1, true) ~= nil,
		"nil settings render the product sub-section")
	H.assertSectionInvariant(tip)
end)

test("recipe_hidezero_per_subsection", function()
	local pOwned, pNone
	local ns = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(310, { name = "Recipe: Feast", classID = 9 })    -- owned 1
		S.defineItem(330, { name = "Recipe: Feast II", classID = 9 }) -- owned 0
		S.defineItem(311, { name = "Feast", reagent = 1 })            -- owned 4
		S.defineItem(206, { name = "Broth", reagent = 1 })            -- owned 0
		pOwned = S.link(311, "p1")
		pNone = S.link(206, "p2")
		return H.db({ chars = { [H.OWN] = H.charStore({ bags = H.dbItems({
			{ id = 310, count = 1 },
			{ id = 311, count = 4, link = S.link(311, "s") },
		}) }) } })
	end })
	ns.GetSettings().hideZero = true
	-- both above zero: both sub-sections render
	local plain = H.plainLines(H.hover({ id = 310, hyperlink = pOwned }))
	assertEq(plain[2], "Total items owned: 1 (bags 1)")
	assertEq(plain[3], "Crafted items: 4 (bags 4)")
	-- recipe 0, product > 0: the zero recipe line drops, the product block stays
	local tip = H.hover({ id = 330, hyperlink = pOwned })
	H.assertSectionInvariant(tip) -- a lone "Crafted items" lead satisfies the invariant
	assertEq(H.plainLines(tip), {
		" ",
		"Crafted items: 4 (bags 4)",
		"  {Professions-ChatIcon-Quality-12-Tier1}: 4 (bags 4)",
	})
	-- recipe > 0, product 0: the recipe line stays, the zero product block drops
	assertEq(H.plainLines(H.hover({ id = 310, hyperlink = pNone })),
		{ " ", "Total items owned: 1 (bags 1)" })
	-- both zero: nothing at all, not even the spacer
	assertEq(#H.hover({ id = 330, hyperlink = pNone }).lines, 0)
	-- hideZero off: both zeros render bare
	ns.GetSettings().hideZero = false
	assertEq(H.plainLines(H.hover({ id = 330, hyperlink = pNone })),
		{ " ", "Total items owned: 0", "Crafted items: 0" })
end)

test("recipe_product_mode_modifier_matters", function()
	local ns, S = loadAddon({ noPEW = true, db = recipeDB })
	S.watched.GameTooltip.shown = true
	-- everything else "always": only the product gating varies with the key
	ns.GetSettings().recipeProductMode = "modifier"
	S.pressModifier("LALT", true)
	assertEq(S.watched.GameTooltip.refreshCount, 1)
	ns.GetSettings().recipeProductMode = "always"
	S.pressModifier("LALT", false)
	assertEq(S.watched.GameTooltip.refreshCount, 1) -- nothing varies: no rebuild
end)

test("secondary_data_post_call_skipped", function()
	loadAddon({ noPEW = true, db = recipeDB })
	-- The same frame's post-call fires again with the embedded product's own data: the
	-- frame's primary data disagrees, so the render is skipped -- never a second section.
	assertEq(#H.hover({ id = 312, hyperlink = rLink }, { primary = { id = 310 } }).lines, 0)
	-- Primary data matching the processed data renders normally (fakes WITHOUT a
	-- GetTooltipData method render too -- every other test in this file proves that).
	assertTrue(#H.hover({ id = 310, hyperlink = rLink }, { primary = { id = 310 } }).lines > 0,
		"matching primary data renders")
end)

-- ---------------------------------------------------------------- auction sub-section

-- Auction world: crafted chest 101 -- own bags 2@645 (R4); listings: own 1@658 (R5),
-- alt Liara 2@645 (R4). aLink = the hovered R4 link.
local aLink
local function auctionDB(S)
	S.defineItem(101, { name = "Forged Chest", equipLoc = "INVTYPE_CHEST" })
	aLink = S.link(101, "r4", { ilvl = 645, crafted = 4 })
	local l658 = S.link(101, "r5", { ilvl = 658, crafted = 5 })
	return H.db({
		chars = {
			[H.OWN] = H.charStore({
				bags = H.dbItems({ { id = 101, count = 2, ilvl = 645, link = aLink } }),
				auctions = H.dbItems({ { id = 101, count = 1, ilvl = 658, link = l658 } }),
			}),
			["Liara-RealmA"] = H.charStore({
				auctions = H.dbItems({ { id = 101, count = 2, ilvl = 645, link = aLink } }),
			}),
		},
	})
end

test("auction_section_below_main_with_gear_rows", function()
	local ns = loadAddon({ noPEW = true, db = auctionDB })
	ns.GetSettings().altAuctions = true
	local tip = H.hover({ id = 101, hyperlink = aLink })
	H.assertSectionInvariant(tip) -- the On auction lead is its own scope
	-- Listings never merge into the owned total (2, not 5); the sub-section carries the
	-- full per-ilvl breakdown, own listings as the "yours" token, alts by name.
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 2 (bags 2)",
		"  645 {Professions-ChatIcon-Quality-Tier4}: 2 (bags 2)",
		"On auction: 3 (yours 1" .. DOT .. "Liara 2)",
		"  658 {Professions-ChatIcon-Quality-Tier5}: 1 (yours 1)",
		"  645 {Professions-ChatIcon-Quality-Tier4}: 2 (Liara 2)",
	})
	assertTrue(tip.lines[4]:find("|cff808080yours 1|r", 1, true) ~= nil,
		"own-listings token at the suffix base color")
	-- The block holds the same item that is under the cursor, so the hover marking
	-- follows it: the 645 row is gold with a white count, the 658 row stays dim, and
	-- the lead itself never marks.
	assertTrue(tip.lines[6]:find("|cffffd100", 1, true) ~= nil, "hovered variant gold in the block")
	assertTrue(tip.lines[6]:find("|cffffffff2|r", 1, true) ~= nil, "its count white")
	assertTrue(tip.lines[5]:find("|cffb3b3b3", 1, true) ~= nil, "other listed ilvl dim")
	assertTrue(tip.lines[4]:find("|cffffd100", 1, true) == nil, "the lead itself is never gold")
end)

test("auction_default_excludes_alts", function()
	loadAddon({ noPEW = true, db = auctionDB })
	local tip = H.hover({ id = 101, hyperlink = aLink })
	H.assertSectionInvariant(tip)
	-- altAuctions defaults off: an alt's listings are the addon's stalest data, so the
	-- default section is the current character only -- absent from lead, rows and
	-- suffix. And with the scope restricted to "you", every suffix would be a constant
	-- "yours N" restating its line, so the suffixes drop wholesale.
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 2 (bags 2)",
		"  645 {Professions-ChatIcon-Quality-Tier4}: 2 (bags 2)",
		"On auction: 1",
		"  658 {Professions-ChatIcon-Quality-Tier5}: 1",
	})
	-- The hovered 645 has no listings: markOnly means no synthetic 0-row, so nothing
	-- in the block is gold.
	for i = 4, 5 do
		assertTrue(tip.lines[i]:find("|cffffd100", 1, true) == nil,
			"no marking without a matching listed row")
	end
end)

test("auction_hovered_row_borrows_track_badge", function()
	local lTrack
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(102, { name = "Dropped Helm", equipLoc = "INVTYPE_HEAD" })
		lTrack = S.link(102, "t", { ilvl = 613 })
		return H.db({ chars = { [H.OWN] = H.charStore({
			bags = H.dbItems({ { id = 102, count = 1, ilvl = 613, link = lTrack,
				track = { name = "Hero", step = 2, max = 6 } } }),
			-- Listings are scanned without an upgrade track: none is readable at the AH.
			auctions = H.dbItems({
				{ id = 102, count = 1, ilvl = 613, link = lTrack },
				{ id = 102, count = 1, ilvl = 600, link = S.link(102, "p", { ilvl = 600 }) },
			}),
		}) } })
	end })
	local tip = H.hover({ id = 102, hyperlink = lTrack, lines = {
		{ leftText = "Upgrade Level: Hero 2/6" },
	} })
	H.assertSectionInvariant(tip)
	-- The listed 613 IS the hovered variant, so its row borrows the hovered tooltip's own
	-- track badge; the other listed item level keeps the trackless form.
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 1 (bags 1)",
		"  613 (H 2/6): 1 (bags 1)",
		"On auction: 2",
		"  613 (H 2/6): 1",
		"  ilvl 600: 1",
	})
	assertTrue(tip.lines[5]:find("|cffffd100", 1, true) ~= nil, "the borrowed-badge row is the hovered one")
	assertTrue(tip.lines[6]:find("|cffffd100", 1, true) == nil, "the other listed row stays unmarked")
end)

test("auction_linkless_gear_row_takes_its_star_from_the_hovered_link", function()
	-- A gear listing scanned with no hyperlink has no link of its own to read a rank
	-- from. Its row matches the hovered item level, so the hovered link supplies the
	-- star -- whatever the item cache could say about the bare item.
	local _, S = loadAddon({ setup = function(S)
		S.defineItem(101, { name = "Forged Chest", equipLoc = "INVTYPE_CHEST" })
	end })
	local lR5 = S.link(101, "r5", { ilvl = 658, crafted = 5 })
	S.fire("AUCTION_HOUSE_SHOW")
	S.ownedAuctions = { { itemKey = { itemID = 101, itemLevel = 658 }, quantity = 1, status = 0 } }
	S.fire("OWNED_AUCTIONS_UPDATED")
	local tip = H.hover({ id = 101, hyperlink = lR5 })
	H.assertSectionInvariant(tip)
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 0",
		"On auction: 1",
		"  658 {Professions-ChatIcon-Quality-Tier5}: 1",
	})
end)

test("auction_zero_renders_no_line", function()
	local ns = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(301, { name = "Acorn" })
		return H.db({
			chars = {
				[H.OWN] = H.charStore({ bags = H.dbItems({ { id = 301, count = 1 } }) }),
				["Liara-RealmA"] = H.charStore({ auctions = H.dbItems({ { id = 301, count = 4 } }) }),
			},
		})
	end })
	-- A zero auction count renders NOTHING -- unlike the owned total, whose zero is the
	-- answer being asked for. Under the default, the alt-only listing counts as zero.
	assertEq(H.plainLines(H.hover({ id = 301 })), { " ", "Total items owned: 1 (bags 1)" })
	ns.GetSettings().altAuctions = true
	assertEq(H.plainLines(H.hover({ id = 301 })), {
		" ",
		"Total items owned: 1 (bags 1)",
		"On auction: 4 (Liara 4)",
	})
end)

test("auction_only_content_keeps_spacer", function()
	local ns = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(301, { name = "Acorn" })
		return H.db({ chars = { [H.OWN] = H.charStore({
			auctions = H.dbItems({ { id = 301, count = 3 } }),
		}) } })
	end })
	ns.GetSettings().hideZero = true
	-- Owned 0 (dropped by hideZero) but listed 3: the section still renders, spacer
	-- included -- the all-hidden early return must count the auction block as content.
	-- (Own-only scope: no suffix.)
	assertEq(H.plainLines(H.hover({ id = 301 })), { " ", "On auction: 3" })
end)

test("auctions_mode_tristate", function()
	local ns, S = loadAddon({ noPEW = true, db = auctionDB })
	ns.GetSettings().auctionsMode = "never"
	assertEq(#H.hover({ id = 101, hyperlink = aLink }).lines, 3) -- main section only
	ns.GetSettings().auctionsMode = "modifier"
	assertEq(#H.hover({ id = 101, hyperlink = aLink }).lines, 3) -- key up: hidden
	S.keys.ALT = true
	local tip = H.hover({ id = 101, hyperlink = aLink })
	assertTrue(H.plainLines(tip)[4]:find("On auction", 1, true) ~= nil,
		"sub-section appears while the key is held")
	H.assertSectionInvariant(tip)
end)

test("auction_alts_follow_altsmode_and_hidden", function()
	local ns, S = loadAddon({ noPEW = true, db = auctionDB })
	local s = ns.GetSettings()
	s.altAuctions = true
	local function line4() return H.plainLines(H.hover({ id = 101, hyperlink = aLink }))[4] end
	-- The alts tri-state still rules the auction scope -- and with alts gated off, the
	-- scope is own-only, so the suffix drops with them.
	s.altsMode = "never"
	assertEq(line4(), "On auction: 1")
	s.altsMode = "modifier" -- the modifier folding carries over, suffix included
	assertEq(line4(), "On auction: 1")
	S.keys.ALT = true
	assertEq(line4(), "On auction: 3 (yours 1" .. DOT .. "Liara 2)")
	S.keys.ALT = false
	-- Hidden is different from gated-off: alts CAN appear (the tri-state passes), the
	-- one alt just doesn't -- so the suffix stays, and "yours 1" alone says "and no
	-- other character has any".
	s.altsMode = "always"
	s.hiddenChars["Liara-RealmA"] = true
	assertEq(line4(), "On auction: 1 (yours 1)")
end)

test("auction_nil_settings_own_only", function()
	-- No settings layer loaded: the sub-section defaults to shown, current character
	-- only -- matching the "always" + unchecked-alts defaults the sanitizer would fill.
	loadAddon({ noPEW = true, without = { ["Settings.lua"] = true }, db = auctionDB })
	local tip = H.hover({ id = 101, hyperlink = aLink })
	H.assertSectionInvariant(tip)
	assertEq(H.plainLines(tip)[4], "On auction: 1")
end)

test("auction_quality_tiers_join_in_section", function()
	local lS, lG
	local ns = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
		S.defineItem(202, { name = "Rousing Fiber", reagent = 2 })
		lS = S.link(201, "s")
		lG = S.link(202, "g")
		return H.db({
			chars = {
				[H.OWN] = H.charStore({ auctions = H.dbItems({ { id = 201, count = 3, link = lS } }) }),
				["Liara-RealmA"] = H.charStore({
					auctions = H.dbItems({ { id = 202, count = 5, link = lG } }),
				}),
			},
		})
	end })
	ns.GetSettings().altAuctions = true
	local tip = H.hover({ id = 201, hyperlink = lS })
	H.assertSectionInvariant(tip)
	-- The name-sibling tier join works inside the auction scope: one row per tier, best
	-- first, the lead equal to their sum -- while the owned total stays honestly zero.
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 0",
		"On auction: 8 (yours 3" .. DOT .. "Liara 5)",
		"  {Professions-ChatIcon-Quality-12-Tier2}: 5 (Liara 5)",
		"  {Professions-ChatIcon-Quality-12-Tier1}: 3 (yours 3)",
	})
	-- The hovered silver tier's row marks gold; the other tier stays dim.
	assertTrue(tip.lines[5]:find("|cffffd100", 1, true) ~= nil, "hovered tier marked")
	assertTrue(tip.lines[4]:find("|cffb3b3b3", 1, true) ~= nil, "other tier dim")
	-- Hovering the gold tier with the scope own-only (silver listed only): markOnly --
	-- no synthetic 0-row for the unlisted hovered tier, so nothing marks; no suffix.
	ns.GetSettings().altAuctions = false
	local tip2 = H.hover({ id = 202, hyperlink = lG })
	assertEq(H.plainLines(tip2), {
		" ",
		"Total items owned: 0",
		"On auction: 3",
		"  {Professions-ChatIcon-Quality-12-Tier1}: 3",
	})
	for _, raw in ipairs(tip2.lines) do
		assertTrue(raw:find("|cffffd100", 1, true) == nil,
			"no synthetic marked row for the unlisted hovered tier")
	end
end)

test("auction_linkless_tiers_join_in_section", function()
	-- Listed stacks stored with no link at all (the game supplies none for them): each
	-- tier still resolves, from the item itself, so hovering either tier shows both.
	local lS, lG
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
		S.defineItem(202, { name = "Rousing Fiber", reagent = 2 })
		lS, lG = S.link(201, "s"), S.link(202, "g")
		return H.db({ chars = { [H.OWN] = H.charStore({ auctions = H.dbItems({
			{ id = 201, count = 3 }, { id = 202, count = 5 },
		}) }) } })
	end })
	for _, link in ipairs({ lS, lG }) do
		local tip = H.hover({ id = link == lS and 201 or 202, hyperlink = link })
		H.assertSectionInvariant(tip)
		assertEq(H.plainLines(tip), {
			" ",
			"Total items owned: 0",
			"On auction: 8",
			"  {Professions-ChatIcon-Quality-12-Tier2}: 5",
			"  {Professions-ChatIcon-Quality-12-Tier1}: 3",
		})
	end
end)

test("auction_listed_stack_in_its_key_item_level_group_joins_the_other_tier", function()
	-- The gold tier scanned the way a live client lists a stack: no link, and the count
	-- kept under the item level its key carries. That level never shows: hovering either
	-- tier gives the listing one tier row, and it is gone once its time is up.
	local _, S = loadAddon({ setup = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1, ilvl = 23 })
		S.defineItem(202, { name = "Rousing Fiber", reagent = 2, ilvl = 23 })
	end })
	S.fire("AUCTION_HOUSE_SHOW")
	S.ownedAuctions = { {
		itemKey = { itemLevel = 23, itemSuffix = 0, itemID = 202, battlePetSpeciesID = 0 },
		timeLeftSeconds = 86294, quantity = 10, status = 0, auctionID = 1,
	} }
	S.fire("OWNED_AUCTIONS_UPDATED")
	local function lines(id)
		local tip = H.hover({ id = id, hyperlink = S.qualityLink(id, "h", id - 200) })
		H.assertSectionInvariant(tip)
		return H.plainLines(tip)
	end
	for _, id in ipairs({ 201, 202 }) do
		assertEq(lines(id), {
			" ",
			"Total items owned: 0",
			"On auction: 10",
			"  {Professions-ChatIcon-Quality-12-Tier2}: 10",
		})
	end
	S.advance(86294)
	for _, id in ipairs({ 201, 202 }) do
		assertEq(lines(id), { " ", "Total items owned: 0" })
	end
end)

-- Listings with end times (the clock starts at 1000): own Forged Chest 1@658 ending at
-- 1500 and 1@645 ending at 3000, alt Liara 2@645 ending at 2000; own bags hold 2@645.
local endLink
local function endingAuctionDB(S)
	S.defineItem(101, { name = "Forged Chest", equipLoc = "INVTYPE_CHEST" })
	local l658 = S.link(101, "r5", { ilvl = 658, crafted = 5 })
	local l645 = S.link(101, "r4", { ilvl = 645, crafted = 4 })
	endLink = l645
	return H.db({ chars = {
		[H.OWN] = H.charStore({
			bags = H.dbItems({ { id = 101, count = 2, ilvl = 645, link = l645 } }),
			auctions = H.dbItems({
				{ id = 101, count = 1, ilvl = 658, link = l658, endsAt = 1500 },
				{ id = 101, count = 1, ilvl = 645, link = l645, endsAt = 3000 },
			}),
		}),
		["Liara-RealmA"] = H.charStore({
			auctions = H.dbItems({ { id = 101, count = 2, ilvl = 645, link = l645, endsAt = 2000 } }),
		}),
	} })
end

local function onAuctionCount(tip)
	for _, line in ipairs(H.plainLines(tip)) do
		local n = line:match("^On auction: (%d+)")
		if n then return tonumber(n) end
	end
	return nil
end

test("auction_section_holds_invariants_while_listings_run_out", function()
	-- A listing leaves the block at its end time. At every instant on the way the lead
	-- equals its rows and every suffix sums, with alts' listings in or out; the owned
	-- total is never touched; and once nothing is left the block is gone.
	local ns, S = loadAddon({ noPEW = true, db = endingAuctionDB })
	local s = ns.GetSettings()
	-- { time, On auction with alts, On auction without }
	for _, c in ipairs({ { 1000, 4, 2 }, { 1499, 4, 2 }, { 1500, 3, 1 }, { 2000, 1, 1 },
		{ 2999, 1, 1 }, { 3000, nil, nil } }) do
		S.setTime(c[1])
		for _, alts in ipairs({ true, false }) do
			s.altAuctions = alts
			local tip = H.hover({ id = 101, hyperlink = endLink })
			assertEq(H.assertSectionInvariant(tip), 2, "the owned total at " .. c[1])
			assertEq(onAuctionCount(tip), alts and c[2] or c[3],
				"On auction at " .. c[1] .. (alts and " with alts" or " own only"))
		end
	end
	-- Between two ends, word for word: the 658 listing is gone, the rest stands.
	S.setTime(1500)
	s.altAuctions = true
	assertEq(H.plainLines(H.hover({ id = 101, hyperlink = endLink })), {
		" ",
		"Total items owned: 2 (bags 2)",
		"  645 {Professions-ChatIcon-Quality-Tier4}: 2 (bags 2)",
		"On auction: 3 (yours 1" .. DOT .. "Liara 2)",
		"  645 {Professions-ChatIcon-Quality-Tier4}: 3 (yours 1" .. DOT .. "Liara 2)",
	})
	-- A hidden alt stays out, running listings or not.
	s.hiddenChars = { ["Liara-RealmA"] = true }
	assertEq(onAuctionCount(H.hover({ id = 101, hyperlink = endLink })), 1)
end)

test("auction_ended_tier_row_leaves_without_a_synthetic_row", function()
	local lS
	local ns, S = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(201, { name = "Rousing Fiber", reagent = 1 })
		S.defineItem(202, { name = "Rousing Fiber", reagent = 2 })
		lS = S.link(201, "s")
		return H.db({ chars = { [H.OWN] = H.charStore({ auctions = H.dbItems({
			{ id = 201, count = 3, link = lS, endsAt = 1500 },
			{ id = 202, count = 5, link = S.link(202, "g"), endsAt = 3000 },
		}) }) } })
	end })
	local function lines()
		local tip = H.hover({ id = 201, hyperlink = lS })
		if #tip.lines > 0 then H.assertSectionInvariant(tip) end
		return H.plainLines(tip)
	end
	assertEq(lines(), {
		" ",
		"Total items owned: 0",
		"On auction: 8",
		"  {Professions-ChatIcon-Quality-12-Tier2}: 5",
		"  {Professions-ChatIcon-Quality-12-Tier1}: 3",
	})
	-- The hovered silver tier's listing ran out: its row is gone, not left at zero.
	S.setTime(1500)
	assertEq(lines(), {
		" ",
		"Total items owned: 0",
		"On auction: 5",
		"  {Professions-ChatIcon-Quality-12-Tier2}: 5",
	})
	-- Everything ran out: the block is gone, and with hide-at-zero nothing is left at
	-- all, not even the spacer.
	S.setTime(3000)
	assertEq(lines(), { " ", "Total items owned: 0" })
	ns.GetSettings().hideZero = true
	assertEq(lines(), {})
end)

test("auction_order_with_recipe_product", function()
	loadAddon({ noPEW = true, db = function(S)
		local db = recipeDB(S)
		-- the hovered recipe itself is also listed (a BoE world-drop being sold)
		db.chars[H.OWN].auctions = H.snap(H.dbItems({ { id = 310, count = 2 } }))
		return db
	end })
	local tip = H.hover({ id = 310, hyperlink = rLink })
	H.assertSectionInvariant(tip) -- three independent lead scopes
	local plain = H.plainLines(tip)
	-- The hovered item's two scopes stay adjacent; the product block follows. The
	-- auction scope is own-only under the default, so its lead carries no suffix.
	assertEq(plain[2], "Total items owned: 1 (bags 1)")
	assertEq(plain[3], "On auction: 2")
	assertEq(plain[4], "Crafted items: 12 (bags 4" .. DOT .. "Liara 8)")
end)

test("auctions_mode_modifier_matters", function()
	local ns, S = loadAddon({ noPEW = true, db = auctionDB })
	S.watched.GameTooltip.shown = true
	ns.GetSettings().auctionsMode = "modifier"
	S.pressModifier("LALT", true)
	assertEq(S.watched.GameTooltip.refreshCount, 1)
	ns.GetSettings().auctionsMode = "always"
	S.pressModifier("LALT", false)
	assertEq(S.watched.GameTooltip.refreshCount, 1) -- nothing varies: no rebuild
end)

-- ---------------------------------------------------------------- suffix & settings

test("suffix_fixed_order_and_bags_brightness", function()
	loadAddon({ noPEW = true, db = suffixDB })
	local tip = H.hover({ id = 301 })
	local count, tokens = H.parseLine(tip.lines[2])
	assertEq(count, 18)
	assertEq(tokens, { "bags 1", "bank 2", "warband 3", "equipped 4", "mail 2", "Liara 5", "Bram 1" })
	-- the whole bags token sits one step brighter; the rest at the suffix base
	assertTrue(tip.lines[2]:find("|cffa6a6a6bags 1|r", 1, true) ~= nil, "bags token brighter")
	assertTrue(tip.lines[2]:find("|cff808080bank 2|r", 1, true) ~= nil, "bank at suffix base")
	assertTrue(tip.lines[2]:find("|cff808080equipped 4|r", 1, true) ~= nil, "equipped at suffix base")
	assertTrue(tip.lines[2]:find("|cff808080mail 2|r", 1, true) ~= nil, "mail at suffix base")
end)

test("gear_row_equipped_suffix_token", function()
	-- The data layer's equipped emission is proven elsewhere; this locks the RENDERED
	-- breakdown row carrying an "equipped N" token (previously only the total line's
	-- suffix was asserted at row level).
	local l620
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(103, { name = "Worn Blade", equipLoc = "INVTYPE_WEAPON" })
		l620 = S.link(103, "worn", { ilvl = 620 })
		return H.db({ chars = { [H.OWN] = H.charStore({
			bags = H.dbItems({
				{ id = 103, count = 1, ilvl = 635, link = S.link(103, "spare", { ilvl = 635 }) },
			}),
			equipped = H.dbItems({ { id = 103, count = 1, ilvl = 620, link = l620 } }),
		}) } })
	end })
	local tip = H.hover({ id = 103, hyperlink = l620 })
	H.assertSectionInvariant(tip)
	local plain = H.plainLines(tip)
	assertEq(plain[3], "  ilvl 635: 1 (bags 1)")
	assertEq(plain[4], "  ilvl 620: 1 (equipped 1)")
	assertTrue(tip.lines[4]:find("|cff808080equipped 1|r", 1, true) ~= nil,
		"row-level equipped token at the suffix base color")
end)

test("bank_merge_requires_both_tokens", function()
	local ns = loadAddon({ noPEW = true, db = suffixDB })
	ns.GetSettings().bankMerge = "merged"
	local count, tokens = H.parseLine(H.hover({ id = 301 }).lines[2])
	assertEq(count, 18)
	assertEq(tokens, { "bags 1", "banks 5", "equipped 4", "mail 2", "Liara 5", "Bram 1" })
	ns.GetSettings().bankMode = "never" -- a lone warband token never merges
	count, tokens = H.parseLine(H.hover({ id = 301 }).lines[2])
	assertEq(count, 16)
	assertEq(tokens, { "bags 1", "warband 3", "equipped 4", "mail 2", "Liara 5", "Bram 1" })
end)

test("bank_merge_modifier_gated", function()
	local ns, S = loadAddon({ noPEW = true, db = suffixDB })
	ns.GetSettings().bankMerge = "modifier" -- merged UNLESS the key is held
	local _, tokens = H.parseLine(H.hover({ id = 301 }).lines[2])
	assertEq(tokens[2], "banks 5")
	S.keys.ALT = true
	_, tokens = H.parseLine(H.hover({ id = 301 }).lines[2])
	assertEq(tokens[2], "bank 2")
end)

test("alts_topn_tail_collapse", function()
	loadAddon({ noPEW = true, db = altsDB })
	local tip = H.hover({ id = 301 })
	H.assertSuffixSums(tip.lines[2])
	local _, tokens = H.parseLine(tip.lines[2])
	-- top 2 by count named; the 2-alt tail collapses, its count keeping the sum exact
	assertEq(tokens, { "bags 1", "Alva 5", "Bea 3", "+2 alts 3" })
end)

test("alts_tail_of_one_named_not_collapsed", function()
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(301, { name = "Acorn" })
		local function one(n)
			return H.charStore({ bags = H.dbItems({ { id = 301, count = n } }) })
		end
		return H.db({ chars = {
			[H.OWN] = one(1), ["Alva-R"] = one(5), ["Bea-R"] = one(3), ["Cal-R"] = one(2),
		} })
	end })
	-- "+1 alts 2" saves nothing over the name and says less: everyone is named.
	local _, tokens = H.parseLine(H.hover({ id = 301 }).lines[2])
	assertEq(tokens, { "bags 1", "Alva 5", "Bea 3", "Cal 2" })
end)

test("alts_detail_modes_and_expand_key", function()
	local ns, S = loadAddon({ noPEW = true, db = altsDB })
	ns.GetSettings().altsDetail = "total"
	local _, tokens = H.parseLine(H.hover({ id = 301 }).lines[2])
	assertEq(tokens, { "bags 1", "alts 11" })
	ns.GetSettings().altsDetail = "all"
	_, tokens = H.parseLine(H.hover({ id = 301 }).lines[2])
	assertEq(tokens, { "bags 1", "Alva 5", "Bea 3", "Cal 2", "Dee 1" })
	-- the expand checkbox promotes any detail mode to "all" while the key is down
	ns.GetSettings().altsDetail = "topn"
	ns.GetSettings().altsExpandKey = true
	S.keys.ALT = true
	_, tokens = H.parseLine(H.hover({ id = 301 }).lines[2])
	assertEq(tokens, { "bags 1", "Alva 5", "Bea 3", "Cal 2", "Dee 1" })
	S.keys.ALT = false
	_, tokens = H.parseLine(H.hover({ id = 301 }).lines[2])
	assertEq(tokens, { "bags 1", "Alva 5", "Bea 3", "+2 alts 3" })
end)

test("source_modes_matrix_holds_invariants", function()
	local ns, S = loadAddon({ noPEW = true, db = suffixDB })
	local cases = {
		{ key = "bankMode", tokens = { "bank " }, n = 2 },
		{ key = "warbandMode", tokens = { "warband " }, n = 3 },
		{ key = "equippedMode", tokens = { "equipped " }, n = 4 },
		{ key = "mailMode", tokens = { "mail " }, n = 2 },
		{ key = "altsMode", tokens = { "Liara ", "Bram " }, n = 6 },
	}
	local function hoverTotal()
		local tip = H.hover({ id = 301 })
		return H.assertSectionInvariant(tip), H.strip(tip.lines[2])
	end
	for _, c in ipairs(cases) do
		local s = ns.GetSettings()
		s[c.key] = "never"
		local total, line = hoverTotal()
		-- A gated-off source vanishes from the total AND the suffix alike -- the section
		-- invariant (checked inside hoverTotal) guarantees the two agree.
		assertEq(total, 18 - c.n, c.key .. " never")
		for _, tok in ipairs(c.tokens) do
			assertTrue(line:find(tok, 1, true) == nil, tok .. "token absent under " .. c.key)
		end
		s[c.key] = "modifier"
		S.keys.ALT = false
		assertEq(hoverTotal(), 18 - c.n, c.key .. " gated, key up")
		S.keys.ALT = true
		assertEq(hoverTotal(), 18, c.key .. " gated, key down")
		S.keys.ALT = false
		s[c.key] = "always"
	end
end)

test("mail_total_includes_snapshot_and_pending", function()
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(301, { name = "Acorn" })
		return H.db({ chars = { [H.OWN] = H.charStore({
			bags = H.dbItems({ { id = 301, count = 1 } }),
			mail = H.dbItems({ { id = 301, count = 2 } }),
			mailPending = {
				H.pending(900, { { id = 301, count = 4 } }),
				H.pending(950, { { id = 301, count = 5 } }),
			},
		}) } })
	end })
	local tip = H.hover({ id = 301 })
	H.assertSectionInvariant(tip)
	-- Mailbox contents are unconditionally owned: unlike listings, they join the grand
	-- total -- and the inbox snapshot plus EVERY fresh in-transit credit batch (send
	-- credits stack with AH purchase credits) sum into ONE mail token.
	assertEq(H.plainLines(tip)[2], "Total items owned: 12 (bags 1" .. DOT .. "mail 11)")
end)

test("alt_mail_ungated_by_own_mail_mode", function()
	local ns = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(301, { name = "Acorn" })
		return H.db({ chars = {
			[H.OWN] = H.charStore({ bags = H.dbItems({ { id = 301, count = 1 } }) }),
			["Liara-RealmA"] = H.charStore({
				mail = H.dbItems({ { id = 301, count = 4 } }),
				mailPending = { H.pending(900, { { id = 301, count = 2 } }) },
			}),
		} })
	end })
	local function line2() return H.plainLines(H.hover({ id = 301 }))[2] end
	assertEq(line2(), "Total items owned: 7 (bags 1" .. DOT .. "Liara 6)")
	-- The Mail tri-state gates the OWN mailbox only: an alt's mail (snapshot and
	-- in-transit credits alike) is ordinary inventory inside its per-alt number.
	ns.GetSettings().mailMode = "never"
	assertEq(line2(), "Total items owned: 7 (bags 1" .. DOT .. "Liara 6)")
	-- The alt gates still rule it out wholesale.
	ns.GetSettings().altsMode = "never"
	assertEq(line2(), "Total items owned: 1 (bags 1)")
	ns.GetSettings().altsMode = "always"
	ns.GetSettings().hiddenChars["Liara-RealmA"] = true
	assertEq(line2(), "Total items owned: 1 (bags 1)")
end)

test("mail_absent_from_auction_section", function()
	local ns = loadAddon({ noPEW = true, db = function(S)
		S.defineItem(301, { name = "Acorn" })
		return H.db({ chars = {
			[H.OWN] = H.charStore({
				mail = H.dbItems({ { id = 301, count = 2 } }),
				mailPending = { H.pending(900, { { id = 301, count = 5 } }) },
				auctions = H.dbItems({ { id = 301, count = 3 } }),
			}),
			["Liara-RealmA"] = H.charStore({ mail = H.dbItems({ { id = 301, count = 4 } }) }),
		} })
	end })
	ns.GetSettings().altAuctions = true
	local tip = H.hover({ id = 301 })
	H.assertSectionInvariant(tip)
	-- Mail is owned (in the total); listings are not (their own scope below). Neither
	-- number bleeds into the other, and no mail count -- inbox snapshot or in-transit
	-- credit -- can appear in the auction block.
	assertEq(H.plainLines(tip), {
		" ",
		"Total items owned: 11 (mail 7" .. DOT .. "Liara 4)",
		"On auction: 3 (yours 3)",
	})
end)

test("ah_credit_renders_in_mail_token", function()
	-- An AH purchase credit is presentation-wise indistinguishable from a send credit:
	-- it sums into the own `mail` token, joins the grand total, follows the Mail
	-- tri-state, and never surfaces as an "On auction" section.
	local ns, S = loadAddon({ setup = function(S)
		S.defineItem(301, { name = "Acorn" })
	end })
	S.fire("AUCTION_HOUSE_SHOW")
	_G.C_AuctionHouse.ConfirmCommoditiesPurchase(301, 30)
	S.fire("COMMODITY_PURCHASE_SUCCEEDED") -- the signal that actually fires on 12.1
	S.fire("AUCTION_HOUSE_CLOSED")
	local function line2() return H.plainLines(H.hover({ id = 301 }))[2] end
	assertEq(line2(), "Total items owned: 30 (mail 30)")
	ns.GetSettings().mailMode = "never"
	assertEq(line2(), "Total items owned: 0")
	ns.GetSettings().mailMode = "always"
	local tip = H.hover({ id = 301 })
	H.assertSectionInvariant(tip)
	for _, line in ipairs(H.plainLines(tip)) do
		assertTrue(line:find("On auction", 1, true) == nil, "no auction section for a mail credit")
	end
end)

test("mail_mode_modifier_matters", function()
	local ns, S = loadAddon({ noPEW = true, db = suffixDB })
	S.watched.GameTooltip.shown = true
	ns.GetSettings().mailMode = "modifier"
	S.pressModifier("LALT", true)
	assertEq(S.watched.GameTooltip.refreshCount, 1)
	ns.GetSettings().mailMode = "always"
	S.pressModifier("LALT", false)
	assertEq(S.watched.GameTooltip.refreshCount, 1) -- nothing varies: no rebuild
end)

test("suffix_and_rows_modifier_gated", function()
	local ns, S = loadAddon({ noPEW = true, db = qualityDB })
	ns.GetSettings().suffixMode = "modifier"
	local tip = H.hover({ id = 201, hyperlink = qLink })
	for _, raw in ipairs(tip.lines) do
		assertTrue(H.strip(raw):find("%(") == nil, "no suffix anywhere while the key is up")
	end
	S.keys.ALT = true
	tip = H.hover({ id = 201, hyperlink = qLink })
	assertTrue(H.strip(tip.lines[2]):find("%(") ~= nil, "suffix appears while held")
	S.keys.ALT = false
	ns.GetSettings().suffixMode = "always"
	ns.GetSettings().rowsMode = "modifier"
	tip = H.hover({ id = 201, hyperlink = qLink })
	assertEq(#tip.lines, 2) -- spacer + total only
	S.keys.ALT = true
	tip = H.hover({ id = 201, hyperlink = qLink })
	assertEq(#tip.lines, 4, "breakdown rows appear while held")
end)

test("modifier_setting_names_the_key_that_is_read", function()
	-- Alt, Ctrl or Shift: only the key the setting names opens a "while held" source.
	local ns, S = loadAddon({ noPEW = true, db = suffixDB })
	local s = ns.GetSettings()
	s.bankMode = "modifier" -- the bank holds 2 of the world's 18
	for _, mod in ipairs({ "ALT", "CTRL", "SHIFT" }) do
		s.modifier = mod
		for _, key in ipairs({ "ALT", "CTRL", "SHIFT" }) do
			S.keys.ALT, S.keys.CTRL, S.keys.SHIFT = false, false, false
			S.keys[key] = true
			local total = H.assertSectionInvariant(H.hover({ id = 301 }))
			assertEq(total, key == mod and 18 or 16, mod .. " chosen, " .. key .. " held")
		end
	end
end)

test("nil_settings_renders_full_default_display", function()
	-- Core.lua tolerates a missing settings layer (guarded InitSettings call); the
	-- tooltip layer must then behave as "no filter, full display, default shape".
	loadAddon({ noPEW = true, without = { ["Settings.lua"] = true }, db = suffixDB })
	local tip = H.hover({ id = 301 })
	local count, tokens = H.parseLine(tip.lines[2])
	assertEq(count, 18)
	assertEq(#tokens, 7) -- suffix on, every source visible, top-2 default in force
	H.assertSectionInvariant(tip)
end)

-- ---------------------------------------------------------------- refresh watcher

test("watcher_refreshes_visible_watched_frames", function()
	local ns, S = loadAddon({ noPEW = true, db = plainDB })
	ns.GetSettings().bankMode = "modifier" -- some setting varies with the key
	S.watched.GameTooltip.shown = true
	S.watched.ShoppingTooltip1.shown = true
	S.watched.ShoppingTooltip1.RefreshData = nil -- a frame without the mixin is left alone
	S.pressModifier("LALT", true)
	assertEq(S.watched.GameTooltip.refreshCount, 1)
	assertEq(S.watched.ItemRefTooltip.refreshCount, 0) -- hidden: skipped
	S.pressModifier("RALT", false) -- either Alt key maps to the ALT modifier
	assertEq(S.watched.GameTooltip.refreshCount, 2)
end)

test("watcher_guards_skip_pointless_rebuilds", function()
	local ns, S = loadAddon({ noPEW = true, db = plainDB })
	local s = ns.GetSettings()
	S.watched.GameTooltip.shown = true
	-- everything "always": a key flip cannot change the section
	S.pressModifier("LALT", true)
	S.pressModifier("LALT", false)
	assertEq(S.watched.GameTooltip.refreshCount, 0)
	-- a key that doesn't map to the configured modifier
	s.bankMode = "modifier"
	S.pressModifier("LSHIFT", true)
	S.pressModifier("LSHIFT", false)
	assertEq(S.watched.GameTooltip.refreshCount, 0)
	-- altsExpandKey only matters while the detail mode isn't already "all"
	s.bankMode = "always"
	s.altsExpandKey = true
	s.altsDetail = "all"
	S.pressModifier("LALT", true)
	assertEq(S.watched.GameTooltip.refreshCount, 0)
	s.altsDetail = "topn"
	S.pressModifier("LALT", false)
	assertEq(S.watched.GameTooltip.refreshCount, 1)
end)
