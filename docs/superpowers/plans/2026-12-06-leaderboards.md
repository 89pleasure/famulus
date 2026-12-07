# Leaderboards, 6 December 2026

A new tab in the chronicle ranks the player and the friends and guild members who share
with them in four categories. The owner chose the layout from four sketches: per
category a card for the leader, below it a list. Built on 2026-12-06 (checked against the mock only); where
it differs from this plan, docs/chronicle.md "Hall of fame" is the current state.

## What the owner decided

- **Four categories:** most deaths, most gold deposited in the guild bank, most mourned
  (the `sad` reactions a person **gave**), most celebrated (the `cheer` reactions a
  person gave). "Gave" was the assistant's proposal and the owner did not object.
- **Layout per category:** the leader on a card, with a playful title per category
  ("Regular at the spirit healer"). Below it always five rows:
  - the player is not in the top 5: places 2–5, then a row with the player's own place;
  - the player is in the top 5: places 2–6, the player among them at their place.
  So every category has the same height and the player always finds themselves.
- **Arrangement:** the four categories in a 2 × 2 grid (content width is 900 px,
  `O.CONTENT_W`; two columns of about 436 px fit).
- **Place:** a tab of its own in the chronicle, after "Friends" (the chronicle tells
  what was). Proposed label "Hall of fame" / "Ruhmeshalle".

## Data

| Category | Own value | Friends' value |
|---|---|---|
| Deaths | statistic 60, read when the tab is drawn (`ChronicleService.Statistics`) | already shared: `chronicle.stats[name].numbers[60]` |
| Guild bank | counted by Famulus from the update on (below) | new key `bank` in the stats message |
| Mourned | counted from the update on (below) | new key `sad` |
| Celebrated | counted from the update on | new key `cheer` |

- **Counting reactions given:** `ChronicleService.React` already knows the old and new
  reaction of an entry (`entry.mine`). It keeps a counter per reaction:
  new `+1`, changed `-1/+1`, taken back `-1`. So the counter is "entries the player
  currently reacts to with X", and it survives the pruning of old entries
  (`MAX_OTHERS = 1000`). Counted per character in `FamulusCharDB.given = { sad = n,
  cheer = n }`: the stats go out per character. No seeding from old `entry.mine`: the
  chronicle does not note which own character reacted, so every character would get
  the same history. A new field, so no migration step. (Built as one table,
  `FamulusCharDB.counts = { bank = copper, <reaction> = n }`.)
- **Counting guild bank deposits:** every way to deposit (drag money onto the bank, the
  deposit dialog) ends in the global `DepositGuildBankMoney(copper)`
  (`Blizzard_GuildBankUI/Mainline`, branch `forever`; Forever loads the mainline files).
  `ownJourney` hooks it with `feature:HookFunction` (on by default, the journey is the
  player's own; costs nothing while idle) and notes the amount and `GetMoney()`. Only when
  `PLAYER_MONEY` then shows the money went down by that amount does it count, so a failed
  deposit does not. `PLAYER_MONEY` is registered only while a deposit waits and
  unregistered after it or after 10 seconds (`feature:After`), so the idle-cost test
  stays as it is. (Built: `PLAYER_MONEY` was registered already, so its handler checks a
  waiting deposit; copper in `FamulusCharDB.counts.bank`.)
  Not used: the bank's money log (`GetGuildBankMoneyTransaction`) names every depositor,
  but it can only be read with the bank open and holds only the latest entries. Whether
  the game has a statistic for guild bank deposits is unknown; if it has one, it replaces
  the counting (and brings the past along).
- **Protocol:** the stats message `1~S~<level>~id=n;id=n~<class>` gets the three keys
  `bank=…;sad=…;cheer=…` next to the numeric IDs. `Codec.EncodeStatistics` writes `%s=%d`
  instead of `%d=%d`. `Codec.DecodeStatistics` accepts numeric IDs as now and exactly these
  three words (untrusted: a whitelist, values through `Codec.Int`). Older versions skip
  the words, because `Codec.Int(id)` fails for them; no new protocol version.
- **Who is in it:** the player's playing character and everyone in `chronicle.stats`
  (friends and guild members with Famulus who share; pruned after 30 days as now).
  Someone without a value in a category (an older version, or 0) is left out of that
  category; the player's own row then reads "–". The same value shares one place
  ("2, 2, 4"); within it, by name. Names via `AliasService.Short`, class for the avatar
  via `ChronicleService.Class`.

## Window

- **Tab:** `Tab("ranks", …)` in `UI/Window/Areas/Chronicle.lua`, without book and rail;
  its blocks are one item of a new kind `ranking`.
- **Widget:** `UI.Ranking` in `UI/Widgets/Ranking.lua` draws the 2 × 2 grid as one item, so
  the block layout needs no change. Surfaces through `UI.Surface(frame, kind)` with the
  kinds that exist (the leader's card like the other cards, the rows like list rows); no
  colours by hand, so both skins follow. Gold through the coin formatting the money
  milestones use.
- **Without sharing:** only the player is in it; above the grid a note like
  `c_stats_empty` that friends appear once sharing is on.
- **The model** (who is on which place, which five rows) as a plain function in
  `ChronicleService` (`ChronicleService.Ranking(category)`), so the test can check it
  without a window.

## Texts (every language, `docs/languages.md`)

`ui_tab_ranks`, per category `c_rank_<id>` (heading) and `c_rank_<id>_title` (the leader's
title), `c_rank_you` (the player's row), `c_rank_empty` (note without sharing). About 11
keys × 7 files. Plural forms are not needed: the numbers stand alone.

## Tests (`tests/run.lua`)

- Codec: stats with `bank`, `sad`, `cheer` round-trip; an unknown word is dropped; the old
  decoding of numeric IDs is unchanged.
- `React`: new, changed and taken-back reactions move the counters; a sample entry does not.
- Deposit: a hooked deposit followed by less money counts; one without a money change does
  not; `PLAYER_MONEY` is unregistered afterwards (mock needs `DepositGuildBankMoney`,
  `GetMoney`, `PLAYER_MONEY`).
- `Ranking`: the player at place 9 gives places 1–5 plus the player's row; at place 3 gives
  places 1–6; ties share a place; nobody with a value gives an empty list.
- Window: the tab draws in both skins; feature count stays 13 (no new feature).

## Documentation

- `docs/chronicle.md`: a section "Hall of fame" (what counts, the five rows rule, the
  counting).
- `docs/sharing.md`: the three words in the message `S`.
- `docs/website.md` lists what to update when the window changes visibly.
- `CHANGELOG.md` section with the next release.

## Open, to check in the game

- Whether `DepositGuildBankMoney` is called for every deposit in Forever and whether
  `PLAYER_MONEY` follows it.
- Whether the client has a statistic for guild bank deposits (`/fam test` could list the
  statistics names with "guild" or "bank").
- How the grid looks in both skins and with long translations (French titles).
