# Contributing

Thanks for your interest! Exact Item Count is deliberately small, with a strict
data/presentation split and a handful of display invariants. Please read
[DESIGN.md](DESIGN.md) before changing behavior — it documents *why* the tooltip
renders the way it does, and most "obvious simplifications" are addressed there.

## Originality policy

All contributions must be **original work**, written from public API documentation —
[warcraft.wiki.gg](https://warcraft.wiki.gg), official Blizzard developer docs, or
Blizzard's own UI source for verifying that an API exists.

**Do not port code from other addons**, even when their source is visibly readable:
every addon carries its own license, and unvetted copying puts this project's GPLv3
licensing at risk. PRs that appear derived from another addon's implementation will be
declined.

## Dev setup

1. Clone the repo anywhere and symlink it into your AddOns directory:

   ```
   …/World of Warcraft/_retail_/Interface/AddOns/ExactItemCount → <your clone>
   ```

   The folder (or symlink) name must be exactly **`ExactItemCount`** — it has to match
   the `.toc` base name. WoW: Forever's folder is `_forever_/Interface/AddOns`; link the
   clone there as well to test in that game.
2. Enable Lua error display in-game: `/console scriptErrors 1`.
3. After editing files, `/reload` picks up the changes.

Code conventions (DESIGN.md has the reasons):

- The Lua files share the private addon table via the `local addonName, ns = ...`
  vararg.
- Keep the data/presentation split: new data sources go in `Core.lua` behind the
  `ns.Get*` seams, and `Tooltip.lua` reads only through those seams.
- Display text never goes inline: every string the addon shows is a key in
  `Locales/enUS.lua`, read as `L.KEY`.
- One codebase runs in Retail and in WoW: Forever. A difference between the two is a
  guarded branch in the existing files, never a second copy of anything. Only
  `Core.lua` knows which game it is; the other files read what it exports about the
  game (`ns.SHARED_BANK`, `ns.ITEM_LEVEL_VARIANTS`). A function that exists in only one
  of the games is checked for before it is called.

### Where documentation goes

Each fact has one home, so a change updates one place:

- **What the addon shows and why**, including an alternative you considered and
  rejected: [DESIGN.md](DESIGN.md).
- **How a piece of code copes with a game API quirk**: a comment next to that code, not
  DESIGN.md.
- **What must stay true**: a test.
- **What players can now do**: [README.md](README.md), the addon-site description in
  `MARKETING_README.md` when it lists the feature, and a [CHANGELOG.md](CHANGELOG.md)
  entry in plain player words.

## Static checks & automated tests

WoW globals (`C_Container`, `Enum`, `TooltipDataProcessor`, …) don't exist outside the
game, but the data and display logic is still testable headless:

- `luajit -bl <file> /dev/null` — syntax-only compile pass. LuaJIT speaks Lua 5.1, the
  same dialect as WoW (a modern `luac` is 5.4).
- `luacheck .` — uses the repo's `.luacheckrc`, which knows the WoW globals.
- `luajit tests/run_tests.lua` — the headless test suite (below).

CI (`.github/workflows/ci.yml`) runs all three on every push and pull request.

### The test suite (`tests/`)

The suite loads every file the TOC lists, in TOC order, against the WoW API stubs in
`tests/wow_stubs.lua`, and drives them through the addon's own event handlers: scans
run off fixture bags, banks, mail and worn gear, and tooltips render through the real
tooltip hook into a fake tooltip whose recorded lines the tests assert on. Each test
boots a fresh addon world: Retail by default, WoW: Forever when its setup hook calls
`stubs.forever()`.

What it locks down is DESIGN.md: the "Rules that hold everywhere" section plus each
feature's display rules. The test names say which rule each one covers, and the spec
files follow the layers:

| File | Covers |
|---|---|
| `core_spec.lua` | scans and their never-wipe guards, mail and auction-house credits, the aggregated views |
| `tooltip_spec.lua` | everything the tooltip renders, under every combination of settings |
| `settings_spec.lua` | defaults, the sanitizer, persisted values |
| `find_spec.lua` | the `/eic find` command |
| `locale_spec.lua` | the string table and translation files |
| `forever_spec.lua` | what differs in WoW: Forever (character names, rulesets, keyring, account bank, gear rows), each next to the Retail behavior it must leave alone |

The rule of thumb: **when you add or change data-layer or display behavior, add a
test.** New display text means a new key in `Locales/enUS.lua` — the suite fails until
some test actually displays it.

The stubs can't model real panel rendering, atlas art, the game's own tooltip rebuild,
item-cache timing, or taint. Those need the game: see the smoke test at the end.

## Adding a translation

Only English ships today, but every displayed string already comes from one table, so a
translation needs no code changes:

1. Copy `Locales/enUS.lua` to `Locales/xxXX.lua`, where `xxXX` is the client's locale
   code (`deDE`, `frFR`, `ruRU`, `zhCN`, …). In the copy, change the one line that
   registers the table so it names your language:

   ```lua
   local L = ns.NewLocale("xxXX")
   ```

   Two client codes that share a translation can be registered together:
   `ns.NewLocale("esES", "esMX")`.

2. Translate the values; never rename a key. Lines you leave out (or delete) simply
   stay English, so a partial translation is fine.
3. Keep every `%s` / `%d` placeholder. To reorder them, use the positional form
   (`%2$d … %1$s`; the numbers are the English order). Where a count needs proper
   plural forms, the game's own escape works inside a value: `%d |4match:matches;`.
4. Save as UTF-8 without a BOM, one string per line.
5. Add `Locales\xxXX.lua` to `ExactItemCount.toc`, on its own line after
   `Locales\enUS.lua` (a comment marks the spot) and before `Core.lua`. The AddOns-list
   text can be translated there too, with `## Title-xxXX:` and `## Notes-xxXX:` lines.
6. Run `luajit tests/run_tests.lua` — it picks the new file up from the TOC and checks
   that it only uses existing keys and keeps their placeholders.
7. Try it in game: restart the client (a new file is not picked up by `/reload`). On a
   client in that language it is shown automatically; on any other, `/eic locale xxXX`
   and `/reload`. `/eic locale enUS` forces English on a translated client,
   `/eic locale default` returns to the normal order (the client's language, falling
   back to English), and bare `/eic locale` lists what is available.

Not translated, on purpose: the addon's name, the `/eic` commands with their
sub-command words (`find`, `locale`) and the locale command's own answers, and the
upgrade-track badge letter, which is taken from the game's own localized text.

## In-game smoke test

The addon can only be truly verified in the game. With Lua errors enabled, run through
this after a change to display or data behavior, and after every game patch:

- [ ] On every client version the TOC lists, the AddOns list shows the addon without
      the "out of date" tag, and login produces no Lua error.
- [ ] **Crafted gear, the reason this addon exists**: hold the same crafted item at two
      ranks, split across your bags and the bank. Hover it: one row per item level,
      highest first; the hovered variant's row is gold (even if you own 0 of it); every
      row's location suffix sums exactly to that row's count; the rows sum exactly to
      the grand total.
- [ ] Hover a two-tier reagent you own at both tiers: one row per tier, best first,
      with the quality stars drawn.
- [ ] Hover a recipe whose product you own: the recipe's own count, then `Crafted
      items` with the product's rows. The section appears exactly once.
- [ ] Open the bank, a mailbox and the auction house once each: no errors, and the
      counts they add are still on tooltips after you close them and after `/reload`.
- [ ] Log an alt, then come back: its counts appear under its name.
- [ ] Set a location to "only while held", then hold and release the modifier while a
      tooltip is open: the counts appear and vanish in place, and mashing the key never
      duplicates the section.
- [ ] `/eic` opens the options panel and its Characters page draws; `/eic find <name>`
      prints a clickable result.

WoW: Forever has no crafting ranks, reagent tiers, upgrade tracks or warband bank, so
the crafted-gear and reagent checks don't apply there (a recipe shows a plain `Crafted
items` total). Run the rest, plus:

- [ ] Hover a piece of gear you own at one item level: the total with its places, and
      no item-level row under it.
- [ ] Put a key on the keyring and hover it: it counts under `bags`.
- [ ] Log an alt on the same ruleset, then come back: its counts appear under its first
      name, and the Characters page lists it by full name. An alt on another ruleset
      shows only on the Characters page, tagged `(other ruleset)`.
- [ ] Mail an item to that alt: it counts under the alt's name as soon as the send
      goes through.
- [ ] `/eic` shows no warband bank options.

If your change goes deep into one area (mail, auctions, settings), exercise that area
the same way: with the real window open, and with a tooltip up while you toggle things.
