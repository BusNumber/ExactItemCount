# Exact Item Count

A lightweight World of Warcraft addon that tells you **how many of an item you own — broken down by item level and crafting quality** — right in the item tooltip. For Retail and WoW: Forever.

## Why

Most "how many do I have?" addons count purely by item. But crafted profession gear's R1–R5 ranks are all the **same item at different item levels**, so a plain count of "2" can't tell you whether those are the **R5** you're about to craft or a different rank sitting in your bags.

Exact Item Count splits the count by item level and labels each with its crafting-quality rank, so you can tell at a glance.

## Features

- **Counts split by item level and crafting quality**: an R5 and an R4 of the same
  crafted piece each get their own row, and so do gold and silver reagents, under one
  total.
- **Everything you own, wherever it is**: bags, character bank, warband bank, equipped
  gear (profession tools and accessories included), your mailbox, and all of your other
  characters.
- **Every count says where**: `(bags 2 · warband 60 · Liara 30)`.
- **Upgrade tracks on dropped gear**, like `658 (H 2/6)`.
- **Recipes also count the item they craft**, with its own breakdown.
- **Auction listings on their own line**, never mixed into what you own.
- **Mail on its way keeps counting**: items you send to your own characters, auction
  house purchases and cancelled listings, until they're collected.
- **Search from chat**: `/eic find <name or item link>` looks anything up without
  hovering it.
- **Remembered between sessions**: bank and alt counts are there anywhere, anytime.
- **Options for all of it**: show each location always, only while you hold a modifier
  key, or never.
- **Retail and WoW: Forever**: the same counts and places in both. Forever has no
  crafting ranks or reagent tiers, so there every item is one total.

## What it shows

When you hover an item, a section is added under the normal tooltip. Every count carries a dimmed where-is-it breakdown — your bags, your bank, the warband bank, the gear you have equipped, your mailbox, and each of your other characters by name. (`★n` below stands in for the in-game quality icon.)

**Crafted / equippable gear** — total, plus a row per item level (highest first) with its crafting-quality icon. Worn gear and profession tools/accessories count too, shown with an `equipped` tag. The variant you're hovering is always listed, even if you own none of it:

```
Total items owned: 3 (bags 2 · equipped 1)
  681 ★5: 0
  668 ★4: 3 (bags 2 · equipped 1)
```

Dropped gear shows its upgrade track instead — the track's first letter plus progress, e.g. Hero 2/6:

```
Total items owned: 2 (bags 1 · Liara 1)
  658 (H 2/6): 1 (bags 1)
  645 (V 4/8): 1 (Liara 1)
```

**Reagents and other quality goods** — the silver and gold tiers are technically different items, but they're counted together under one total, one row per tier (best first):

```
Total items owned: 130 (bags 40 · warband 60 · Liara 30)
  ★2: 90 (warband 60 · Liara 30)
  ★1: 40 (bags 40)
```

**Recipes** — the recipe's own count, plus the count of the **item it crafts** (that's
usually the number you're actually after — "do I need to craft more of these?"), with
its full breakdown:

```
Total items owned: 1 (bags 1)
Crafted items: 12 (bags 4 · Liara 8)
  ★2: 8 (Liara 8)
  ★1: 4 (bags 4)
```

**Items you're selling** — active auction listings show as their own `On auction` line
with the same breakdown, never mixed into the owned total (a listed item is only yours
if it doesn't sell). A listing stops counting once its time is up, whether it sold or
is on its way back to you. By default this covers the character you're playing (a plain
`On auction: N`); a checkbox adds your other characters' listings, splitting each count
into `yours` plus their names:

```
Total items owned: 2 (bags 2)
  645 ★4: 2 (bags 2)
On auction: 3 (yours 1 · Liara 2)
  658 ★5: 1 (yours 1)
  645 ★4: 2 (Liara 2)
```

**Items in the mail** — your mailbox counts too, as a `mail` entry inside the total
(unlike a listing, mail is still unconditionally yours). And mailing something to one
of your **own characters** doesn't make it fall off the map: it counts under the
recipient's name from the moment the send succeeds until they collect it — no more
"where did that stack of ore go". The auction house's mail counts the same way:
**items you buy** and **listings you cancel** show as your `mail` from the moment the
transaction goes through until you collect them:

