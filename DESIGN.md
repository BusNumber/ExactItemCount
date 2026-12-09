# Exact Item Count — Design Notes

This document explains **what** the addon shows and **why**: the display rules, the
decisions behind them, and the alternatives that were considered and rejected. If you're
about to change behavior, check here first — several "obvious simplifications" are
addressed below.

It deliberately does not describe how the code talks to the game. Event handling, API
quirks and the guards around them are documented in comments next to the code they
explain, and the workflow for changing the addon is in
[CONTRIBUTING.md](CONTRIBUTING.md).

## The core data fact

Everything in this addon rests on how quality is encoded for different item families:

- **Crafted gear**: the R1–R5 crafting qualities are the **same itemID at different item
  levels** — quality is a bonus-ID modifier that changes ilvl. A plain per-itemID count
  of "2" when you hold two R4s is ambiguous: you can't tell whether those are the R5s
  you're about to craft or a different rank. So gear variants are discriminated **by
  item level**.
- **Reagents** (gathered or crafted): each quality tier is a **distinct itemID**. Tiers
  already count separately; the work goes the other way — joining the siblings back
  together under one shared total and labeling each tier's star.

## Game versions

The addon runs in Retail and in WoW: Forever from one set of files, and everything in
this document holds in both. Forever differs as follows; each difference is stated here
once, and the sections below point back instead of repeating it.

