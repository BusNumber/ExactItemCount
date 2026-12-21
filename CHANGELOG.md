# Changelog

All notable changes to Exact Item Count are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this
project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.7.2] - 2026-12-20

Compatibility release for patch 12.2.0 and **WoW: Forever** patch 1.60.2.

## [1.7.1] - 2026-12-08

### Changed

- `On auction` does not include expired listings anymore. The item count will be updated
  the next time you open the auction house or mailbox.

### Fixed

- Fixed an issue where the `On auction` section would not show listings of the item's
  other qualities.
- Fixed an issue where `/eic find` would show one quality's icon next to the count of
  all qualities.
- Fixed an issue where `/eic find` would list the item twice when it's both in the bag
  and on auction.
- **WoW: Forever**: fixed an issue where, in rare cases, item counts of alts were not
  displayed.

## [1.7.0] - 2026-11-30

### Added

- Support for **WoW: Forever**.

## [1.6.3] - 2026-11-01

Compatibility release for patch 12.1.7.

### Fixed

- `/eic find` and mailing items to your own characters now ignore letter case for
  accented and non-Latin letters.

## [1.6.2] - 2026-10-12

Compatibility release for patch 12.1.5.

## [1.6.1] - 2026-10-04

### Changed

- Localization groundwork.

## [1.6.0] - 2026-08-31

### Added

- **Item search in chat**: `/eic find <name or item link>` looks up your counts without
  hovering anything. Type part of a name (or shift-click an item into the command) and
  every match prints with its full where-is-it breakdown, every alt named, plus a
  separate `on auction` count when you have listings.

## [1.5.0] - 2026-08-19

### Added

- **Auction house purchases and cancelled listings** now count while their mail is on
  the way: buying anything at the auction house or cancelling one of your own listings 
  shows the goods as `mail` from the moment the purchase actually goes through until you 
  collect them.

## [1.4.1] - 2026-08-12

Compatibility release for patch 12.1.0.

## [1.4.0] - 2026-08-09

### Added

- Items in the **mail** are now counted: your mailbox is snapshotted whenever you open
  it, shows as a `mail` entry in every location breakdown, and — unlike auction
  listings — is part of `Total items owned`. Counts update live while you loot mail.
- Mailing items to **your own characters** credits them to the recipient immediately:
  from the moment the send succeeds, the items count under the recipient's name, and
  the recipient's own tooltips show them as `mail` until collected. The credit is
  replaced by the real inbox contents the next time that character opens a mailbox,
  and expires on its own after 31 days (unclaimed mail auto-returns at 30).
- A stranger's **Cash-on-Delivery** package is not counted until you pay for it; COD
  mail between your own characters counts throughout.
- New *Mail* location setting.
- The Characters page's scan-age line now includes `mail`.

## [1.3.0] - 2026-07-21

### Added

- Recipe tooltips now also count the **item the recipe crafts**: below the recipe's own
  count, a `Crafted items` line shows the product's total with its normal per-quality /
  per-item-level breakdown — the number you're usually after when hovering a recipe. A
  new option (*Crafted item on recipes*) shows it always, only while the modifier key is
  held, or never.
- Items you have listed on the **auction house** now show as their own `On auction`
  line with the full per-quality / per-item-level breakdown (snapshot taken while the
  auction house is open). Listings are kept **separate from `Total items owned`** — a
  listed item is only yours if the listing doesn't sell — and the line only appears
  when you actually have listings. New options: an *On auction* location tri-state
  (always / only while the modifier key is held / never) and an *Include alts'
  auctions* checkbox, off by default since another character's listings only update
  when that character visits the auction house.

## [1.2.0] - 2026-07-06

### Changed

- The modifier key now defaults to **Alt** on new installs — Shift doubles as the game's
  compare-items key, so a Shift-gated setting would flip on every gear comparison.
  Existing installs keep whichever key they had selected.
- Holding or releasing the modifier key now also updates **chat-link popups and compare
  tooltips** in place, not just the main tooltip.

### Fixed

- Reagents and other quality goods: the grand total now always equals the sum of the tier
  rows. Previously, an unrelated item that happened to share the name could inflate the
  total, and — right after login — a tier owned only by another character could be counted
  in the total without its row appearing. A tier whose item data hasn't loaded yet is now
  left out of both and shows up on a later hover instead.
- In the rare case where two different items share both a name and a quality tier, the
  merged row's location breakdown now adds up to the row's count.
- Hardened tooltip handling: secure tooltips are never touched, and item tooltips that
  arrive without a full item link no longer risk an error.

## [1.1.1] - 2026-06-17

### Fixed

- Under certain conditions, equipped items could be missing from the counts until you
  changed gear or reloaded. They now appear reliably.

## [1.1.0] - 2026-06-17

### Added

- Counts now include items you have **equipped** — worn gear plus profession, cooking, and
  fishing tools and accessories.
- An **Equipped items** location setting, plus an **Include in count for alts** checkbox
  to fold your other characters' worn gear into their per-character totals.

## [1.0.1] - 2026-06-16

Compatibility release for **Midnight, patch 12.0.7** (retail).

### Changed

- Updated the supported game version to patch 12.0.7.

## [1.0.0] - 2026-06-13

Initial public release. For **Midnight, patch 12.0.5** (retail).

### Added

- Tooltip section showing how many of an item you own, split by **item level** and
  **crafting-quality rank** — so crafted R1–R5 gear (the same item at different item
  levels) is never ambiguous.
- Counts from your **bags** (live), **character bank** and **warband bank** (snapshot taken
  while a bank is open), and **all other scanned characters** (account-wide). Everything
  persists between sessions, so bank and alt counts show up anywhere — even at the mailbox.
- Per-count **location breakdown** (`bags · bank · warband · alts`), with the long tail of
  alts collapsing into a single `+N alts` entry.
- **Upgrade-track badge** (e.g. `H 2/6`) for dropped gear, and **combined per-tier rows**
  for reagents and other quality goods.
- **Options panel** (`/eic`): show each source always / only while a modifier key is held /
  never; compact-tooltip modes; alt-detail modes; bank + warband merge; hide-when-zero.
- **Characters page**: per-character hide and delete, with a scan-age indicator.
- **Live tooltip refresh** — holding or releasing the modifier key over an open tooltip
  updates the counts in place.

[1.7.2]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.7.2
[1.7.1]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.7.1
[1.7.0]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.7.0
[1.6.3]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.6.3
[1.6.2]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.6.2
[1.6.1]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.6.1
[1.6.0]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.6.0
[1.5.0]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.5.0
[1.4.1]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.4.1
[1.4.0]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.4.0
[1.3.0]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.3.0
[1.2.0]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.2.0
[1.1.1]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.1.1
[1.1.0]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.1.0
[1.0.1]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.0.1
[1.0.0]: https://github.com/BusNumber/ExactItemCount/releases/tag/v1.0.0