```
Total items owned: 24 (bags 10 · mail 2 · Liara 12)
```

**Everything else** — just the total:

```
Total items owned: 5 (bags 1 · warband 3 · Liara 1)
```

If you own none anywhere, the section collapses to `Total items owned: 0`. And if you have a small army of alts, the long tail of names collapses into a single `+4 alts 22`.

**In WoW: Forever** — the same section, simpler. Forever has no crafting ranks, reagent
tiers or upgrade tracks, so an item is one total and where it is. Alts show by first
name, and only alts on your current ruleset are counted. Keys on your keyring count as
`bags`:

```
Total items owned: 14 (bags 6 · bank 3 · Liara 5)
```

**Search from chat** — no item in hand? `/eic find <name>` searches everything the
addon has scanned and prints the matches with the same where-is-it breakdown (every alt
named). Type part of a name, or shift-click an item link into the command for an exact
answer. Each result is one line with everything you have under that name, every quality
and rank counted together. Results are clickable — click one for the full tooltip
breakdown. Your auction listings show as a separate `on auction` count after the owned
one, same rule as on tooltips:

```
Exact Item Count — 2 matches for "hide":
  [Stormhide]: 9 (bags 4 · bank 2 · Liara 3) — on auction: 7 (yours 5 · Liara 2)
  [Stormhide Boots]: 1 (bags 1)
```

## Installation

**Manual:**

1. Download/clone this addon.
2. Copy the folder into your AddOns directory so it sits at:
  - **Windows:** `World of Warcraft\_retail_\Interface\AddOns\ExactItemCount\`
  - **macOS:** `World of Warcraft/_retail_/Interface/AddOns/ExactItemCount/`
  - **WoW: Forever:** the same path, with `_forever_` in place of `_retail_`.
3. The folder name must be **`ExactItemCount`** (it has to match `ExactItemCount.toc`).
4. Restart WoW, or `/reload` if it's running. Make sure **Exact Item Count** is enabled in the AddOns list on the character-select screen.

That's it.

## Options

Under **Options → AddOns → Exact Item Count**, or type `/eic`:

- **Locations**: your bank, warband bank, equipped items, mail, other characters and
  the `On auction` section can each be shown always, only while you hold a modifier
  key, or never. Your own bags always count. Two checkboxes decide whether your alts'
  equipped gear and their auction listings are included.
- **Compact tooltip**: pick the modifier key, and keep the where-is-it breakdown, the
  per-rank rows, or the crafted item on recipe tooltips tucked away until you hold it.
  Choose how alts are listed (the top few by count, every name, or one total), merge
  bank and warband bank into one entry, or hide the section for items you own none of.
- **Characters**: every character the addon has seen, with per-character hide and
  delete.

WoW: Forever has no warband bank, so the two warband bank options aren't shown there.

Settings only change what's shown, never what's remembered, so any choice can be
flipped straight back.

## Performance & safety

Light by design. It reads your bags only when their contents change and your equipped
gear when you swap a piece, and it looks at your bank, your auction listings and your
mailbox only while those windows are open, never per tooltip. What it sees is
remembered between sessions, which is how bank and alt counts are there anywhere, even
at the mailbox on another character.

It is **read-only**: it never moves, sells or mails anything, and it does nothing that
could taint Blizzard's UI.

## Contributing

Bug reports and PRs are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md) for the
dev setup, the checks and the in-game smoke test, and [DESIGN.md](DESIGN.md) for why the
tooltip renders the way it does. One hard rule: all code must be original work —
nothing ported from other addons, whatever their license.

## Support

Exact Item Count is free and always will be. If it spares you some bag math, you can
[buy me a coffee](https://buymeacoffee.com/busnumber). ☕

## License

Copyright © 2026 BusNumber.

Licensed under the [GNU General Public License v3.0](LICENSE).

---

World of Warcraft and Blizzard Entertainment are trademarks or registered trademarks of
Blizzard Entertainment, Inc. This addon is unofficial and is not affiliated with or
endorsed by Blizzard Entertainment.