- **No crafting ranks, reagent tiers or upgrade tracks.** Everything that isn't gear is
  a [plain item](#plain-items), and a piece of gear exists at a single item level. A
  gear breakdown of one row would only repeat its lead line, so in Forever the rows
  show only when there are two or more: owned at two item levels, or owned at one and
  hovered at another. The rule is the row count, not the game's item data, so rows come
  back by themselves if item-level variants ever appear. Retail keeps every row, single
  ones included.
- **Characters have a first name and a surname, and no realm.** The location suffix and
  `/eic find` name an alt by first name only; the Characters page shows the full name.
  Two characters sharing a first name merge in the suffix, exactly as same-named
  characters on two realms do in Retail.
- **Only characters on the current ruleset count.** Nothing can be mailed from one
  ruleset to another, so an item held there can never reach this character; counting it
  would answer "how many do I own" with items that are out of reach for good. A
  character on a different ruleset is left out of the tooltip, of `On auction` and of
  `/eic find` alike, and the Characters page lists it with an `(other ruleset)` tag so
  its absence is explained. A character whose ruleset is not known counts: the doubt is
  resolved toward showing an item, never toward hiding one.
- **The keyring is part of the bags.** A key counts under `bags`.
- **The shared bank is the account bank.** Its contents count under an `account N`
  token, in the warband token's place. The two settings that exist for the warband bank
  (its *Locations* entry and the bank-merge choice) are not shown and stay at their
  defaults: always counted, never merged.

Considered and rejected:

- **A separate Forever edition.** The two games share every rule but the differences
  above, and two copies of the counting and rendering code is how they would start to
  disagree.
- **The ruleset as part of a character's identity.** A character can move to another
  ruleset and keep its name, which would leave its old entry behind as a second
  character. The ruleset is recorded beside the character instead, and refreshed each
  time it logs in.
- **Reworded shared-bank settings for Forever.** Whether a Forever character has an
  account bank at all is the game's call, and two more controls with their own wording
  are clutter when it does not. Whatever that bank holds is counted regardless, so not
  showing the settings never hides an item.
- **Full names in the suffix.** A suffix is one tooltip line, and a surname rarely
  tells two of your own characters apart; the Characters page is where it matters.

## Rules that hold everywhere

A change anywhere in the code can break one of these without obviously touching the
feature it belongs to. The headless test suite enforces the numeric ones; the rest are
protected only by this list.

**Counts**

- **Every lead line equals the sum of the rows under it**, under every filter, modifier
  and item-cache state, and **every location suffix sums exactly to its line's count**.
  This is guaranteed where the counts are aggregated, never patched up in the renderer.
- **Three scopes, never combined**: what you own (`Total items owned`), what you have
  listed (`On auction`), and a recipe's crafted product (`Crafted items`). Each lead
  line is its own scope with its own sum.
- **`Total items owned` means unconditional ownership.** Mail passes that test; auction
  listings do not (see [On auction](#on-auction)). No setting may change what the
  headline number means.
- **All or nothing.** A filtered-out source, or a quality sibling whose tier cannot be
  resolved, contributes neither a row nor a share of any total.
- **Zero is shown only where it is the answer**: the grand total, and the hovered
  variant's own row. `On auction` never renders at zero.

**Data**

- **The stored data stays complete; settings filter display only.** Every setting is
  instantly reversible without a rescan, and the filter is applied at the single place
  the stores are iterated, so no rendering path can bypass it.
- **A scan never replaces a snapshot it cannot read in full.** A bank that is out of
  reach, a partial auction result or a truncated inbox keeps what was stored; a complete
  *empty* result is real and does replace it.
- **Snapshots are swapped whole, and views are built fresh per hover.** No incremental
  bookkeeping, no cache of aggregated views.
- **In-transit credits fail toward "not recorded".** An ambiguous signal may only shrink
  a credit, and the next full inbox scan supersedes them all (see [Mail](#mail)).
- **A listing counts only until its time is up.** Past that it is skipped where the
  stores are iterated, and the stored snapshot is left whole. One whose remaining time
  is not known stays until the longest listing the game offers has passed since the
  listings were last seen: a listing can overstay, never leave early (see
  [On auction](#on-auction)).
- **Stored data is language-free and rebuildable**; `settings` is the only real user
  data (see [Versioning policy](#versioning-policy)).
- **In Forever, a character on another ruleset counts nowhere**, and one whose ruleset
  is unknown counts everywhere (see [Game versions](#game-versions)).

**Display**

- **Fixed order, highlight-only hover marking.** The section never reshuffles based on
  what is hovered (see [Ordering and hover marking](#ordering-and-hover-marking)).
- **Rows are per variant, never per location**, and each is a single left-aligned line.
- **Gear means "has an equip slot"**, not an item class and not "has an item level".
- **The current character's bags always count** and have no setting. Other characters
  are a name plus one combined number.
- **A chat line names its item without a quality mark.** Its count is everything under
  that name (every quality, rank and item level), so the name must not single one out;
  the split is the tooltip's job (see
  [The `/eic find` chat command](#the-eic-find-chat-command)).
- **Silent and read-only.** The addon prints to chat only in reply to a typed `/eic`
  command, opens no windows of its own, and calls nothing protected, so it cannot taint
  Blizzard's UI. (Midnight's "Secret Values" restrict unit data on tainted paths, not
  bag or container reads, so they do not affect it.)

**Code**

- **Data and presentation stay split**: the data layer holds no display text, the
  tooltip layer reads only through the data layer's seams, and the settings layer knows
  nothing about chat (see [Architecture](#architecture)).
- **One of each**: one store iterator, one name-resolution rule, one case-fold rule and
  one aggregate-and-render pipeline serve both the tooltip and `/eic find`. Never add a
  second copy; that is how the two would start to disagree.
- **Every displayed word comes from the string table** (see
  [Localization](#localization)).
- **One codebase for every supported game.** A difference between Retail and Forever is
  a guarded branch inside the existing layers, never a second copy of a scan, a
  renderer or a file. Only the data layer knows which game it is; the other layers ask
  it what this game has (see [Game versions](#game-versions)).

**Considered and rejected**

- A separate Forever edition, the ruleset as part of a character's identity, reworded
  shared-bank settings in Forever, and full names in the suffix
  ([Game versions](#game-versions)).
- Split "you vs alts" totals, and a right-aligned count column
  ([The grand total](#the-grand-total)).
- Translating the upgrade-track badge, or mapping it back to English
  ([Equippable gear](#equippable-gear)).
- Naming the crafted product in the recipe sub-section's lead line
  ([Recipes](#recipes)).
- Merging auction listings into the grand total, even as an option
  ([On auction](#on-auction)).
- A line for ended listings, a setting to keep them showing, and counting them as mail
  ([On auction](#on-auction)).
- A separate checkbox for alts' mail, and a grace window that lets a credit outlive an
  inbox scan ([Mail](#mail)).
- Source-major lines such as `Bags: N` per location
  ([The location suffix](#the-location-suffix)).
- Shift as the default modifier key ([Settings](#settings)).
- A search window, and one `/eic find` line per quality
  ([The `/eic find` chat command](#the-eic-find-chat-command)).
- English phrases as string keys, and locale files that skip themselves on the wrong
  client ([Localization](#localization)).
- Caching aggregated views, and writing migration code
  ([Architecture](#architecture), [Versioning policy](#versioning-policy)).

## What the tooltip shows

### Sources

Counts come from the current character's **bags** (backpack + 4 bags + reagent bag,
live; in Forever the keyring too), the **character bank** and **warband (account) bank**
(snapshots taken while the bank is open), the character's **equipped** items (worn gear
plus profession/cooking/fishing tools & accessories, rescanned on every equipment
change), the character's
**mailbox** (snapshot taken while the mailbox is open, plus in-transit credits for mail
sent to your own characters — see [Mail](#mail)), and **alts** (every character the
addon has scanned, bags + bank + equipped + mail combined per alt; in Forever, those on
the current ruleset — see [Game versions](#game-versions)). Everything persists
in the `ExactItemCountDB` SavedVariable, so bank, equipped, mail, and alt data survive
relogs.

The DB always stays complete; the settings layer filters **display only**. That makes
every setting instantly reversible — no rescan is needed to undo a filter.

The section is appended under Blizzard's standard lines, on every item tooltip.

### The grand total

There is **one grand total** that always equals the sum of everything displayed below
it — never split "you vs alts" totals. The invariant lives in the data layer, where the
counts are aggregated, not in the renderer, so no rendering path can break it.

`Total items owned: N` is always shown (including `0`) as a single **left-aligned**
line with the count inline after the label. `AddDoubleLine`'s right column is avoided
deliberately: its position drifts with whatever Blizzard or addon line happens to set
the tooltip's width.

### Equippable gear

Weapons, armor, **and profession tools/accessories** always get a per-ilvl breakdown —
all gear has an item level worth showing, *including* plain dropped pieces (their ilvl
is in Blizzard's tooltip). Forever is the one exception: a breakdown that would be a
single row is not shown there (see [Game versions](#game-versions)). One row per ilvl,
**highest first**, reading `<ilvl> <star>: <count> (<locations>)`:

- **ilvl leads, the rank star trails as a badge** — crest brackets mean the same
  crafting rank legitimately exists at far-apart ilvls, so rank alone doesn't even sort
  gear. The order matches the game's own name-then-quality-icon convention.
- The star stays on combat gear (recraft signal: a low-bracket R5 is maxed, an R4
  isn't) and is the label players may actually read on profession tools.
- Dropped gear on an **upgrade track** reads `<ilvl> (H 1/6): N` — the first character
  of the track name plus upgrade progress
  (Explorer/Adventurer/Veteran/Champion/Hero/Myth → E/A/V/C/H/M, unique in English). The
  badge is *not* a translated label: the track has no structured API, so the only thing
  the addon ever sees is Blizzard's already-localized track string, and the glyph is
  simply its first character. On a non-English client the letter is therefore that
  locale's first character, and its uniqueness across tracks is **not** guaranteed — a
  same-first-letter collision between two tracks is possible and accepted. The rest of
  the addon's text comes from its own string table (see [Localization](#localization));
  this one badge is deliberately left as a glyph derived from Blizzard's string rather
  than translated or mapped to English (mapping back would need a per-locale name table,
  since the English name is never available to us). Tracks and crafting ranks never
  co-occur: crafted gear is recrafted, not upgraded.
- Trackless plain gear rows read `ilvl X: N`.

The hovered item's own rank/ilvl is always listed even if owned 0 — but only while the
grand total is above zero (you own the item at some *other* ilvl/rank); a zero total
collapses the whole section to one line, see [Zero totals](#zero-totals) below. That row
is gold with a white count, the rest dim gray. The synthetic owned-0 row has no
locations, so it carries no suffix.

### Quality goods (reagents, crafted consumables)

Each tier is a distinct itemID under one shared **name**, so the count is combined
across name-siblings into one total with **one row per tier** below:
`<star>: N (<locations>)`. The star icon alone is the row label — reagents have no
meaningful ilvl — and the colon carries the label color, because atlas markup ignores
surrounding color codes.

Tier order is **fixed best-first** (gold before silver), so the section is identical
whichever sibling is hovered; only the emphasis moves — hovered tier gold/white (shown
even at 0), the rest dim.

Membership in the name join requires the sibling's tier to **resolve at render time**: a
name-matched itemID whose quality can't be resolved contributes neither a row nor a
share of the total (the same all-or-nothing rule filtered-out sources follow), so the
grand total equals the sum of the rows whatever the item cache holds. The tier is read
from the sibling's stored link, or from the item itself where no link was stored. That
drops two kinds of id: an unrelated same-name item — duplicate item names exist across
expansions, and a non-quality namesake must not inflate a reagent's total — and,
transiently, a genuine sibling owned only by an alt whose item data this session hasn't
loaded yet. For the latter the addon asks the client to load that item's data (once per
session per item) so a later hover includes it; the hovered item itself is always a
member, its tier having just resolved from the hovered link (or from the item itself,
for a hover that carries no link). In the rare event two itemIDs share both name and
tier, they merge into one row — counts **and** location sources, so every suffix still
sums to its row.

### Plain items

Food, recipes, lumber, sparks, treatises etc. have neither quality nor item level in
Blizzard's tooltip, so they collapse to just the total, with the location suffix
attached directly to it: `Total items owned: 5 (bags 1 · warband 3 · Liara 1)`.
(Recipes then append a second sub-section for their crafted product — see
[Recipes](#recipes).)

Detection: non-equippable with no crafting/reagent quality.
Many of these carry a hidden internal ilvl in the API (e.g. sparks); it is never
displayed — the equip-loc gate, not the ilvl's existence, decides whether ilvl is
meaningful.

### Recipes

A recipe is itself a plain item, and its own count renders exactly as above — that
count still matters (a BoE world-drop recipe parked on an alt or in the warband bank).
But the count a recipe hover is usually really asking about is the **crafted
product's** ("do I need to craft more of these?"), so a second sub-section follows,
built from the product link Blizzard embeds in every recipe tooltip:

```
Total items owned: 1 (bags 1)
Crafted items: 12 (bags 4 · Liara 8)
  <gold star>: 8 (Liara 8)
  <silver star>: 4 (bags 4)
```

- **Recipe first, product second** — the hovered item leads, so `Total items owned`
  keeps meaning the thing under the cursor, and the order matches Blizzard's own
  recipe-tooltip layout (recipe info above the embedded product).
- The product lead is the **constant label `Crafted items:`**, deliberately not the
  product's name: the name is already on screen in Blizzard's embedded product
  tooltip, and a constant label needs no name resolution — no fallback path, no
  behavior to define when a name can't resolve.
- The product's counts and rows come from the **same aggregate + render pipeline** as
  a direct hover of the product (the shared helpers in `Tooltip.lua`), including the
  all-or-nothing sibling rule — but with **no hovered variant**: nothing in the
  product block is under the cursor, so no gold row and no synthetic owned-0 row.
  Each lead line is its own invariant scope — `Crafted items` equals the sum of the
  product rows below it — and the two sub-sections' numbers are never combined into
  one figure.
- **Gating**: the product sub-section renders only when the hovered item's **item
  class is Recipe** — a tooltip that merely carries some other item's link never gets
  one. `recipeProductMode` (a tri-state, see [Settings](#settings)) gates
  the product sub-section only; the recipe's own line is never gated by it.
- A cold-cache product (its quality tier unresolvable at hover time) degrades to a
  plain `Crafted items: N` without the tier join and self-heals on a later hover —
  the same failure mode and recovery the hovered path has.
- `hideZero` applies **per sub-section**: a zero recipe count drops just the recipe
  line (an unowned dropped recipe crafting an owned product shows only the
  `Crafted items` block), a zero product count drops just the product block, and when
  both drop nothing renders — not even the spacer.
- A chat-linked recipe usually carries the recipe's **own** link, so no product link is
  in hand and the popup legitimately shows the recipe-only section.

### On auction

Active auction-house listings are counted, but **never into the grand total**: the test
for `Total items owned` is *unconditional* ownership — bags, banks, worn gear and alts
stay yours unless you act — and a listed item is yours only if the listing *fails*. Its
expected outcome (it sells) removes it, and it can vanish through **other players'**
actions while you're offline, unlike every other snapshot, which goes stale only through
your own. Merged in, that would silently inflate "owned"; instead listings render as
their own sub-section, placed between the hovered item's section and a recipe's
`Crafted items` block so the two hovered-item scopes stay adjacent:

```
Total items owned: 2 (bags 2)
  645 <star4>: 2 (bags 2)
On auction: 3 (yours 1 · Liara 2)
  658 <star5>: 1 (yours 1)
  645 <star4>: 2 (Liara 2)
```

- The sub-section is built by the **same aggregate + render pipeline** through an
  auction-only mode of the one store iterator (see [Architecture](#architecture)), so
  its invariant holds by the same construction: `On auction` equals the sum of the rows
  below it and every suffix sums to its row — its own scope, never combined with the
  owned numbers. Unlike the `Crafted items` block (a *different* item, rendered wholly
  unhovered), this block contains the hovered item itself, so the gold/white **hover
  marking applies**: a row matching the hovered variant renders gold, exactly like the
  main section's (see [Ordering and hover marking](#ordering-and-hover-marking)), and —
  being the same variant — it borrows the hovered tooltip's upgrade-track badge through
  the standard fallback. What does **not** carry over is the synthetic owned-0 row: only
  actual listings may appear here (non-zero-only throughout), so a hovered variant with
  no listings simply isn't in the block and nothing in it turns gold.
- **Rendered only when the count is non-zero** — deliberately stricter than `hideZero`,
  which never interacts with it: a zero *owned* total is the answer being asked for,
  but zero listings is the norm for nearly every item, and an ever-present
  `On auction: 0` would be pure noise.
- The location suffix renders **only while alts can appear in it** (`altAuctions` on
  and the *Other characters* tri-state passing). Restricted to the current character,
  every suffix would be a constant `(yours N)` restating its line's count — zero
  information — so the suffixes drop wholesale; "a no-suffix line never needs
  interpreting" still holds, because the scope then has exactly one possible location
  and the lead names it. With alts included, the own-listings token is **`yours N`** —
  the one place the current character isn't a bare place-word: the place is already in
  the lead, and `yours` exists to contrast with the named alts beside it. It sits at
  the suffix base color (nothing listed is "in hand", so no bags-style brightness).
  Note the gate is *can appear*, not *do appear*: with alts included but hidden or
  holding no listings, `(yours N)` still renders — its presence then says "and no
  other character has any".
- **Alts' listings are opt-in** (`altAuctions` checkbox, default **off**): an alt's
  auction snapshot is the stalest data the addon holds — its listings sell while you're
  offline, and until their time runs out only that alt's next AH visit corrects the
  count — so the default section is the current character only. When enabled, alts
  still follow the *Other characters* tri-state and the hidden-character flags.
- **Sold (uncollected) listings are excluded** by status — the item is gone, the
  proceeds arrive as gold via mail; an absent status field never drops a listing.
  A cancelled listing returns through the mailbox and drops off the count at the next
  refresh of your listings.
- **A listing counts only until its time is up.** By then it has either sold or come
  back by mail, and in both cases nothing is listed any more, so it leaves `On auction`
  at that moment instead of waiting for the next AH visit. The addon cannot tell which
  of the two happened, so the item is moved nowhere: one that came back counts as
  `mail` once that character has opened a mailbox. Listings of one item at one item
  level leave together, when the last of them runs out, and a listing whose remaining
  time is not known stays until the longest listing the game offers has passed since
  the listings were last seen — a listing can overstay, never leave early.
- Listings carry **no upgrade track** (no readable tooltip data at the AH), so gear
  rows fall back to the trackless `ilvl X:` form — except a row matching the hovered
  variant, which borrows the hovered tooltip's own track badge (it *is* the same
  variant); rank stars still resolve from the stored links.
- **Merging listings into the grand total — or a setting to do so — is rejected**: it
  would be the first setting to change the *meaning* of the headline number rather
  than its visibility, making every screenshot and bug report ambiguous. The
  `auctionsMode` tri-state controls visibility only; since the data store is identical
  either way, a merge mode could still be added later without schema changes if real
  demand appears. (A separate auction iterator was likewise rejected — the
  auction scope reuses the one store iterator's handling of alts, which must never drift
  into two copies.)
- **A line for ended listings, or a setting for them, is rejected** too. An
  `Auction ended: N` line could only mean "sold, or waiting in your mail": a maybe, in
  a section where every other number is a count. A setting to keep ended listings
  showing would have one useful position, because the other shows listings that no
  longer exist. And counting an ended listing as `mail` would be wrong every time it
  sold, inside the one total that must never guess.
- The `Crafted items` block keeps meaning *owned* product only; a product-listings
  line on recipes is a possible future refinement, deliberately not implied here.

### Mail

Items in the mail are counted — and, unlike auction listings, they fold **into the
grand total**: the test is the same *unconditional ownership* the total is built on,
and mailbox contents pass it — nothing moves without your own action (collecting), and
even the 30-day auto-return only shuffles the item between your own characters'
mailboxes. So there is no separate sub-section; own mail is one `mail N` token in the
location suffix, and an alt's mail folds into its combined per-alt number like its
bags and bank.

Two kinds of data feed the one number:

- **The inbox snapshot** — taken while the mailbox is open, wholesale per scan, never
  incremental: mail can vanish with no "taken" event (a recipient can delete a mail
  with attachments; returns and COD refusals move items silently), so reconciliation
  beats bookkeeping. The snapshot is retaken as each mail is consumed, so counts shrink
  live during Open All.
- **In-transit credits** — when you mail items to one of your own scanned characters,
  a successful send adds a timestamped batch of the attachments to the **recipient's**
  entry: the sender immediately sees the goods under the recipient's name ("it's in
  Liara's hands now"), and the recipient's own sessions show them as `mail` before
  collection. This is the one code path that writes into *another* character's data —
  consistent with the stored data being the single source of truth; an entry never
  cares which session wrote it. Credits are **optimistic display data**, never merged
  into the authoritative inbox snapshot: they are superseded wholesale by that
  character's next full inbox scan (the inbox then reflects reality — uncollected sends
  are in it, collected ones are in bags), and pruned after **31 days**, since mail
  auto-returns at 30 the game guarantees the batch has moved by then. The prune is the
  only healer a credit has when its recipient never opens a mailbox with the addon
  running (played on another PC, or parked). Only a recipient that resolves to one of
  your scanned characters is credited (a bare name means your own realm, a typed realm
  is matched in its normalized form, and letter case is ignored, accented and non-Latin
  letters included; in Forever the full name is matched, first name and surname joined
  by a space or a hyphen, and a first name alone resolves to nobody) — mail to anyone
  else is a gift leaving your ownership, correctly counted nowhere.

**Auction-house mail** uses the same credits. Buying from the auction house and
cancelling one of your own listings both put goods in transit by mail, so each
**finalized** transaction adds the same kind of batch to the **current character's own**
credits:

- A commodity purchase (stackable goods) is credited with the *requested* quantity when
  the purchase succeeds, then corrected to the **actual fill** by the game's "you won"
  notice. That notice can only ever shrink a credit; it never creates or grows one.
- An item buyout is credited as one item when the buyout completes. A plain bid never
  credits anything.
- A cancelled listing is credited when the game confirms the cancellation or, where
  that confirmation cannot be trusted, when the listing has gone from a complete refresh
  of your listings (a cancelled stack returns by mail either way).

In every case the first step only records *intent*, and a credit is written only once
the game reports the transaction as final. One that never finalizes (failed, quote gone,
walked away, auction house closed mid-flight) credits nothing: crediting degrades to
"not recorded", never to a wrong count. From there the batch is an ordinary credit —
same supersede, same prune, same `mail` token.

**COD rule**: a Cash-on-Delivery package from a stranger is *not* yours until paid —
its attachments are skipped — unless the sender is one of your own scanned characters
(your own goods moving between alts stay owned throughout). Attached gold is always
ignored: gold is not an item.

Accepted staleness, all bounded:

- Mail collected on another PC leaves this PC's credit standing until that character
  next opens a mailbox here or the 31-day prune fires (the same SavedVariables
  limitation every snapshot has).
- An inbox of more than 100 messages cannot be read in full, which blocks both the
  snapshot swap and the clearing of credits until the game has fetched the rest. Heavy
  auction-house users, exactly whom the purchase credits serve, are the players most
  likely to run such inboxes.
- A mailbox opened after an auction-house purchase but **before** its mail is delivered
  supersedes the credit early — the goods vanish from the counts until the next mailbox
  visit after delivery. This is deliberate: any grace window that let a credit outlive
  an inbox scan could double-count the delivered stack inside one `mail` token, and a
  brief undercount heals where an inflated "owned" misleads.
- A freshly cancelled auction listing returned by mail can briefly show under both
  `On auction` (the stale listings snapshot) and `mail`; so can one that ran out while
  its remaining time was not known. The two scopes never mix in one number, a cancel
  triggers a refresh of your listings so its case usually heals immediately, and the
  next auction-house visit heals the rest.
- A listing that ran out unsold is counted nowhere from its end time until that
  character next opens a mailbox: it has left `On auction`, and the returned item is
  not known to be in the mail until the inbox is read. An undercount, which the
  mailbox visit heals.
- A commodity credit's *quantity* starts as the requested amount. A partial fill whose
  "you won" notice never arrives overcounts until the next inbox scan; and the notice
  names the item only by its display name, which quality tiers share, so back-to-back
  purchases of two tiers can cross-talk. Every ambiguous path only ever *shrinks* a
  credit, so those miscounts are undercounts the inbox scan heals.

The `mailMode` tri-state gates the **current character's** mail share only, like the
equipped tri-state; there is deliberately **no** altMail checkbox — an alt's mail is
ordinary countable inventory, unlike worn gear, so its only gates are the *Other
characters* tri-state and the hidden-character flags.

### The location suffix

The total line and each breakdown row carry a dimmed per-location split:
`645 <star>: 3 (bags 2 · bank 1 · warband 3 · equipped 1 · Liara 1)`.

- Fixed order `bags · bank · warband · equipped · mail · alts`, with alts sorted
  **count descending**. Zero-count locations are omitted. In Forever `account` stands
  where `warband` does.
- Shown whenever the count is above zero, **including single-location** (`(bags 3)`) —
  a no-suffix line never needs interpreting.
- The whole `bags <n>` token renders one step brighter than the rest of the suffix, so
  "how many on me right now" is one glance and *no bright token* reads as "none on
  you". It stays below the row's primary count. Emphasis ladder: white count > dim row
  text > bags token > suffix base (hexes in `Tooltip.lua`).
- The `equipped <n>` token (the character's **own** worn gear) sits at the suffix base
  like bank/warband — only `bags` gets the brighter "on me right now" emphasis, since
  that token specifically flags loose, grab-and-use inventory; worn gear is a distinct
  category. Alts' worn gear is not a separate token: it folds into the alt's combined
  name+count, gated by the `altEquipped` checkbox (see [Settings](#settings)).
- The `mail <n>` token (the character's **own** mailbox plus its uncollected in-transit
  sends, summed — see [Mail](#mail)) likewise sits at the suffix base: nothing in a
  mailbox is "in hand". Alts' mail is not a separate token either; it folds into their
  name+count unconditionally.
- Bare `bags`/`bank`/`equipped`/`mail` always mean the character you're on. Alts are
  **name + count only** (`Liara 140`), realm stripped — same-named alts across realms
  merge in display; the DB key keeps the realm. In Forever it is the surname that is
  stripped. (The `On auction` sub-section's suffix
  has its own two-token vocabulary — `yours` + alt names — see
  [On auction](#on-auction).)
- **Source-major lines** (`Bags: N` per location, the way inventory addons usually
  render it) are rejected: they re-ambiguate the per-variant counts this addon exists
  to split.
- **Alt detail is Top-N by count** (`altsDetail`/`altsTopN`, default top 2): the three
  fixed tokens always show, the top N alts are named, and the remainder collapses into
  one dim `+4 alts 22` token whose count keeps every suffix summing exactly to its
  line's count. A tail of exactly one alt is named instead of collapsed (`+1 alts 3`
  saves nothing over the name and says less); the cut point is as stable as the
  count-desc sort. Alternative modes: every alt named, or a single `alts 22` total
  token.
- Bank + warband can render as one combined `banks N` token (`bankMerge`, optionally
  modifier-gated); merging only happens when **both** are present — a lone token never
  merges. Retail only.

### Ordering and hover marking

Ordering is always **fixed best-first with highlight-only hover marking** — the section
never reshuffles based on which sibling or variant you hover; the gold/white emphasis
alone moves.

### Zero totals

A zero total collapses the section to just `Total items owned: 0` — no breakdown rows,
no tier split: a zero total implies every variant is zero. The "hovered variant shown
even at 0" rule applies only while the total is above zero (an unowned R5 row beside
owned R4s; a 0-gold tier beside owned silver). The `hideZero` setting (off by default)
drops the zero-total section entirely, leaving no stray blank line. On recipes, the two
sub-sections follow these rules independently (see [Recipes](#recipes)); the `On
auction` sub-section follows its own stricter non-zero-only rule instead (see [On
auction](#on-auction)). The whole section — spacer included — disappears only when every
sub-section is dropped.

### Where the section appears and live updates

The section is appended under Blizzard's standard lines on **every** item tooltip, not
just the main hover tooltip: the comparison tooltips, the chat-link popup, quest-reward
tooltips and other addons' item tooltips all get it. That is deliberate — counts are as
useful on a linked item as on a bag hover. Secure tooltips are the one exception and are
never touched.

Holding or releasing the modifier key updates an open tooltip **in place**: the section
is rebuilt, never appended a second time. This covers the main tooltip, the chat-link
popup and the two comparison tooltips; any other frame keeps the key state it had when
it opened. One accepted limit: the game does not report modifier changes while a text
box has keyboard focus, so a tooltip left open while typing in chat keeps its state
until the key is next pressed outside a text field.

## Settings

The panel (Options → AddOns → Exact Item Count, or `/eic`) is account-wide, stored in
`ExactItemCountDB.settings`, and **display-only by design** — scans never change with
settings.

- **Locations**: the current character's bags are **always counted** — no setting; it's
  the one source whose absence would make every tooltip lie about what's in hand. Bank /
  Warband bank / Equipped items / Mail / Other characters are each one tri-state:
  *Always show* / *Only while \[modifier\] held* / *Never*. A gated-off source is
  excluded from **all** displayed numbers (grand total, rows, suffix), so the
  total-equals-sum invariant survives any combination. *Equipped items* gates only the
  **current** character's worn gear; a separate **Include in count for alts** checkbox
  (`altEquipped`, on by default), shown as an indented sub-item under the *Equipped
  items* dropdown and always enabled (it governs alts, not this character's own equipped
  setting), gates whether alts' worn gear folds into their per-alt total. (A boolean,
  not a tri-state: alts have no per-source suffix tokens to modifier-gate, so the only
  meaningful choice is in/out.) *Mail* (`mailMode`, default always) likewise gates only
  the **current** character's mailbox share, with deliberately no alt checkbox (see
  [Mail](#mail)). *On auction* (`auctionsMode`, default always) is the sixth entry — a
  tri-state like the rest, but it gates the separate `On auction` sub-section rather
  than a share of the total (listings are never part of the owned numbers; see
  [On auction](#on-auction)); its **Include alts' auctions** sub-checkbox
  (`altAuctions`, default **off**) nests under it the same way. Unlike `altEquipped`,
  this one is a strict sub-gate of its parent (with the sub-section on *Never* it can
  change nothing), so it reads disabled then, the way the Top-N slider follows its
  detail mode. In Forever the *Warband bank* entry is not shown (see
  [Game versions](#game-versions)).
- **Compact tooltip**: modifier key (Alt default / Shift / Ctrl — Alt because Shift
  doubles as the game's compare-items key, which would flip Shift-gated sources on every
  gear comparison; the default only reaches **fresh installs**, and an existing install
  keeps its stored choice); the location suffix and the breakdown rows can each
  independently be *Always show* or *only-while-held*; alts detail mode with a *List all
  while key is held* checkbox (`altsExpandKey`, default off) that promotes any detail
  mode to every-alt-named while the key is down — it reads as checked **and disabled**
  while the mode is already *All*; the Top-N slider is likewise disabled unless *Top N*
  is the selected mode; the crafted-product sub-section on recipe tooltips is its own
  tri-state (`recipeProductMode`: *Always show* / *Only while held* / *Never*, default
  always — a tri-state like the sources, since "only while held" keeps the game's
  longest tooltips compact on demand); bank/warband suffix merging (Retail only);
  hide-at-zero ("Hide when total is 0").
- **Labels that name the modifier key**: a dropdown choice such as "Only while Shift is
  held" picks up a changed key the next time that dropdown opens, so a *closed* dropdown
  keeps showing the old key name until then — known, accepted. A checkbox's name is
  fixed once the panel is built, which is why the list-all checkbox says a generic "key"
  instead of naming the modifier.
- Modifier state is read live on every render, and an open tooltip updates in place when
  the key changes (see [Where the section appears and live
  updates](#where-the-section-appears-and-live-updates)).
- **Characters page**: every scanned char under its full name — `Name-Realm`, or first
  name and surname in Forever (the one place same-named characters are
  distinguishable) — with one on another ruleset tagged `(other ruleset)`, current char
  marked and sorted first, scan-age per
  snapshot (`bags 2h ago · bank never`), an eye toggling the account-wide `hiddenChars`
  flag (present on the current char's row too — it controls visibility in *other*
  characters' sessions), and a delete button (confirmation popup; never on the current
  character) that drops the char's cached data. A hidden character's row grays out, name
  and eye alike, so hidden rows read at a glance.

## The `/eic find` chat command

The tooltip answers "how many do I own" only with the item (or a chat link) in hand.
`/eic find <name or item link>` answers it from nothing but a name — a chat-printed
search over the same DB, the deliberately lightweight take on the perennial "where is
my X" search-window ask (a window would be the opposite of light-by-design; this
command is the honest test of whether one is ever warranted). With the `/eic locale`
testing command (see [Localization](#localization)) it is the addon's only chat output,
both printed solely in direct response to a typed command — muteness stays the brand
otherwise.

- **Grammar**: bare `/eic` (or whitespace) opens the options panel, exactly as before;
  `/eic find <query>` runs the search (the keyword is case-insensitive); `/eic locale`
  is the language switch described under [Localization](#localization); anything else
  prints a one-line usage.
- **Exact ask vs. search**: a query containing an item link (the first `|Hitem` link
  wins) is an *exact ask* — it always prints one answer line, including `: 0` (the
  zero-total rule's chat twin; the tooltip pipeline classifies the link, so a quality
  good answers its name-group combined total exactly like its tooltip). Plain text is a
  *search*: case-insensitive plain substring match (Lua magic characters are literal)
  against the resolved name (the item cache first, the stored link's own name as the
  fallback) of every itemID in the DB, so only owned or listed items can ever match. A
  link that fails to resolve degrades to a text search of its bracket name, not a dead
  end.
- **Search scope: everything.** The display tri-states exist to fight tooltip
  clutter, and a typed command is an explicit ask — a `Never`'d bank silently hiding
  the only copy would be exactly the silent-failure trust-killer a counter must avoid
  — so find ignores the bank/warband/equipped/mail/alts modes, `altEquipped`,
  `auctionsMode`, and `altAuctions` alike. Two gates are honored, neither of them a
  display setting: `hiddenChars` (the Characters-page eye; hiding a character is
  data-level intent, not display gating) and, in Forever, the ruleset (a character on
  another one holds nothing that can reach you — see
  [Game versions](#game-versions)). A listing past its end time is not found either:
  that is the data's own rule, the same in every view, not a gate (see
  [On auction](#on-auction)). Chat output is a snapshot — no modifier gating and no
  live update.
- **Output**: a header (`Exact Item Count — 3 matches for "hide":`), then one line per
  match: the item's name as a link (clickable — clicking opens the chat-link popup,
  which already carries the full tooltip section, breakdown rows included), or as
  plain text when no link was ever stored (a listed stack the game supplied no link
  for, seen before that item's data had loaded), then the count and the standard
  location suffix. Suffix options are fixed for chat, never the tooltip's
  modifier-gated ones: suffix always on, every alt named (`altsDetail` forced to
  `"all"` — find *is* the which-alt surface), banks unmerged.
- **The name carries no quality mark.** The game writes a quality's icon into the name
  of its link, and a line's count is everything under the name: every quality of a
  good, every rank and item level of a piece of gear. Left in, the icon would claim
  the whole count for one of them (twelve silver and one gold reading as thirteen
  beside the silver star), so it is taken out of the printed name, on a linked ask's
  answer too. The link behind the name is still one variant's, so the popup opens on
  that variant; the counts in it are the same whichever it is.
- **One line per match** means a quality good's whole name-group is one match: the
  seed id's aggregate joins its tier siblings (the tooltip's own accept predicate),
  owned and listed alike, which are then consumed so the group can't print twice. A
  same-name id *rejected* by the tier predicate — an unrelated cross-expansion
  namesake, or a cold-cache sibling — stays unconsumed and prints its own disjoint
  line: all-or-nothing keeps the totals from double-counting, the popups
  disambiguate, and a rejected cold sibling still gets the cache-priming request so a
  later search heals. The id iteration is sorted, so the lowest matched id seeds a
  group deterministically, and the link behind the name is the seed's, or that of the
  lowest-numbered sibling that has one.
- **One line per quality is rejected.** It answers "how many gold" without a click,
  but it splits the places across lines, leaves the total to be added up by hand, and
  cannot be the rule for gear: a crafted piece exists at several ranks and item
  levels, and a line for each would bury the answer. The total in chat and the split
  one click away is the one rule that holds for every kind of item.
- **Listings**: the search universe is the owned stores **plus** the auction stores —
  an item that is 100% listed must still match (owned-only would answer "no matches"
  while a stack sits on the AH). Per printed line, a dim ` — on auction: N (…)` tail
  is appended only when non-zero (the tooltip's non-zero-only rule); it is its own
  scope with its own suffix, never merged into the owned count — which is why an
  owned `: 0` before a non-zero tail is a legitimate line, and the only way a text
  match can read zero.
- **Guardrails**: plain-text queries need at least 2 characters — a single character
  is never an intentional search, and there is deliberately no letter/number
  requirement (a punctuation-only query just matches nothing, harmlessly, since the
  match is a plain substring). Results sort exact full-name match first, then total
  descending, then name ascending; the top 10 print and the overflow collapses into
  one `…and N more — try a more specific name.` tail line — the biggest stashes
  always show and chat never floods. `hideZero` is deliberately irrelevant here (a
  linked ask's 0 *is* the answer; a text match is never zero-everywhere by
  construction).
- **Echo safety**: the query is reduced to pipe-free plain text before matching or
  echoing (every UI escape stripped, then any surviving pipe; a fully bracketed `[Name]`
  unwraps), so a pasted or mangled link can't corrupt chat rendering or fake a hyperlink
  mid-line. Matching ignores letter case for accented and non-Latin letters too, on any
  client, and the mail recipient match uses the same case rule.

## Localization

Every word the addon displays lives in one string table. `Locale.lua` is the mechanism
and `Locales/enUS.lua` the **base locale**: it defines every key and is what any client
without a translation shows. Only English ships today; the layer exists so that a
translation is one more file (`Locales/xxXX.lua`) plus one TOC line, with no code
changes. [CONTRIBUTING.md](CONTRIBUTING.md) has the translator's steps, and the two
files' header comments document the mechanics.

- **Symbolic keys** (`L.LEAD_TOTAL`), not English-phrase keys. Rewording the English
  never orphans a translation (a phrase key silently falls back to English the moment
  its source text changes), one English word in two roles stays two strings (`bank %d`
  the suffix token vs. `Bank` the panel label; `never` the scan age vs. `Never` the
  dropdown choice), and the panel's sentence-long tooltips stay out of the code. The
  cost — code no longer shows its own wording inline — is what the base file's
  grouping comments are for.
- **Which language is shown**, in priority order: (1) a locale set explicitly, (2) the
  game client's language when a translation for it is registered, (3) enUS. A string a
  translation leaves out falls back to English on its own. The explicit choice is the
  `/eic locale <code>` command — a testing tool, there so a translation can be checked
  on any client (and English forced on a translated one); `/eic locale default` clears
  it, and bare `/eic locale` lists the registered codes.
- **The choice needs a `/reload`, so it is saved.** The options panel's labels are
  registered once, so a live switch would leave them in the old language while the
  tooltips moved on. The choice lives in `settings.locale` (absent by default) and is
  applied at load, before the panel is built; a saved code that is no longer registered
  is dropped, never obeyed.
- **Locale files do not gate themselves on `GetLocale()`.** Saved settings do not exist
  yet while files load, so a file that skipped itself on the wrong client could never
  be chosen afterwards. Instead every locale file — enUS included — just registers its
  table, and the active one is picked centrally.

- **The locale command answers in plain English**, never through the string table: it
  is the way back from a language you cannot read. While there is nothing to choose
  between it also stays out of the usage line and the player-facing docs.
- **Presentation only.** `Tooltip.lua` and `Settings.lua` read the string table;
  `Core.lua` never touches it. The DB, the source tags (`"bags"`, `"mail"`, …) and the
  settings enums are language-free and stay that way, so a SavedVariables file means the
  same thing on every client language.
- **Format strings, not concatenation**, wherever a word meets a value (`"bags %d"`,
  `"+%d alts %d"`, `'%d matches for "%s":'`), so a translation can move the number.
  The game's `string.format` accepts positional arguments (`%2$d`) for reordering;
  stock Lua does not, so the base locale — the one the headless suite runs — sticks to
  plain `%s` / `%d`. A counted noun that inflects gets a singular and a plural key
  picked by `n == 1` (the find header); the client's own plural escape,
  `|4singular:plural;`, also works inside a value.
- **Deliberately not in the table**: the *Exact Item Count* name (one name in every
  language, so screenshots and bug reports stay recognizable), the `/eic` commands
  with their sub-command words (`find`, `locale`), the punctuation gluing segments
  together (parentheses, the
  middle-dot separator, the colon after a label — applied in code, alongside the
  colors), the upgrade-track badge (already Blizzard's localized string), and
  character names. The delete popup's buttons are Blizzard's own `DELETE` / `CANCEL`.
- **A missing key reads back as its own name** (the lookup's last resort), so a typo
  renders as visible text instead of throwing inside a tooltip post-call, where an
  error would cost the whole section. The suite, not the fallback, is what keeps typos
  out: every key the code reads must be defined, and every defined key must be read.
- **No dynamic lookups**: code reads the table only as `L.KEY`, never `L[expr]`, so
  that key check can stay a plain scan of the source.
- **Blizzard's global strings were not swapped in** for any of the addon's own (the
  popup buttons aside): doing so would change today's English casing and wording, and
  the suffix tokens are tuned to stay short on one tooltip line. A translation is free
  to borrow them.
- The TOC's own text localizes separately, through `## Title-xxXX` / `## Notes-xxXX`
  lines.

## Architecture

| File | Layer | Job |
|---|---|---|
| `Locale.lua`, `Locales/enUS.lua` | Strings | The string table and the choice of language. Loads first. |
| `Core.lua` | Data | The saved database, the scans that fill it, and the aggregated views everything else reads. |
| `Tooltip.lua` | Presentation | The tooltip section, live modifier updates, and the `/eic find` chat output (chat is presentation too, and lives here so it reuses the render helpers). |
| `Settings.lua` | Settings | Defaults and sanitizing for the saved settings, the options panel with its Characters page, and the `/eic` command, which hands anything beyond opening the panel to the presentation layer. |
| `tests/` | | A headless LuaJIT suite that loads the real files against stubbed game APIs and asserts the rules in this document. |

`ExactItemCount.toc` loads the files in the order above, and the order matters.

**Keep the data/presentation split.** New data sources go in the data layer; the
presentation layer reads only through the data layer's seams (`ns.Get`, `ns.GetByName`
and their siblings, each documented where it is defined in `Core.lua`); and the data
layer never touches display text. New sources (for example a guild bank) plug in behind
those seams without changing the tooltip layer — equipped items were added exactly this
way: one more snapshot store plus one extra visit in the store iterator.

A few properties of the seams are design decisions rather than implementation details:

- **Views are built fresh per hover.** The stores are tiny; a cache would only buy
  invalidation bugs.
- **Zero-count locations are absent** from every view, so "non-zero only" in the suffix
  holds by construction.
- **The filter is applied in one place**, the single iterator over the stores, which is
  also the only place a character's full `Name-Realm` key is in hand. That is what keeps
  every total equal to the sum of what is displayed under any combination of settings.
- **What has run out is skipped there too**: an in-transit credit past its prune age and
  a listing past its end time never reach a view, whatever the stored data still holds.
- **The auction scope is a mode of that same iterator**, not a second one: the normal
  path never visits auction stores at all, so listings cannot leak into an owned number,
  and the two paths can never drift apart.
- **Where several stacks could supply an item's link or upgrade track**, the first in
  visit order wins: own bags, bank, equipped, mail, warband, then alts.

### Stored data

Everything persists in the `ExactItemCountDB` SavedVariable. The full schema is the
header comment of `Core.lua`; the settings keys, with their defaults and the reason for
each, are in `Settings.lua`.

- **One snapshot shape for every source** (bags, bank, warband bank, equipped, mail,
  auctions): counts per item, grouped by item level, with a representative link kept
  per group so crafting quality and item name can be resolved lazily at display time.
  That keeps the scans cheap. A listings snapshot also keeps, per group, when the last
  of its listings runs out.
- **The current character's scan writes straight into its own entry.** The saved data
  is the single source of truth: an alt's session reads this character exactly the way
  this session reads alts.
- **Character entries are keyed by the character's full name**: `Name-Realm` in Retail,
  first name and surname in Forever. Display strips the realm or the surname, so
  same-named alts merge in the suffix; the Characters page is the one place they are
  distinguishable. A Forever character's ruleset is a field of its entry, never part of
  the key.
- **An upgrade track is captured once per group**, first stack wins, like the link. A
  same-ilvl cross-track collision is rare and tolerated.

### Versioning policy

The stored data carries a version (`DB_VERSION`), checked when the addon loads.
Everything in the DB except `settings` is a rebuildable cache (bags rescan at login,
banks at the next bank visit, alts when next logged in), so **"bump `DB_VERSION` and
reset" is the migration strategy** — a mismatch (including a downgrade: an older addon
reading a newer DB) rebuilds the DB but **carries `settings` over**, the one piece of
real user data. Real `version == k → transform` migration code is only warranted if a
future version ever stores non-reconstructible data beyond `settings`.

The data also records which game wrote it. Retail and Forever name characters
differently, so one game's entries would read as phantom alts in the other, the current
character among them. Data written by the other game is therefore rebuilt exactly like
a version mismatch, settings carried; data with no record is Retail's.

**Additive changes never bump the version** (new optional field, new setting, new
source store): readers tolerate `nil`, and whatever settings table arrives is sanitized
at load — missing keys are default-filled with `== nil` checks (never falsy — a
persisted `false` must survive), out-of-enum/of-range/wrong-type values reset to their
defaults, a setting whose control this game does not show is held at its default (a
stored value with no control could hide counts with no way back), and `hiddenChars`
flags whose character data is gone are pruned (a hidden flag is meaningless without the
data, which is also why deleting a character drops its flag).
If a setting is ever removed, its persisted key gets explicitly dropped there too.

`addonVersion` (the TOC version string, restamped every load) is a write-only
diagnostic for SavedVariables files attached to bug reports — it never drives logic.
