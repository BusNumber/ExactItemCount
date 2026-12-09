-- tests/run_tests.lua -- headless test suite for Exact Item Count.
--
-- Loads the REAL addon files (every file the TOC lists, in TOC order) against
-- tests/wow_stubs.lua and asserts the DESIGN.md invariants: the grand total equals the
-- sum of the rows under every filter combination, every location suffix sums to its
-- line's count, the settings sanitizer round-trips, bank snapshots are never wiped
-- unreadable, quality-sibling membership is all-or-nothing, and every displayed string
-- comes out of the string table. Each test loads a fresh addon world via loadAddon().
--
-- Usage: luajit tests/run_tests.lua
-- Anything the stubs cannot model (real panel rendering, atlas art, RefreshData's actual
-- pipeline, item-cache timing, taint) needs the real client; CONTRIBUTING.md's in-game
-- smoke test covers the essentials.

local here = (arg and arg[0] or ""):match("^(.*[/\\])") or ""
local root = here .. ".." .. (here:find("\\") and "\\" or "/")
local stubs = dofile(here .. "wow_stubs.lua")

-- ---------------------------------------------------------------- framework

local tests = {}
local function test(name, fn)
	tests[#tests + 1] = { name = name, fn = fn }
end

-- Compact value rendering for failure messages (sorted keys for determinism).
local function repr(v, depth)
	depth = depth or 0
	if type(v) == "string" then return string.format("%q", v) end
	if type(v) ~= "table" then return tostring(v) end
	if depth > 3 then return "{...}" end
	local keys = {}
	for k in pairs(v) do keys[#keys + 1] = k end
	table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
	local parts = {}
	for _, k in ipairs(keys) do
		parts[#parts + 1] = tostring(k) .. "=" .. repr(v[k], depth + 1)
	end
	return "{" .. table.concat(parts, ", ") .. "}"
end

local function fail(msg)
	error(msg, 3) -- blame the assertion's caller
end

local function assertTrue(cond, msg)
	if not cond then fail(msg or "expected a true value") end
end

local function deepEqual(a, b)
	if a == b then return true end
	if type(a) ~= "table" or type(b) ~= "table" then return false end
	for k, v in pairs(a) do
		if not deepEqual(v, b[k]) then return false end
	end
	for k in pairs(b) do
		if a[k] == nil then return false end
	end
	return true
end

local function assertEq(got, want, msg)
	local equal
	if type(got) == "table" and type(want) == "table" then
		equal = deepEqual(got, want)
	else
		equal = got == want
	end
	if not equal then
		fail((msg and msg .. ": " or "") .. "expected " .. repr(want) .. ", got " .. repr(got))
	end
end

-- ---------------------------------------------------------------- addon loading

-- The load list is read from the TOC itself, so the suite boots exactly the files -- in
-- exactly the order -- the game client would. A file that exists on disk but was never
-- listed there fails here, not in-game. TOC paths conventionally use backslashes.
local function tocFiles()
	local files = {}
	for line in io.lines(root .. "ExactItemCount.toc") do
		line = line:gsub("\r$", ""):match("^%s*(.-)%s*$")
		if line ~= "" and line:sub(1, 1) ~= "#" then
			files[#files + 1] = (line:gsub("\\", "/"))
		end
	end
	return files
end

local ADDON_FILES = tocFiles()

-- Boots a fresh addon world:
--   opts.setup(stubs)   runs after install() and BEFORE the files load -- the place for
--                       ITEM_UPGRADE_TOOLTIP_FORMAT_STRING overrides (frozen into Core's
--                       trackPattern at load), world seeding, M.realm = nil, ...
--   opts.db             the SavedVariables value; a function receives stubs and returns
--                       it (so fixtures can build links in the fresh world). Fixture-
--                       driven tests must also pass noPEW = true: the PLAYER_ENTERING_
--                       WORLD scans would overwrite the seeded own-character snapshots
--                       with the (empty) world model.
--   opts.without        a set of TOC files to skip (e.g. { ["Settings.lua"] = true } to
--                       exercise the nil-settings default display).
--   opts.locale(ns)     runs once Locale.lua and the Locales/ files have loaded and
--                       BEFORE any other file does -- the place to register a
--                       translation, exactly where a real Locales/xxXX.lua would sit.
--   opts.noAddonLoaded / opts.noPEW   skip the default lifecycle events.
local function loadAddon(opts)
	opts = opts or {}
	stubs.install()
	if opts.setup then opts.setup(stubs) end
	local db = opts.db
	if type(db) == "function" then db = db(stubs) end
	_G.ExactItemCountDB = db
	local ns = {}
	local without = opts.without or {}
	local localeHookRan = false
	for _, file in ipairs(ADDON_FILES) do
		if not without[file] then
			if opts.locale and not localeHookRan and file ~= "Locale.lua"
				and not file:find("^Locales/") then
				localeHookRan = true
				opts.locale(ns)
			end
			assert(loadfile(root .. file))("ExactItemCount", ns)
		end
	end
	if not opts.noAddonLoaded then stubs.fire("ADDON_LOADED", "ExactItemCount") end
	if not opts.noPEW then stubs.fire("PLAYER_ENTERING_WORLD") end
	return ns, stubs
end

-- ---------------------------------------------------------------- shared helpers

local H = {}

H.OWN = "Tester-TestRealm" -- the stub identity's DB key
H.FOREVER_OWN = "Tester Surname" -- ...and its key in a WoW: Forever world (stubs.forever)

local MID = " \194\183 " -- the UTF-8 middle-dot separator production emits

-- Strips inline color escapes; the atlas markup stub is already plain text.
function H.strip(s)
	return (s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end

-- Runs the captured tooltip post-call against a fake tooltip that records AddLine
-- calls; returns the fake (lines in tip.lines). opts.primary, when given, becomes the
-- fake's GetTooltipData() result (the frame's primary data, for the secondary-data
-- guard); absent, the fake has no GetTooltipData at all -- the frames-without-the-
-- mixin path.
function H.hover(data, opts)
	assertTrue(stubs.itemPostCall, "no tooltip post-call registered -- was Tooltip.lua loaded?")
	local tip = { lines = {}, forbidden = opts and opts.forbidden or false }
	tip.IsForbidden = function(self) return self.forbidden end
	tip.AddLine = function(self, text) self.lines[#self.lines + 1] = text end
	if opts and opts.primary then
		tip.GetTooltipData = function() return opts.primary end
	end
	stubs.itemPostCall(tip, data)
	return tip
end

function H.plainLines(tip)
	local out = {}
	for i, raw in ipairs(tip.lines) do
		out[i] = H.strip(raw)
	end
	return out
end

-- Splits one rendered line into (count, suffix tokens, body). The suffix is the trailing
-- parenthesized group; suffix tokens never contain parens, so greedy body matching keeps
-- a track badge like "(H 2/6)" (always followed by the count) out of the suffix. The
-- count is the body's trailing number.
function H.parseLine(raw)
	local s = H.strip(raw)
	local body, suffix = s:match("^(.*)%s%(([^()]*)%)$")
	body = body or s
	local count = tonumber(body:match("(%d+)$"))
	local tokens
	if suffix then
		tokens = {}
		for tok in (suffix .. MID):gmatch("(.-)" .. MID) do
			tokens[#tokens + 1] = tok
		end
	end
	return count, tokens, body
end

-- Every suffix must sum exactly to its line's count -- each token ("bags 2", "banks 7",
-- "Liara 140", "+2 alts 22") contributes its trailing number. Lines without a suffix
-- pass vacuously.
function H.assertSuffixSums(raw)
	local count, tokens = H.parseLine(raw)
	if not tokens then return end
	assertTrue(count, "suffixed line with no count: " .. H.strip(raw))
	local sum = 0
	for _, tok in ipairs(tokens) do
		local n = tonumber(tok:match("(%d+)$"))
		assertTrue(n, "suffix token without a count: " .. tok)
		sum = sum + n
	end
	if sum ~= count then
		fail("suffix sums to " .. sum .. ", line count is " .. count .. ": " .. H.strip(raw))
	end
end

-- The section-wide invariant: every lead line's count equals the sum of the breakdown
-- rows under it (when rows rendered), and every suffixed line sums. A section can hold
-- more than one scope -- a recipe renders its own "Total items owned:" lead plus a
-- "Crafted items:" lead for the product, and auction listings add an "On auction:"
-- lead -- and rows always belong to the nearest lead above them. Lines are classified
-- by shape, never by their wording (so the invariant is checkable under any locale):
-- the section's spacer is a lone space, breakdown rows are indented two spaces, and
-- everything else is a lead. Returns the FIRST lead's count (the hovered item's own
-- total).
function H.assertSectionInvariant(tip)
	local leads, rowSums, current = {}, {}, nil
	for _, raw in ipairs(tip.lines) do
		local s = H.strip(raw)
		if s:find("^  ") then -- breakdown rows are indented two spaces
			assertTrue(current, "breakdown row before any lead line: " .. s)
			local count = H.parseLine(raw)
			assertTrue(count, "row with no count: " .. s)
			rowSums[current] = (rowSums[current] or 0) + count
		elseif s ~= " " then
			current = #leads + 1
			leads[current] = raw
		end
		H.assertSuffixSums(raw)
	end
	assertTrue(leads[1], "no lead line rendered")
	for i, lead in ipairs(leads) do
		if rowSums[i] then
			assertEq(rowSums[i], (H.parseLine(lead)),
				"rows must sum to their lead line: " .. H.strip(lead))
		end
	end
	return (H.parseLine(leads[1]))
end

-- Chat lines carry item links, whose |H...|h scaffolding H.strip leaves behind (tooltip
-- lines never carried links, so it never had to) -- parseLine would misparse them.
-- The bracket name survives: "  [Acorn]: 5 (bags 5)".
function H.stripChat(s)
	return (H.strip(s):gsub("|H.-|h", ""):gsub("|h", ""))
end

local FINDDASH = " \226\128\148 " -- the em-dash scope separator find output emits

-- One find output line: split on the em dash and require every scope segment to sum
-- independently (the owned suffix to the owned count, the "on auction" tail to its own
-- count) -- the two scopes never merge into one number. Header/usage/tail segments have
-- no suffix and pass vacuously. Helper-parsing limitation, not a production concern
-- (production never parses its own output): fixture item names must avoid parentheses,
-- em dashes, and trailing digits.
function H.assertFindLine(raw)
	local s = H.stripChat(raw)
	for segment in (s .. FINDDASH):gmatch("(.-)" .. FINDDASH) do
		if segment ~= "" then
			H.assertSuffixSums(segment)
		end
	end
end

function H.dbItems(stacks)
	local items = {}
	for _, s in ipairs(stacks) do
		local entry = items[s.id]
		if not entry then
			entry = { total = 0, groups = {} }
			items[s.id] = entry
		end
		entry.total = entry.total + s.count
		if entry.link == nil then entry.link = s.link end
		local ilvl = s.ilvl or 0
		local group = entry.groups[ilvl]
		if not group then
			-- endsAt: auction fixtures only -- when this group's listings run out
			group = { count = 0, link = s.link, track = s.track, endsAt = s.endsAt }
			entry.groups[ilvl] = group
		end
		group.count = group.count + s.count
	end
	return items
end

-- One stored snapshot. The clock starts at 1000, so the default scan time is 100 seconds
-- old. firstEnd is derived the way the auction scan derives it (the earliest group end),
-- so a fixture can never carry end times its snapshot does not announce; it stays nil
-- for every store without them.
function H.snap(items, scannedAt)
	local firstEnd
	for _, entry in pairs(items) do
		for _, group in pairs(entry.groups) do
			if group.endsAt and (not firstEnd or group.endsAt < firstEnd) then
				firstEnd = group.endsAt
			end
		end
	end
	return { scannedAt = scannedAt or 900, items = items, firstEnd = firstEnd }
end

-- t.auctionsAt: the auctions snapshot's scan time (listings stop counting once the
-- snapshot is older than the longest listing, so a test with a late clock sets it).
function H.charStore(t)
	return {
		bags = t.bags and H.snap(t.bags) or nil,
		bank = t.bank and H.snap(t.bank) or nil,
		equipped = t.equipped and H.snap(t.equipped) or nil,
		auctions = t.auctions and H.snap(t.auctions, t.auctionsAt) or nil,
		mail = t.mail and H.snap(t.mail) or nil,
		mailPending = t.mailPending, -- raw array of { sentAt, items } batches (see H.pending)
	}
end

-- One optimistic send-credit batch for a charStore's mailPending array.
function H.pending(sentAt, stacks)
	return { sentAt = sentAt, items = H.dbItems(stacks) }
end

-- t = { chars = { [key] = charStore }, warband = items, settings = table, game = stamp }
-- A WoW: Forever world needs game = "forever": data without the stamp is Retail's, and
-- the addon rebuilds it there instead of reading it.
function H.db(t)
	return {
		version = 1,
		game = t.game,
		chars = t.chars or {},
		warband = t.warband and H.snap(t.warband) or nil,
		settings = t.settings,
	}
end

-- A whole find capture (header first): the header's match count must equal the result
-- lines plus the "...and N more" tail's N, and every line's scopes must sum. Returns
-- the header's match count.
function H.assertFindOutput(lines)
	local m = tonumber(H.stripChat(lines[1] or ""):match("(%d+) match"))
	assertTrue(m, "find output must lead with a match-count header")
	local resultCount, tailN = 0, nil
	for i = 2, #lines do
		local more = H.stripChat(lines[i]):match("and (%d+) more")
		if more then
			tailN = tonumber(more)
		else
			resultCount = resultCount + 1
		end
		H.assertFindLine(lines[i])
	end
	assertEq(resultCount + (tailN or 0), m,
		"result lines + overflow tail must equal the header's match count")
	return m
end

-- Iterates the 64 display-filter combinations (bags is always true -- no setting).
function H.eachFilter(fn)
	local bools = { true, false }
	for _, bank in ipairs(bools) do
		for _, warband in ipairs(bools) do
			for _, equipped in ipairs(bools) do
				for _, mail in ipairs(bools) do
					for _, alts in ipairs(bools) do
						for _, altEquipped in ipairs(bools) do
							fn({
								bags = true,
								bank = bank,
								warband = warband,
								equipped = equipped,
								mail = mail,
								alts = alts,
								altEquipped = altEquipped,
							})
						end
					end
				end
			end
		end
	end
end

-- Sum of a ns.Get sources table (own tags + all alts).
function H.sumSources(sources)
	local sum = 0
	for k, v in pairs(sources) do
		if k == "alts" then
			for _, n in pairs(v) do sum = sum + n end
		else
			sum = sum + v
		end
	end
	return sum
end

-- Zero counts must never be recorded anywhere in a sources table.
function H.assertNoZeros(sources)
	for k, v in pairs(sources) do
		if k == "alts" then
			for name, n in pairs(v) do
				assertTrue(n ~= 0, "zero alt count recorded for " .. name)
			end
		else
			assertTrue(v ~= 0, "zero count recorded for " .. k)
		end
	end
end

-- ---------------------------------------------------------------- specs + runner

local T = {
	test = test,
	assertTrue = assertTrue,
	assertEq = assertEq,
	fail = fail,
	deepEqual = deepEqual,
	loadAddon = loadAddon,
	stubs = stubs,
	H = H,
	root = root,              -- repo root (trailing separator), for specs that read source
	addonFiles = ADDON_FILES, -- the TOC's load list, forward-slashed
}

for _, spec in ipairs({ "core_spec.lua", "settings_spec.lua", "tooltip_spec.lua", "find_spec.lua",
	"locale_spec.lua", "forever_spec.lua" }) do
	assert(loadfile(here .. spec))(T)
end

local passed, failed = 0, 0
for _, t in ipairs(tests) do
	local ok, err = xpcall(t.fn, debug.traceback)
	if ok then
		passed = passed + 1
		print("PASS " .. t.name)
	else
		failed = failed + 1
		print("FAIL " .. t.name .. "\n" .. tostring(err))
	end
end
print(("-- %d/%d passed"):format(passed, passed + failed))
if failed > 0 then os.exit(1) end
