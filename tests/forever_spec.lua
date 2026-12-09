-- tests/forever_spec.lua -- WoW: Forever, the second game the same files run in.
--
-- Every other spec boots a Retail world. These boot one through stubs.forever() and pin
-- what differs there (DESIGN.md "Game versions"): how a character is keyed and named,
-- which alts count, the keyring, the account bank and its hidden options, and the gear
-- breakdown's lone row -- each next to the Retail behavior it must leave untouched.
local T = ...
local test, assertTrue, assertEq = T.test, T.assertTrue, T.assertEq
local loadAddon, H = T.loadAddon, T.H

local DOT = " \194\183 "
local DASH = " \226\128\148 "
local OWN = H.FOREVER_OWN

-- Enum.GameRule values of the three ruleset rules, as the stub world defines them.
local PVP, RP, HARDCORE = 213, 214, 10

-- loadAddon in a Forever world; opts.setup still runs, after the switch.
local function forever(opts)
	local o = {}
	for k, v in pairs(opts or {}) do o[k] = v end
	local setup = o.setup
	o.setup = function(S)
		S.forever()
		if setup then setup(S) end
	end
	return loadAddon(o)
end

-- H.db carrying the Forever stamp (unstamped data is Retail's and would be rebuilt).
local function fdb(t)
	t.game = "forever"
	return H.db(t)
end

-- Shows every panel frame (the Characters page builds its rows on show).
local function showPanels(S)
	local frames = {}
	for i, f in ipairs(S.frames) do frames[i] = f end -- handlers create more frames
	for _, f in ipairs(frames) do
		if f.scripts.OnShow then f.scripts.OnShow(f) end
	end
end

-- One /eic message; returns the lines it printed, colors and link scaffolding stripped.
local function slash(S, msg)
	local from = #S.chatLines
	_G.SlashCmdList.EXACTITEMCOUNT(msg)
	local out = {}
	for i = from + 1, #S.chatLines do
		H.assertFindLine(S.chatLines[i])
		out[#out + 1] = H.stripChat(S.chatLines[i])
	end
	return out
end

-- ---------------------------------------------------------------- which game

test("forever_detection_follows_project_id", function()
	-- No project ID at all (every other spec's world) reads as Retail...
	local ns = loadAddon({ noPEW = true })
	assertEq(ns.SHARED_BANK, "warband")
	assertEq(ns.ITEM_LEVEL_VARIANTS, true)
	-- ...and so does Retail's own ID, with or without Forever's constant defined.
	ns = loadAddon({ noPEW = true, setup = function() _G.WOW_PROJECT_ID = 1 end })
	assertEq(ns.SHARED_BANK, "warband")
	ns = loadAddon({ noPEW = true, setup = function()
		_G.WOW_PROJECT_ID, _G.WOW_PROJECT_CAMELOT = 1, 18
	end })
	assertEq(ns.SHARED_BANK, "warband")
	assertEq(ns.ITEM_LEVEL_VARIANTS, true)

	ns = forever({ noPEW = true })
	assertEq(ns.SHARED_BANK, "account")
	assertEq(ns.ITEM_LEVEL_VARIANTS, false)
	-- The constant renamed away: the numeric fallback still recognizes the game.
	ns = forever({ noPEW = true, setup = function() _G.WOW_PROJECT_CAMELOT = nil end })
	assertEq(ns.SHARED_BANK, "account")

	-- A Forever world never leaks into the next one.
	ns = loadAddon({ noPEW = true })
	assertEq(ns.SHARED_BANK, "warband")
end)

-- ---------------------------------------------------------------- character keys

test("forever_key_is_full_name_without_realm", function()
	local ns = forever({ setup = function(S)
		S.defineItem(301, { name = "Acorn" })
		S.setContainer(0, { { id = 301, count = 2 } })
	end })
	assertEq(ns.GetCharKey(), "Tester Surname")
	local db = _G.ExactItemCountDB
	assertEq(db.game, "forever")
	assertEq(db.chars[OWN].bags.items[301].total, 2)
	-- The realm functions return "" there; nothing may be keyed "Tester-".
	for key in pairs(db.chars) do assertEq(key, OWN) end
end)

test("forever_key_waits_for_surname_then_falls_back", function()
	-- Before PLAYER_ENTERING_WORLD a missing surname means "not known yet": no key, and
	-- the scans bail instead of filing the character under its first name.
	local ns, S = forever({ noPEW = true, setup = function(S)
		S.surname = nil
		S.defineItem(301, { name = "Acorn" })
		S.setContainer(0, { { id = 301, count = 2 } })
	end })
	assertEq(ns.GetCharKey(), nil)
	S.fire("BAG_UPDATE_DELAYED")
	assertEq(next(_G.ExactItemCountDB.chars), nil)
	S.surname = "Dawn"
	assertEq(ns.GetCharKey(), "Tester Dawn")

	-- An empty surname waits the same way; from PLAYER_ENTERING_WORLD on, a character
	-- that still reports none is keyed by its first name rather than never scanned.
	local ns2, S2 = forever({ noPEW = true, setup = function(S3)
		S3.surname = ""
		S3.defineItem(301, { name = "Acorn" })
		S3.setContainer(0, { { id = 301, count = 2 } })
	end })
	assertEq(ns2.GetCharKey(), nil)
	S2.fire("PLAYER_ENTERING_WORLD")
	assertEq(ns2.GetCharKey(), "Tester")
	assertEq(_G.ExactItemCountDB.chars["Tester"].bags.items[301].total, 2)
end)

test("retail_key_ignores_a_second_name_return", function()
	local ns = loadAddon({ setup = function(S) S.surname = "Extra" end })
	assertEq(ns.GetCharKey(), H.OWN)
	assertTrue(_G.ExactItemCountDB.chars[H.OWN] ~= nil)
end)

-- ---------------------------------------------------------------- alt names

-- Acorn: own bags 1, Liara Dawn bags 2, Liara Dusk bank 3, Bram Stone bags 4 = 10.
local function altsDB(S)
	S.defineItem(301, { name = "Acorn" })
	return fdb({ chars = {
		[OWN] = H.charStore({ bags = H.dbItems({ { id = 301, count = 1, link = S.link(301, "a") } }) }),
		["Liara Dawn"] = H.charStore({ bags = H.dbItems({ { id = 301, count = 2 } }) }),
		["Liara Dusk"] = H.charStore({ bank = H.dbItems({ { id = 301, count = 3 } }) }),
		["Bram Stone"] = H.charStore({ bags = H.dbItems({ { id = 301, count = 4 } }) }),
	} })
end

test("forever_same_first_name_alts_merge_in_display_only", function()
	local ns = forever({ noPEW = true, db = altsDB })
	local agg = ns.Get(301)
	assertEq(agg.total, 10)
	assertEq(agg.sources, { bags = 1, alts = { Liara = 5, Bram = 4 } })
	-- The keys keep the surname, so one of the two can still be hidden on its own.
	agg = ns.Get(301, { bags = true, alts = true, hiddenChars = { ["Liara Dawn"] = true } })
	assertEq(agg.total, 8)
	assertEq(agg.sources, { bags = 1, alts = { Liara = 3, Bram = 4 } })
	assertEq(H.sumSources(agg.sources), agg.total)
end)

test("forever_suffix_and_find_name_alts_by_first_name", function()
	local _, S = forever({ noPEW = true, db = altsDB })
	local tip = H.hover({ id = 301 })
	assertEq(H.plainLines(tip),
		{ " ", "Total items owned: 10 (bags 1" .. DOT .. "Liara 5" .. DOT .. "Bram 4)" })
	H.assertSectionInvariant(tip)
	assertEq(slash(S, "find acorn")[2], "  [Acorn]: 10 (bags 1" .. DOT .. "Liara 5" .. DOT .. "Bram 4)")
end)

-- ---------------------------------------------------------------- mail recipients

-- Mails five Acorns to `recipient`; returns how many were credited to Liara Dawn.
local function sendTo(recipient)
	local _, S = forever({ db = function(S)
		S.defineItem(301, { name = "Acorn" })
		return fdb({ chars = { ["Liara Dawn"] = H.charStore({}), ["Liara Dusk"] = H.charStore({}) } })
	end })
	S.fire("MAIL_SHOW")
	S.setSendSlot(1, { id = 301, count = 5 })
	S.fire("MAIL_SEND_INFO_UPDATE")
	_G.SendMail(recipient, "goods", "")
	S.fire("MAIL_SEND_SUCCESS")
	local chars = _G.ExactItemCountDB.chars
	assertEq(chars["Liara Dusk"].mailPending, nil, "never credited to the same-first-name alt")
	local pending = chars["Liara Dawn"].mailPending
	return pending and pending[1].items[301].total or 0
end

test("forever_send_credit_resolves_both_written_forms", function()
	-- The full name, written with the space the keys use or the hyphen the game also
	-- writes, in any letter case, padded or not.
	for _, who in ipairs({ "Liara Dawn", "Liara-Dawn", "liara dawn", "LIARA-DAWN", " Liara Dawn " }) do
		assertEq(sendTo(who), 5, "recipient " .. who)
	end
	-- A first name alone is not a character (two alts share it here; a stranger could
	-- too), and neither is a surname or a name with a realm-like tail.
	for _, who in ipairs({ "Liara", "Dawn", "Liara-Dawn-Realm", "Liara Dawnx" }) do
		assertEq(sendTo(who), 0, "recipient " .. who)
	end
end)

test("forever_cod_from_own_alt_counts_in_either_form", function()
	local _, S = forever({ db = function(S)
		S.defineItem(301, { name = "Acorn" })
		return fdb({ chars = { ["Liara Dawn"] = H.charStore({}) } })
	end })
	S.fire("MAIL_SHOW")
	S.setInbox({
		{ sender = "Liara-Dawn", cod = 100, attachments = { { id = 301, count = 1 } } },
		{ sender = "Liara Dawn", cod = 100, attachments = { { id = 301, count = 2 } } },
		-- A stranger who shares the alt's first name: not yours until paid for.
		{ sender = "Liara", cod = 100, attachments = { { id = 301, count = 4 } } },
	})
	S.fire("MAIL_INBOX_UPDATE")
	assertEq(_G.ExactItemCountDB.chars[OWN].mail.items[301].total, 3)
end)

-- ---------------------------------------------------------------- saved-data stamp

test("other_game_data_is_rebuilt_settings_kept", function()
	-- What a build older than the stamp wrote on Forever: unstamped, the character filed
	-- as "Name-" (the empty realm). Kept, it would count as a phantom alt of itself.
	local old = {
		version = 1,
		chars = { ["Tester-"] = H.charStore({ bags = H.dbItems({ { id = 301, count = 2 } }) }) },
		settings = { hideZero = true, hiddenChars = { ["Tester-"] = true } },
	}
	local ns = forever({ db = old })
	local db = _G.ExactItemCountDB
	assertTrue(db ~= old, "rebuilt into a fresh table")
	assertEq(db.version, 1)
	assertEq(db.game, "forever")
	assertEq(db.chars["Tester-"], nil)
	assertTrue(db.chars[OWN] ~= nil, "the login scan files the character under its real key")
	assertTrue(db.settings == old.settings, "settings carried over by reference")
	assertEq(ns.GetSettings().hideZero, true)
	assertEq(ns.GetSettings().hiddenChars, {}) -- the flag of a dropped character is pruned

	-- Stamped data is read as is on the next Forever load...
	forever({ db = db, noPEW = true })
	assertTrue(_G.ExactItemCountDB == db, "this game's own data is kept")

	-- ...and rebuilt by Retail (a copied folder), where the stamp is absent.
	local ns3 = loadAddon({ db = db, noPEW = true })
	assertTrue(_G.ExactItemCountDB ~= db)
	assertEq(_G.ExactItemCountDB.game, nil)
	assertEq(next(_G.ExactItemCountDB.chars), nil)
	assertEq(ns3.GetSettings().hideZero, true)

	-- Unstamped data is Retail's own: Retail keeps it untouched.
	local retail = H.db({ chars = { ["Liara-RealmA"] = H.charStore({}) } })
	loadAddon({ db = retail, noPEW = true })
	assertTrue(_G.ExactItemCountDB == retail)
	assertTrue(retail.chars["Liara-RealmA"] ~= nil)
end)

-- ---------------------------------------------------------------- keyring

test("forever_keyring_counts_as_bags", function()
	local function world(S)
		S.defineItem(301, { name = "Acorn" })
		S.defineItem(501, { name = "Old Key" })
		S.setContainer(0, { { id = 301, count = 2 } })
		-- No live item level on purpose: the stub errors if production builds an item
		-- location for a keyring slot, so the level can only come from the link.
		S.setContainer(-1, { { id = 501, count = 1, link = S.link(501, "k", { ilvl = 1 }) } })
	end
	local ns = forever({ setup = world })
	local items = _G.ExactItemCountDB.chars[OWN].bags.items
	assertEq(items[301].total, 2)
	assertEq(items[501].total, 1)
	assertEq(items[501].groups[1].count, 1)
	assertEq(ns.Get(501).sources, { bags = 1 })
	assertEq(H.plainLines(H.hover({ id = 501 })), { " ", "Total items owned: 1 (bags 1)" })

	-- Retail has no keyring to scan.
	loadAddon({ setup = world })
	assertEq(_G.ExactItemCountDB.chars[H.OWN].bags.items[501], nil)
	assertEq(_G.ExactItemCountDB.chars[H.OWN].bags.items[301].total, 2)
end)

-- ---------------------------------------------------------------- rulesets

-- Acorn: own bank 1 (+1 listed); Liara Dawn bags 2 (+5 listed) on the RP ruleset, Bram
-- Stone bags 4 (+7 listed) on the Normal one, Cora Vale bags 8 with no ruleset on record.
local function rulesetDB(S)
	S.defineItem(301, { name = "Acorn" })
	local function alt(count, ruleset, listed)
		local char = H.charStore({
			bags = H.dbItems({ { id = 301, count = count } }),
			auctions = listed and H.dbItems({ { id = 301, count = listed } }) or nil,
		})
		char.ruleset = ruleset
		return char
	end
	return fdb({ chars = {
		[OWN] = H.charStore({
			bank = H.dbItems({ { id = 301, count = 1, link = S.link(301, "a") } }),
			auctions = H.dbItems({ { id = 301, count = 1, link = S.link(301, "a") } }),
		}),
		["Liara Dawn"] = alt(2, 2, 5),
		["Bram Stone"] = alt(4, 0, 7),
		["Cora Vale"] = alt(8, nil),
	} })
end

local function onRP(S)
	S.gameRules[RP] = true
end

test("forever_alts_on_another_ruleset_are_left_out", function()
	local ns, S = forever({ db = rulesetDB, setup = onRP })
	local chars = _G.ExactItemCountDB.chars
	assertEq(chars[OWN].ruleset, 2, "the current character's ruleset is recorded at login")

	-- Liara shares the ruleset, Cora's is unknown: both count. Bram's differs: left out
	-- of the owned scope and the auction scope alike, with every sum intact.
	local agg = ns.Get(301)
	assertEq(agg.total, 11)
	assertEq(agg.sources, { bank = 1, alts = { Liara = 2, Cora = 8 } })
	assertEq(H.sumSources(agg.sources), agg.total)
	assertEq(ns.Get(301, { auctionsOnly = true, alts = true }).sources,
		{ auctions = 1, alts = { Liara = 5 } })

	assertEq(ns.IsOtherRuleset("Bram Stone"), true)
	assertEq(ns.IsOtherRuleset("Liara Dawn"), false)
	assertEq(ns.IsOtherRuleset("Cora Vale"), false)
	assertEq(ns.IsOtherRuleset(OWN), false)
	assertEq(ns.IsOtherRuleset("Nobody Here"), false)

	-- The tooltip and /eic find (which ignores every display setting) agree.
	local tip = H.hover({ id = 301 })
	assertEq(H.plainLines(tip), { " ",
		"Total items owned: 11 (bank 1" .. DOT .. "Cora 8" .. DOT .. "Liara 2)",
		"On auction: 1" })
	H.assertSectionInvariant(tip)
	assertEq(slash(S, "find acorn")[2], "  [Acorn]: 11 (bank 1" .. DOT .. "Cora 8" .. DOT .. "Liara 2)"
		.. DASH .. "on auction: 6 (yours 1" .. DOT .. "Liara 5)")

	-- Nothing was dropped from storage: the filter is display-side, like every other.
	assertEq(chars["Bram Stone"].bags.items[301].total, 4)
end)

test("forever_ruleset_record_follows_the_character", function()
	-- Stored as Normal, logging in on RP (a character moved between rulesets keeps its
	-- name): the record is refreshed, and the alts are judged against the new one.
	local ns = forever({ setup = onRP, db = function(S)
		local db = rulesetDB(S)
		db.chars[OWN].ruleset = 0
		return db
	end })
	assertEq(_G.ExactItemCountDB.chars[OWN].ruleset, 2)
	assertEq(ns.Get(301).sources.alts, { Liara = 2, Cora = 8 })

	-- Each ruleset rule has its own bit, so every combination is its own signature.
	for _, case in ipairs({ { {}, 0 }, { { PVP }, 1 }, { { RP }, 2 }, { { HARDCORE }, 4 },
		{ { PVP, RP }, 3 }, { { PVP, HARDCORE }, 5 } }) do
		forever({ setup = function(S)
			for _, rule in ipairs(case[1]) do S.gameRules[rule] = true end
		end })
		assertEq(_G.ExactItemCountDB.chars[OWN].ruleset, case[2])
	end
end)

test("forever_ruleset_is_read_again_at_every_world_entry", function()
	-- Normal at login. The rules then answer RP and the character enters the world again
	-- (a reload, a loading screen): the record and this session's filtering both follow.
	local ns, S = forever({ db = rulesetDB })
	local chars = _G.ExactItemCountDB.chars
	assertEq(chars[OWN].ruleset, 0)
	assertEq(ns.Get(301).sources.alts, { Bram = 4, Cora = 8 })
	S.gameRules[RP] = true
	S.fire("PLAYER_ENTERING_WORLD")
	assertEq(chars[OWN].ruleset, 2)
	assertEq(ns.Get(301).sources.alts, { Liara = 2, Cora = 8 })
end)

test("forever_ruleset_is_read_again_when_the_game_reports_new_rules", function()
	-- The login read can come before the game rules are known: all three off reads as
	-- the Normal ruleset, which would leave every RP alt out. When the game then
	-- announces its rules, the record and this session's filtering are corrected.
	local ns, S = forever({ db = rulesetDB })
	local chars = _G.ExactItemCountDB.chars
	assertEq(chars[OWN].ruleset, 0)
	assertEq(ns.Get(301).sources.alts, { Bram = 4, Cora = 8 })
	S.gameRules[RP] = true
	S.fire("GAME_RULES_CHANGED")
	assertEq(chars[OWN].ruleset, 2)
	assertEq(ns.Get(301).sources.alts, { Liara = 2, Cora = 8 })
	assertEq(ns.Get(301, { auctionsOnly = true, alts = true }).sources,
		{ auctions = 1, alts = { Liara = 5 } })

	-- A later announcement the client cannot answer hides nobody and keeps the record.
	_G.C_GameRules = nil
	S.fire("GAME_RULES_CHANGED")
	assertEq(chars[OWN].ruleset, 2)
	assertEq(ns.Get(301).sources.alts, { Liara = 2, Bram = 4, Cora = 8 })

	-- The announcement can also come early. Before the saved data has loaded there is
	-- nothing to write to...
	local _, S2 = forever({ noAddonLoaded = true, noPEW = true, setup = onRP })
	S2.fire("GAME_RULES_CHANGED")
	assertEq(_G.ExactItemCountDB, nil)
	-- ...after it, with the full name already known, the record is simply written early...
	local _, S3 = forever({ noPEW = true, setup = onRP, db = rulesetDB })
	S3.fire("GAME_RULES_CHANGED")
	assertEq(_G.ExactItemCountDB.chars[OWN].ruleset, 2)
	-- ...and while the surname is still unknown no entry is created under half a name:
	-- entering the world reads the rules again and records them then.
	local _, S4 = forever({ noPEW = true, db = function() return fdb({}) end,
		setup = function(world)
			onRP(world)
			world.surname = nil
		end })
	S4.fire("GAME_RULES_CHANGED")
	assertEq(next(_G.ExactItemCountDB.chars), nil)
	S4.surname = "Surname"
	S4.fire("PLAYER_ENTERING_WORLD")
	assertEq(_G.ExactItemCountDB.chars[OWN].ruleset, 2)
end)

test("forever_unreadable_ruleset_hides_nobody", function()
	local everyone = { Liara = 2, Bram = 4, Cora = 8 }

	-- One of the three rules is gone from the client: the signature is unreadable, so
	-- nothing is recorded and nobody is left out (a partial read could split a ruleset).
	local ns = forever({ db = rulesetDB, setup = function(S)
		onRP(S)
		_G.Enum.GameRule.PvPRuleset = nil
	end })
	assertEq(_G.ExactItemCountDB.chars[OWN].ruleset, nil)
	assertEq(ns.Get(301).sources.alts, everyone)
	assertEq(ns.IsOtherRuleset("Bram Stone"), false)

	-- The whole API gone: a stored record is left as it was, and still nobody is hidden.
	ns = forever({ setup = function() _G.C_GameRules = nil end, db = function(S)
		local db = rulesetDB(S)
		db.chars[OWN].ruleset = 2
		return db
	end })
	assertEq(_G.ExactItemCountDB.chars[OWN].ruleset, 2)
	assertEq(ns.Get(301).sources.alts, everyone)

	-- Before login nothing has been read yet.
	ns = forever({ db = rulesetDB, setup = onRP, noPEW = true })
	assertEq(ns.Get(301).sources.alts, everyone)

	-- A record that is not a number (a hand-edited file) is "unknown", not "different".
	ns = forever({ setup = onRP, db = function(S)
		local db = rulesetDB(S)
		db.chars["Bram Stone"].ruleset = "normal"
		return db
	end })
	assertEq(ns.Get(301).sources.alts, everyone)
end)

test("retail_records_no_ruleset_and_filters_nothing", function()
	-- Even with the game-rule API present and an alt carrying a record.
	local ns, S = loadAddon({
		setup = function()
			_G.Enum.GameRule = { HardcoreRuleset = HARDCORE, PvPRuleset = PVP, RPRuleset = RP }
			_G.C_GameRules = { IsGameRuleActive = function() return true end }
		end,
		db = function(S)
			S.defineItem(301, { name = "Acorn" })
			local liara = H.charStore({ bags = H.dbItems({ { id = 301, count = 2 } }) })
			liara.ruleset = 0
			return H.db({ chars = { ["Liara-RealmA"] = liara } })
		end,
	})
	assertEq(_G.ExactItemCountDB.chars[H.OWN].ruleset, nil)
	assertEq(ns.Get(301).sources.alts, { Liara = 2 })
	assertEq(ns.IsOtherRuleset("Liara-RealmA"), false)
	-- The game announcing a rules change is no different: Retail has no ruleset to read.
	S.fire("GAME_RULES_CHANGED")
	assertEq(_G.ExactItemCountDB.chars[H.OWN].ruleset, nil)
	assertEq(ns.Get(301).sources.alts, { Liara = 2 })
	showPanels(S)
	for _, text in ipairs(S.ui) do
		assertTrue(not text:find("other ruleset", 1, true), "no ruleset tag on Retail: " .. text)
	end
end)

test("forever_characters_page_full_names_and_ruleset_tag", function()
	local _, S = forever({ db = rulesetDB, setup = onRP })
	showPanels(S)
	local shown = {}
	for _, text in ipairs(S.ui) do shown[H.strip(text)] = true end
	-- The one place the surname shows, and the one place a left-out character still does.
	assertTrue(shown["Tester Surname (current)"], "current character under its full name")
	assertTrue(shown["Liara Dawn"], "an alt on this ruleset: untagged")
	assertTrue(shown["Cora Vale"], "an alt with no ruleset on record: untagged")
	assertTrue(shown["Bram Stone (other ruleset)"], "an alt on another ruleset says so")
end)

-- ---------------------------------------------------------------- account bank

test("forever_shared_bank_options_hidden_and_held_at_defaults", function()
	local stored = { warbandMode = "never", bankMerge = "merged", bankMode = "never" }
	local ns, S = forever({ noPEW = true, db = fdb({ settings = stored }) })
	local s = ns.GetSettings()
	-- No control exists for these two here, so a stored choice cannot be undone: held.
	assertEq(s.warbandMode, "always")
	assertEq(s.bankMerge, "separate")
	assertEq(s.bankMode, "never", "every other stored choice is kept")
	assertEq(S.settingsRegistry["ExactItemCount_warbandMode"], nil)
	assertEq(S.settingsRegistry["ExactItemCount_bankMerge"], nil)
	local count = 0
	for _, reg in pairs(S.settingsRegistry) do
		if not reg.proxy then count = count + 1 end
	end
	assertEq(count, 14) -- Retail's sixteen, minus the two warband-bank settings

	-- Retail: both are registered and a stored choice stands.
	local ns2, S2 = loadAddon({ noPEW = true,
		db = H.db({ settings = { warbandMode = "never", bankMerge = "merged" } }) })
	assertEq(ns2.GetSettings().warbandMode, "never")
	assertEq(ns2.GetSettings().bankMerge, "merged")
	assertTrue(S2.settingsRegistry["ExactItemCount_warbandMode"] ~= nil)
	assertTrue(S2.settingsRegistry["ExactItemCount_bankMerge"] ~= nil)
end)

test("forever_account_bank_token_and_sums", function()
	local function world(S)
		S.defineItem(301, { name = "Acorn" })
		return {
			chars = { [S.surname and OWN or H.OWN] = H.charStore({
				bags = H.dbItems({ { id = 301, count = 2, link = S.link(301, "a") } }),
				bank = H.dbItems({ { id = 301, count = 1 } }),
			}) },
			warband = H.dbItems({ { id = 301, count = 3 } }),
		}
	end
	-- Stored choices that would hide or merge the token on Retail change nothing here.
	local _, S = forever({ noPEW = true, db = function(S)
		local t = world(S)
		t.settings = { warbandMode = "never", bankMerge = "merged" }
		return fdb(t)
	end })
	local tip = H.hover({ id = 301 })
	assertEq(H.plainLines(tip),
		{ " ", "Total items owned: 6 (bags 2" .. DOT .. "bank 1" .. DOT .. "account 3)" })
	H.assertSectionInvariant(tip)
	assertEq(slash(S, "find acorn")[2],
		"  [Acorn]: 6 (bags 2" .. DOT .. "bank 1" .. DOT .. "account 3)")

	-- The same stores on Retail read "warband".
	loadAddon({ noPEW = true, db = function(S2) return H.db(world(S2)) end })
	assertEq(H.plainLines(H.hover({ id = 301 }))[2],
		"Total items owned: 6 (bags 2" .. DOT .. "bank 1" .. DOT .. "warband 3)")
end)

-- ---------------------------------------------------------------- gear rows

test("forever_single_gear_row_is_not_drawn", function()
	local blade, bladeOther, ringLow
	forever({ noPEW = true, db = function(S)
		S.defineItem(103, { name = "Worn Blade", equipLoc = "INVTYPE_WEAPON" })
		blade = S.link(103, "a", { ilvl = 20 })
		bladeOther = S.link(103, "b", { ilvl = 25 })
		S.defineItem(104, { name = "Twin Ring", equipLoc = "INVTYPE_FINGER" })
		ringLow = S.link(104, "a", { ilvl = 30 })
		local ringHigh = S.link(104, "b", { ilvl = 35 })
		return fdb({ chars = { [OWN] = H.charStore({
			bags = H.dbItems({
				{ id = 103, count = 1, ilvl = 20, link = blade },
				{ id = 104, count = 1, ilvl = 30, link = ringLow },
				{ id = 104, count = 1, ilvl = 35, link = ringHigh },
			}),
			equipped = H.dbItems({ { id = 103, count = 1, ilvl = 20, link = blade } }),
			auctions = H.dbItems({ { id = 103, count = 1, ilvl = 20, link = blade } }),
		}) } })
	end })

	-- Owned at one item level and hovered at it: the row would only repeat the lead,
	-- in the owned section and in the auction block alike.
	local tip = H.hover({ id = 103, hyperlink = blade })
	assertEq(H.plainLines(tip), { " ",
		"Total items owned: 2 (bags 1" .. DOT .. "equipped 1)",
		"On auction: 1" })
	H.assertSectionInvariant(tip)

	-- Hovered at another level: two rows, so the breakdown is back, zero row included.
	-- (The auction block never gets a synthetic row, so its single row stays hidden.)
	tip = H.hover({ id = 103, hyperlink = bladeOther })
	assertEq(H.plainLines(tip), { " ",
		"Total items owned: 2 (bags 1" .. DOT .. "equipped 1)",
		"  ilvl 25: 0",
		"  ilvl 20: 2 (bags 1" .. DOT .. "equipped 1)",
		"On auction: 1" })
	H.assertSectionInvariant(tip)

	-- Owned at two levels: both rows, whichever is hovered.
	tip = H.hover({ id = 104, hyperlink = ringLow })
	assertEq(H.plainLines(tip), { " ",
		"Total items owned: 2 (bags 2)",
		"  ilvl 35: 1 (bags 1)",
		"  ilvl 30: 1 (bags 1)" })
	H.assertSectionInvariant(tip)
end)

test("retail_keeps_a_single_gear_row_in_every_form", function()
	local links = {}
	loadAddon({ noPEW = true, db = function(S)
		S.defineItem(103, { name = "Worn Blade", equipLoc = "INVTYPE_WEAPON" })
		links.plain = S.link(103, "a", { ilvl = 500 })
		S.defineItem(102, { name = "Dropped Helm", equipLoc = "INVTYPE_HEAD" })
		links.track = S.link(102, "a", { ilvl = 613 })
		S.defineItem(101, { name = "Forged Chest", equipLoc = "INVTYPE_CHEST" })
		links.star = S.link(101, "a", { ilvl = 658, crafted = 5 })
		return H.db({ chars = { [H.OWN] = H.charStore({
			bags = H.dbItems({
				{ id = 103, count = 1, ilvl = 500, link = links.plain },
				{ id = 102, count = 1, ilvl = 613, link = links.track,
					track = { name = "Hero", step = 2, max = 6 } },
				{ id = 101, count = 1, ilvl = 658, link = links.star },
			}),
			auctions = H.dbItems({ { id = 103, count = 1, ilvl = 500, link = links.plain } }),
		}) } })
	end })
	-- One owned item level each, hovered at it: the lone row renders exactly as before.
	assertEq(H.plainLines(H.hover({ id = 103, hyperlink = links.plain })), { " ",
		"Total items owned: 1 (bags 1)",
		"  ilvl 500: 1 (bags 1)",
		"On auction: 1",
		"  ilvl 500: 1" })
	assertEq(H.plainLines(H.hover({ id = 102, hyperlink = links.track }))[3],
		"  613 (H 2/6): 1 (bags 1)")
	assertEq(H.plainLines(H.hover({ id = 101, hyperlink = links.star }))[3],
		"  658 {Professions-ChatIcon-Quality-Tier5}: 1 (bags 1)")
end)

-- ---------------------------------------------------------------- auction listings

test("forever_auction_scan_feeds_the_auction_scope", function()
	-- The same scan, the same separate scope: a listing is stored under the full-name
	-- key, never joins the owned total, and shows in the tooltip and in /eic find.
	local ns, S = forever({ setup = function(S) S.defineItem(301, { name = "Acorn" }) end })
	local link = S.link(301, "a")
	S.fire("AUCTION_HOUSE_SHOW")
	S.ownedAuctions = {
		{ itemKey = { itemID = 301, itemLevel = 0 }, quantity = 6, status = 0, itemLink = link },
	}
	S.fire("OWNED_AUCTIONS_UPDATED")
	assertEq(_G.ExactItemCountDB.chars[OWN].auctions.items[301].total, 6)
	assertEq(ns.Get(301), nil)
	assertEq(ns.Get(301, { auctionsOnly = true }).sources, { auctions = 6 })
	local tip = H.hover({ id = 301, hyperlink = link })
	H.assertSectionInvariant(tip)
	assertEq(H.plainLines(tip), { " ", "Total items owned: 0", "On auction: 6" })
	assertEq(slash(S, "find acorn")[2], "  [Acorn]: 0" .. DASH .. "on auction: 6 (yours 6)")
end)

test("forever_listed_stack_gets_its_link_and_is_found", function()
	-- A stack listed with no hyperlink borrows one here too: the auction house's sample
	-- link for an item this session has not loaded, the item cache's for one it has.
	local _, S = forever({ setup = function(S) S.defineItem(301, { name = "Acorn" }) end })
	local sample = S.link(707, "sample", { name = "Sunpetal" })
	S.sampleLinks[707] = sample
	S.fire("AUCTION_HOUSE_SHOW")
	S.ownedAuctions = {
		{ itemKey = { itemID = 301, itemLevel = 0 }, quantity = 6, status = 0 },
		{ itemKey = { itemID = 707, itemLevel = 0 }, quantity = 12, status = 0 },
	}
	S.fire("OWNED_AUCTIONS_UPDATED")
	local items = _G.ExactItemCountDB.chars[OWN].auctions.items
	assertEq(items[301].link, S.link(301, "info"))
	assertEq(items[707].link, sample)
	assertEq(slash(S, "find sunpetal")[2], "  [Sunpetal]: 0" .. DASH .. "on auction: 12 (yours 12)")
	assertTrue(S.chatLines[#S.chatLines]:find(sample, 1, true) ~= nil, "printed as a link")
	assertEq(slash(S, "find acorn")[2], "  [Acorn]: 0" .. DASH .. "on auction: 6 (yours 6)")
end)

test("forever_listed_stack_with_an_item_level_on_its_key_stays_a_plain_count", function()
	-- A stack whose item key carries an item level (as a Retail client reports one) and
	-- no link. The level only names the group the count is kept in: nothing but gear is
	-- broken down by item level, so the listing is one plain line, found by name, and
	-- gone at its end time.
	local ns, S = forever({ setup = function(S) S.defineItem(301, { name = "Acorn", ilvl = 23 }) end })
	S.fire("AUCTION_HOUSE_SHOW")
	S.ownedAuctions = { {
		itemKey = { itemLevel = 23, itemSuffix = 0, itemID = 301, battlePetSpeciesID = 0 },
		timeLeftSeconds = 7200, quantity = 10, status = 0, auctionID = 1,
	} }
	S.fire("OWNED_AUCTIONS_UPDATED")
	local entry = _G.ExactItemCountDB.chars[OWN].auctions.items[301]
	assertEq(entry.groups[23].count, 10)
	assertEq(entry.groups[0], nil)
	assertEq(entry.link, S.link(301, "info"))
	assertEq(ns.Get(301, { auctionsOnly = true }).sources, { auctions = 10 })
	local function lines()
		local tip = H.hover({ id = 301, hyperlink = S.link(301, "h") })
		H.assertSectionInvariant(tip)
		return H.plainLines(tip)
	end
	assertEq(lines(), { " ", "Total items owned: 0", "On auction: 10" })
	assertEq(slash(S, "find acorn")[2], "  [Acorn]: 0" .. DASH .. "on auction: 10 (yours 10)")
	S.advance(7200)
	assertEq(lines(), { " ", "Total items owned: 0" })
	assertTrue(slash(S, "find acorn")[1]:find("no matches", 1, true) ~= nil)
end)

test("forever_find_keeps_namesakes_apart_and_prints_links_as_stored", function()
	-- There are no quality tiers here, so nothing is joined by name: two items that
	-- share a name are two matches, the bigger stash first, and a link asks about the
	-- linked item alone. With no quality icon to take out, a link prints exactly as
	-- stored.
	local second
	local _, S = forever({ noPEW = true, db = function(S)
		S.defineItem(301, { name = "Acorn" })
		S.defineItem(302, { name = "Acorn" })
		S.defineItem(303, { name = "Acorn Cap" })
		second = S.link(302, "b")
		return fdb({ chars = {
			[OWN] = H.charStore({
				bags = H.dbItems({
					{ id = 301, count = 1, link = S.link(301, "a") },
					{ id = 303, count = 5, link = S.link(303, "c") },
				}),
				auctions = H.dbItems({ { id = 302, count = 2, link = second } }),
			}),
			["Liara Dawn"] = H.charStore({ bags = H.dbItems({ { id = 302, count = 4, link = second } }) }),
		} })
	end })
	assertEq(slash(S, "find acorn"), {
		"Exact Item Count" .. DASH .. '3 matches for "acorn":',
		"  [Acorn]: 4 (Liara 4)" .. DASH .. "on auction: 2 (yours 2)",
		"  [Acorn]: 1 (bags 1)",
		"  [Acorn Cap]: 5 (bags 5)",
	})
	assertTrue(S.chatLines[2]:find(second, 1, true) ~= nil, "the stored link, unchanged")
	assertEq(slash(S, "find " .. second), {
		"Exact Item Count" .. DASH .. "[Acorn]: 4 (Liara 4)" .. DASH .. "on auction: 2 (yours 2)",
	})
end)

test("forever_listings_leave_at_their_end_time", function()
	-- Iron Blade listed by the current character at two item levels (20 ends at 1500,
	-- 25 at 3000) and by Liara Dawn (2 at level 20, ending at 2000); Bram Stone, on
	-- another ruleset, lists 9 that must never count; an Acorn stack has no recorded end.
	local low
	local ns, S = forever({ db = function(S)
		S.defineItem(101, { name = "Iron Blade", equipLoc = "INVTYPE_WEAPON" })
		S.defineItem(301, { name = "Acorn" })
		low = S.link(101, "low", { ilvl = 20 })
		local high = S.link(101, "high", { ilvl = 25 })
		local bram = H.charStore({ auctions = H.dbItems({ { id = 101, count = 9, ilvl = 20, link = low } }) })
		bram.ruleset = 2
		return fdb({ chars = {
			[OWN] = H.charStore({ auctions = H.dbItems({
				{ id = 101, count = 1, ilvl = 20, link = low, endsAt = 1500 },
				{ id = 101, count = 1, ilvl = 25, link = high, endsAt = 3000 },
				{ id = 301, count = 6, link = S.link(301, "a") },
			}) }),
			["Liara Dawn"] = H.charStore({ auctions = H.dbItems({
				{ id = 101, count = 2, ilvl = 20, link = low, endsAt = 2000 },
			}) }),
			["Bram Stone"] = bram,
		} })
	end })
	ns.GetSettings().altAuctions = true
	local function lines()
		local tip = H.hover({ id = 101, hyperlink = low })
		H.assertSectionInvariant(tip)
		return H.plainLines(tip)
	end
	assertEq(lines(), { " ", "Total items owned: 0",
		"On auction: 4 (yours 2" .. DOT .. "Liara 2)",
		"  ilvl 25: 1 (yours 1)",
		"  ilvl 20: 3 (yours 1" .. DOT .. "Liara 2)" })
	assertEq(slash(S, "find iron")[2],
		"  [Iron Blade]: 0" .. DASH .. "on auction: 4 (yours 2" .. DOT .. "Liara 2)")

	S.setTime(1500) -- the current character's level-20 listing ran out
	assertEq(lines(), { " ", "Total items owned: 0",
		"On auction: 3 (yours 1" .. DOT .. "Liara 2)",
		"  ilvl 25: 1 (yours 1)",
		"  ilvl 20: 2 (Liara 2)" })

	S.setTime(2000) -- Liara's ran out: one item level is left, and a lone row is not drawn
	assertEq(lines(), { " ", "Total items owned: 0", "On auction: 1 (yours 1)" })

	S.setTime(3000) -- nothing of the blade is listed any more
	assertEq(lines(), { " ", "Total items owned: 0" })
	assertTrue(slash(S, "find iron")[1]:find("no matches", 1, true) ~= nil)

	-- The stack with no recorded end stays until the longest listing has passed.
	assertEq(ns.Get(301, { auctionsOnly = true }).total, 6)
	S.setTime(900 + 48 * 3600)
	assertEq(ns.Get(301, { auctionsOnly = true }), nil)
end)

-- ---------------------------------------------------------------- the invariants, in Forever

test("forever_invariants_under_every_filter", function()
	-- Item 101, a blade owned at two item levels. Bags 2@20 and equipped 1@25 come from
	-- the world model (the login scan runs here, so the ruleset is read); the stores
	-- hold bank 1@20 + 1@25, mail 1@20 plus a fresh in-transit credit 1@25, the account
	-- bank 4@20, Liara Dawn (no ruleset on record) bags 3@20 + equipped 1@25 + mail
	-- 2@20, Liara Dusk (this ruleset) bank 2@25 -- and Bram Stone on another ruleset
	-- with bags 5@20, who must never count. Full total 19.
	local ns = forever({
		setup = function(S)
			S.defineItem(101, { name = "Iron Blade", equipLoc = "INVTYPE_WEAPON" })
			S.setContainer(0, { { id = 101, count = 2, ilvl = 20 } })
			S.setEquipped(16, { id = 101, ilvl = 25 })
		end,
		db = function(S)
			local low = S.link(101, "low", { ilvl = 20 })
			local high = S.link(101, "high", { ilvl = 25 })
			local function at(count, ilvl)
				return { id = 101, count = count, ilvl = ilvl, link = ilvl == 20 and low or high }
			end
			local dusk = H.charStore({ bank = H.dbItems({ at(2, 25) }) })
			dusk.ruleset = 0
			local bram = H.charStore({ bags = H.dbItems({ at(5, 20) }) })
			bram.ruleset = 2
			return fdb({
				chars = {
					[OWN] = H.charStore({
						bank = H.dbItems({ at(1, 20), at(1, 25) }),
						mail = H.dbItems({ at(1, 20) }),
						mailPending = { H.pending(900, { at(1, 25) }) },
					}),
					["Liara Dawn"] = H.charStore({
						bags = H.dbItems({ at(3, 20) }),
						equipped = H.dbItems({ at(1, 25) }),
						mail = H.dbItems({ at(2, 20) }),
					}),
					["Liara Dusk"] = dusk,
					["Bram Stone"] = bram,
				},
				warband = H.dbItems({ at(4, 20) }),
			})
		end,
	})
	H.eachFilter(function(f)
		local expected = 2 + (f.bank and 2 or 0) + (f.equipped and 1 or 0) + (f.warband and 4 or 0)
			+ (f.mail and 2 or 0)
			+ (f.alts and (3 + 2 + (f.altEquipped and 1 or 0) + 2) or 0)
		local agg = ns.Get(101, f)
		assertEq(agg.total, expected, "filtered total")
		assertEq(H.sumSources(agg.sources), agg.total, "sources sum to the total")
		H.assertNoZeros(agg.sources)
		local groupSum = 0
		for _, group in pairs(agg.groups) do
			groupSum = groupSum + group.count
			assertEq(H.sumSources(group.sources), group.count, "group sources sum to its count")
			H.assertNoZeros(group.sources)
		end
		assertEq(groupSum, agg.total, "groups sum to the total")
		if f.alts then
			-- Both Liaras under one first name; Bram nowhere.
			assertEq(agg.sources.alts, { Liara = 3 + 2 + (f.altEquipped and 1 or 0) + 2 })
		end
	end)

	-- And through the renderer, under every own-source mode: the lead equals its rows
	-- and every suffix sums, with the account token standing in for the warband one.
	local s = ns.GetSettings()
	for _, bankMode in ipairs({ "always", "never" }) do
		for _, equippedMode in ipairs({ "always", "never" }) do
			for _, mailMode in ipairs({ "always", "never" }) do
				for _, altsMode in ipairs({ "always", "never" }) do
					s.bankMode, s.equippedMode, s.mailMode, s.altsMode =
						bankMode, equippedMode, mailMode, altsMode
					local tip = H.hover({ id = 101 })
					H.assertSectionInvariant(tip)
					assertTrue(H.strip(tip.lines[2]):find("account 4", 1, true),
						"the account bank always counts: " .. H.strip(tip.lines[2]))
				end
			end
		end
	end
end)
