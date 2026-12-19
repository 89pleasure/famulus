# Checks and tests

Part of the project notes; requirements, rules and the index of all files are in
[AGENTS.md](../AGENTS.md). References of the form "see X" point to a heading or a bold entry;
the index there says which file it is in.

## Chronicle library

`luajit tests/run.lua` includes `tests/chronicle_library.lua` and
`tests/chronicle_migration.lua`. Isolated clients
use synthetic data and reload a deep copy to exercise saved references.
Coverage includes renames, identical names, provisional ownership, missing
and restricted identities, disabled recording, demo isolation, same-second
events, late arrivals and ID collisions during a multi-record write. The
upgrade checks failure and retry before pruning, both feed caps, recovery
of invalid input, unchanged sharing payloads, expired groups, explicit
removal, delayed deaths, reaction edits and withdrawal, deletion and reset.

Run `luajit -joff tests/chronicle_retention.lua` separately for the synthetic
five-year benchmark. It writes 20 personal observations per day from 2020
through 2024 and reloads a serialized copy. It compares both library
formats using identical events and metadata, then runs the full account
upgrade. The serializer approximates SavedVariables. Client file sizes,
startup times and UI timings require separate measurements.

The version 12 comparison on 2026-12-19 parsed a private in-memory copy as
data, ran the addon migration, serialized the result and verified it after
reload. All personal rows, participant observations and received reactions
matched. External reports stayed separate. No original file changed.

**Client check on 2026-12-19, Forever 1.60.1.71542, deDE.** The owner
confirmed that the existing Chronicle displayed normally after upgrading.
The saved self-test passed all 166 checks with no warnings. BugGrabber
contained no Famulus errors. Comparing the version 12 backup with the
client's version 13 file confirmed all personal observations, named party
members and received reactions, separate external reports, intact profile
settings and one day reference per fact. A second save preserved the fact
IDs, book bindings and contents. The active GUID had its own book alongside
the provisional historical books. No new personal event occurred in the
verified snapshot.

For a repeat check use a test account with a backup and personal recording
enabled. Compare the original event
counts with the import report before recording new events. Check for no
historical alerts. Log in, record a new event, reload and switch characters.
After logout, check that each available player GUID has one book under
`FamulusDB.library.books`, that returning to the first character reuses its
key and that the event appears once. Historical books without a GUID remain
separate. Repeat on a fresh profile with recording disabled before login.
No new verified book should be created for that player. New events,
character switches, disabled recording, reaction edits with two clients and
long-term client performance still need in-game verification.
The [pinned unit API declarations](https://github.com/Gethe/wow-ui-source/blob/734f065329cff4992835b01a84f210a297db91b6/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua)
describe the identity restrictions on `UnitGUID` and `UnitName`.

### Phase 2.1 recording checks

`tests/chronicle_compact.lua` checks migration 14, including ordered groups,
localized text, identical timestamps, missing values, false, zero and empty
lists. It forces a field loss, verifies rollback and retry, and checks
deletion, dictionary cleanup and reuse after reload.

A version 13 client save was parsed as data in memory, migrated, serialized
and reloaded outside the game. All 313 facts and 212 reactions matched.
The rest of the account, including settings and feed links, was unchanged.
The original file was never written during that comparison.

**Client check on 2026-12-19, Forever 1.60.1.71542, deDE.** After two
reloads, the client had saved account version 14 and library schema 2.
Decoding that save matched the entire version 13 library in both backups,
including all 313 facts and 212 reactions. The 1,313 feed entries matched
the save immediately before migration. The self-test passed all 166 checks
without warnings and BugGrabber contained no Famulus errors. The saved
library table shrank from 207,388 to 167,786 bytes. A second version 14
save preserved the entire library unchanged. Campfire recorded a new
two-person group and its duration. An incoming level-up appeared in the
feed without creating a personal fact.

**New personal fact, Forever 1.60.1.71542.** A solo visit to Razorfen Kraul
was stored once as a zone discovery and linked to one feed entry. All 313
previous facts and 212 reactions still matched. Neither an instance ID nor
a map key was present. This confirms compact writes. It does not confirm
instance detection. In 2.4 compare area change and world entry against
the instance type and map before and after the loading screen. Do not
reclassify historical observations from a localized name.

`tests/chronicle_recording.lua` runs through the library tests. It checks
private capture, opt-out, invalid sources, deletion before publication,
simultaneous victories and challenges, duplicate signals, and reactions
with one of two cards evicted. A Sunday kill at 23:59:59 keeps its original
group, location and day when the name and statistic arrive on Monday.
Reload uses a detached copy. These are mock results only.

One local LuaJIT run kept 36,540 facts across 1,827 days and 2,000 feed
entries through the live recording and publication path. The library shrank
from 7,201,677 to 2,417,922 serialized bytes (66.4%). The feed used 337,312
bytes separately. Verified conversion took 126 ms once. Reloading the compact
library took 14 ms and about 4.6 MiB of heap. Reading 20 timestamps on each
of 100,000 selected days took 170 ms. The fixture has no reliable zone key.

In Forever, compare the earliest boss signal with the saved time, original
group, localized name and delayed count. Check one Campfire count and one
feed card per victory, a late reaction from a second client, reload during
the delay and recording disabled. Do not expect a missing signal to prove
anything about a boss, attempt or participant.

### Phase 2.2 personal observations

`tests/chronicle_progress.lua` checks private world entry and exit, ordinary
transfers, silence, identity restrictions, guild changes and missing data,
opt-out, same-second level gains, discoveries, profession baselines and
reload across midnight. The tests use the mock.

The pinned Forever 1.60.1.71037
[system declarations](https://github.com/Gethe/wow-ui-source/blob/734f065329cff4992835b01a84f210a297db91b6/Interface/AddOns/Blizzard_APIDocumentationGenerated/SystemDocumentation.lua)
give `PLAYER_ENTERING_WORLD` two booleans in order, initial login and UI
reload. `PLAYER_LOGOUT` has no reason. The
[guild declaration](https://github.com/Gethe/wow-ui-source/blob/734f065329cff4992835b01a84f210a297db91b6/Interface/AddOns/Blizzard_APIDocumentationGenerated/GuildInfoDocumentation.lua#L649)
identifies the unit for `PLAYER_GUILD_UPDATE`. Confirm delivery and readable
membership in the running client.

Load the updated addon, then save again to inspect the new private signals.
Compare a reload with a character switch and a normal login. Check a real
gain or new zone against its feed card and saved fact ID. Confirm membership
changes when they occur naturally. A missing logout stays unknown.

### Phase 2.3 group and presence checks

`tests/chronicle_presence.lua` checks slot changes, simultaneous transitions,
same-name players, renames, incomplete and hidden units, online and offline
status, map changes, visibility, private progress context, filters, PvP
exclusion, a 40-player raid, reload, forgetting and book reset. The delayed
boss test also verifies the original roster after disbanding.

`tests/chronicle_retention.lua` runs a separate five-year group fixture with
200 recurring characters, one party or raid each day, a disconnect, a
reconnect, a boss event and a group end. Every seventh group is a 40-player
raid. All 9,135 observations survived serialization and reload across 1,827
days. One local run measured 671,965 bytes for this synthetic library.

The Forever 1.60.1.71037
[unit declarations](https://github.com/Gethe/wow-ui-source/blob/734f065329cff4992835b01a84f210a297db91b6/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua)
cover `UNIT_CONNECTION`, `UNIT_NAME_UPDATE`, `UNIT_AREA_CHANGED`,
`UnitIsConnected` and `UnitIsVisible`. The
[map declarations](https://github.com/Gethe/wow-ui-source/blob/734f065329cff4992835b01a84f210a297db91b6/Interface/AddOns/Blizzard_APIDocumentationGenerated/MapDocumentation.lua)
allow a unit token for `C_Map.GetBestMapForUnit` and an absent result.
Verify event delivery and data availability in Forever. With both recording
switches enabled, join a party, change zones separately and together, then
leave and save. Check the book against Campfire, including a disconnect,
unavailable map data, instance visibility, a raid and a restricted roster
when available. Do not assume one character's zone applies to everyone.

### Phase 2.4 instance and encounter checks

`tests/chronicle_instances.lua` simulates delayed instance data, a solo
first visit, repeated returns, direct raid transfers, conflicting reports,
reload, silent exits, interrupted attempts, repeated victories across
midnight, restricted outcomes, revival and replacement party members.
The recording tests cover multiple reports of a single kill, a localized
name and a delayed statistic after disbanding.

The Forever 1.60.1.71037
[instance declarations](https://github.com/Gethe/wow-ui-source/blob/734f065329cff4992835b01a84f210a297db91b6/Interface/AddOns/Blizzard_APIDocumentationGenerated/InstanceDocumentation.lua)
give type and map separately. The
[encounter declarations](https://github.com/Gethe/wow-ui-source/blob/734f065329cff4992835b01a84f210a297db91b6/Interface/AddOns/Blizzard_APIDocumentationGenerated/EncounterInfoDocumentation.lua)
include start, end with numeric success and boss kill. The
[death declarations](https://github.com/Gethe/wow-ui-source/blob/734f065329cff4992835b01a84f210a297db91b6/Interface/AddOns/Blizzard_APIDocumentationGenerated/DeathInfoDocumentation.lua)
list death, alive and unghost without a cause. Check event delivery in game.

In Forever, compare a first entry with leaving and returning to the same
map. Check `INSTANCE` and `BOSS` in the developer log if enabled. Reload
inside, then save again. Verify one private visit per observed return,
no repeat discovery card, one victory per boss in each applicable store,
and no claims about missing outcomes. Check solo, party and raid evidence
as available. The original Razorfen observation stays unchanged.

### Phase 2.5 session and adventure checks

`tests/chronicle_adventures.lua` checks 1,799 and 1,800 seconds away,
character switches, a group scan before world entry, reload, missing
signals and quiet play. It reads a Sunday outing from each side of the
week boundary and compares a multi-day visit with narrower windows.
Fixtures cover changes of name and party, interrupted journeys, repeat
visits, progress during a run and historical labels. The instance tests
also read the actual mock observer sequence through the new service.

Run `luajit -joff tests/chronicle_retention.lua` for 30 seven-day queries
per five-year fixture. The timings include calendar lookup, decoding and
grouping. They exclude later relationship queries, narration and display.
The benchmark runs outside Forever.

The Forever save at 22:25 on 2026-12-19 contained a reload and logout
marker alongside the solo discovery. The original 313 observations still
matched and there were 212 reactions. Campfire's last group observation
was at 22:25:08. The new observer loaded on reload at 22:25:20.
Reading the 22:31 save offline kept both reloads in one session and
found no Chronicle roster. The Campfire record alone produced no outing.
For the next check, join a group with recording enabled and reload or
log out after the outing. Verify GUID references, places and event order.
Read the saved book offline and compare the result with what happened
in game. Phase 2.5 adds no recording hook or visible client output.

### Phase 2.6 relationship checks

`tests/chronicle_relationships.lua` checks GUID identity, renames, alts,
distinct days across midnight, independent recent windows, quiet time,
opt-out, missing endpoints and a reload with an active party. It covers
untimed contacts, multi-threshold intervals, month ends, leap years,
repeat finals, distant raid members, attempts without a victory and
deletion while a read is suspended. The retention simulation compares
the results of one pass and batches of 32 rows for all 200 companions.
An archive with only unverified names must yield no pairs.

One local LuaJIT run with JIT disabled took 117 ms to read all 9,135
group observations across five years. The slowest of 286 batches took
3 ms. This measures the synthetic workload outside Forever. The row
budget is a test parameter, not a guaranteed frame-time bound.

In Forever, load the current build before grouping. Note the approximate
start, a shared zone change and any time apart. If convenient, reload
in the group. Leave and save again. Compare timestamps, online status,
map keys and visibility with the readout from a copy of the book.
Check that neither load time nor an unobserved tail adds to the total.
Repeat on an alt with the same companion when available. No in-game
relationship view or new notification is expected.

### Phase 2.7 daily record checks

`tests/chronicle_daily.lua` checks seven local pages across New Year,
leap day and clock changes, plus both sides of a Sunday outing. It
reconciles daily references against the original book, including private
context, same-second changes, open visits and short returns. It checks
language changes, separate characters, detached participants, late
reactions, deletion and a link whose owning day changes after late
evidence. The migration tests also project duplicate historical cards.

The retention simulation reads 30 calendar weeks from each five-year
fixture and checks each original observation against its single daily
reference. This includes reaction copies, participant lookup and groups
of 40. Run with `luajit -joff tests/chronicle_retention.lua`.

On 2026-12-19 an offline check parsed the original version 13 backup
as data, migrated it in memory and read all 28 populated days across
seven books. All 313 facts matched field by field and appeared exactly
once. All 313 links resolved to their original days, all 212 reactions
matched and no historical adventure was inferred. The live save was
untouched. This does not verify group event delivery in Forever.

For the client check, project a saved copy of the active book offline.
Compare actual times, participants, visits and reactions with the play
session. Check that the corresponding feed entries are unchanged. No
reload is required specifically for the daily projection.

### Phase 2.8 acceptance

`tests/chronicle_acceptance.lua` runs in the main suite. A synthetic
version 12 account upgrades to 14 and records a 40-person raid spanning
Sunday and Monday. The test checks the feed, Campfire, private rosters,
reaction edits after eviction, two verified characters sharing a
companion, all five available languages, disabled sharing, interrupted
reads and cleanup. An unreadable roster must leave both stores available
for retry. An unrelated cleanup must preserve an active party's end.

The tests workflow also runs the five-year simulation with JIT disabled.
It checks results and work counts independently of machine speed. A late
week of 28 observations in a book of 1,827 solo visits previously needed
14,572 full row decodes. It now needs at most 36. A fresh mock login with
2,000 feed cards checks compact links without decoding any of the 36,540
full observations. The simulation also edits an evicted reaction, deletes
the oldest fact and resets the synthetic book. It checks the number of
header reads and full decodes during deletion, then repeats deletion with
a distinct statistic timestamp in every row and with raid rosters.
Never run destructive checks against a player's save.

One Windows LuaJIT run on 2026-12-19 measured 0.80 ms per personal
week and 0.67 ms per group week over 30 windows each. Reading all
200 relationships took 117 ms in one pass. The slowest of 286 batches
of up to 32 rows took 3 ms.

With JIT disabled, deleting the oldest of 36,540 observations originally
took 103 ms in the full simulation. After the change one run took 6 ms
with 202 header reads and one full decode. Resetting the remaining book
took 5 ms. Deleting from the distinct variant took 55 ms and deleting a
raid event from 9,135 observations took 15 ms. These are local timings.
Check frame cost on Forever before exposing deletion in the reader.

| Forever check | Evidence still needed |
|---|---|
| Group and travel | Compare a real roster, online changes, shared map keys and disband with a saved copy. |
| Instance and raid | Compare entry, return, visibility, attempt, genuine victories, death and exit with the original event sequence. Check restricted values and duplicate signals. |
| Reload and alt | Check group time across a reload and distinct character books on returning to the same group. |
| Privacy and reactions | Check recording switches, filters and a second client's reaction edit or withdrawal. Keep private details off the wire. |
| Cost | Measure loading and reading in Forever before choosing an interactive frame budget. Local timings are not client measurements. |

Use the [previously verified client save](#chronicle-library) as the
baseline. Phase 2 has no new visible reader. Project the saved data
offline and compare it with the original session.

## Sound browser

In developer mode (`/fam dev`), use `/fam sounds` to open or close the
audition window. Leaving developer mode closes it and cancels playback.
Search English SoundKit names (try `level up` or `fanfare`) or enter a
positive numeric SoundKit ID directly. Scroll the wheel to change pages.
The first entries are candidates from Blizzard's Mainline constants. The
browser also reads numeric entries in the client's SOUNDKIT table if
available. Neither list guarantees playback on Forever or covers every
audio file. A SoundKit ID is different from a FileDataID.

The mock checks filtering, pagination, account favorites, direct IDs,
playback failures and cancellation. In game, check the SFX channel, compare
Play with With click, then stop during the click and during a long sound.
Check that closing the window leaves unrelated game sounds alone. Mark a
heart, reload and verify Favorites still shows it. The browser does not
change the widget's sounds.

The optional short sound filter hides IDs with CLICK in a kit name and
those last measured below one second. Unknown durations stay visible.
Verify SOUNDKIT_FINISHED on Forever with a short sound and a longer one.
Timing starts after the optional intro. Stopping, replacing or closing a
preview must not classify it. The filter and observations are account-wide.

## Exchange card sections and professions

The mock checks the split editor, local preview updates for both sides
and recipe requests, and restoration of the filtered board. In game, check
the longest names, a folded preview, the primary profession notice and the
local-only demo notice. Verify the stacked actions with both fonts.

Mock coverage includes toggling each side separately, hidden stock and
recipe overlap, visible search hits, rank validation, profile migration, throttling
and recipe traffic during skill changes. Check long translated professions
and aligned footers in game. Use two updated guild clients to verify skill
changes, losing a profession and clearing the post while online.

## Recipe learning requirements

Run `python tools/make_recipe_catalog.py <Forever-AddOns-directory>` to
regenerate both tables. The spell index still uses What's Training? 12.0.0
(Camelot) checked against OneForAll 6.17.0. Their skill values disagree
on 63 items. Even matching recipe values can differ from the actual
teaching item, e.g. [Frothing Slippers](https://www.wowhead.com/forever/item=254004).
Use the numeric ItemSparse/ItemEffect requirements for Forever 1.60.1.71427
as indexed by SkillUpForever 1.23.5 (`Data/Recipes.lua`, `RecipeScrolls`).
1,489 of 1,495 exact item/spell pairs are present. The other six were
checked on the Forever item pages on 2026-12-18:
[6345](https://www.wowhead.com/forever/item=6345),
[6376](https://www.wowhead.com/forever/item=6376),
[7192](https://www.wowhead.com/forever/item=7192),
[34262](https://www.wowhead.com/forever/item=34262),
[250996](https://www.wowhead.com/forever/item=250996) and
[274049](https://www.wowhead.com/forever/item=274049).

`RecipeService.RequiredRank(skill, item)` checks the skill line before
looking up the item ID. Missing mappings return nil. No localized names,
tooltip reads, guild messages or changes to the spell index are required.
This is the minimum profession rank only. Other conditions such as
reputation and specialization can still prevent learning. The mock validates
coverage and representative ranks. In game, compare the requirement on the
recipe item with the catalog, including items 2408, 4299, 2881 and 6345.

The Exchange mock alternates plans 2881 and 2882 (55 and 100 Blacksmithing)
on one cached requester list. It checks ties, changing and missing ranks,
ignored members, known recipes, explicit requests and mail recommendations.
In game, compare the order for two guildmates on opposite sides of a
minimum and repeat after one reaches that rank.
The mock checks star markup, name colours and profession labels across the
five offered languages, five accents and both font families. Check the actual
star tint, bullet alignment and wrapping with a long alias in the game tooltip.
Hover the star in mail to check its short explanation, then hover the item
to check that the regular tooltip does not repeat it. The star must never
prepare an attachment. Check that card icons align across both sections
and that searching only adds a line for otherwise unmarked matches.
The board tests exercise two different winners for the same profession,
the category hover list, overlapping exact requests and legend visibility.
The mail mock checks a rank change while the mailbox is open and recycling
the starred row for an ordinary item. In game, compare the star on one
carried recipe across all three views. A bank-only copy stays out of mail.

## Exchange item tooltips

Forever 1.60.1.71542 at [d3c9f5a](https://github.com/Gethe/wow-ui-source/tree/d3c9f5a2632e742b0314bd01ac547abf30d4b8f5/Interface/AddOns)
loads the Camelot bank frame and Mainline bank templates through
`Blizzard_UIPanels_Game.toc`. The item button in `Mainline/BankFrameTemplates.lua`
uses `SetBagItem` with the bank tab ID and container slot. The generated
`BagIndexConstantsDocumentation.lua` separates personal tabs from account tabs.
The mock exercises the `GetBagItem` callback, both tab boundaries, restricted
and bound slots, and a shared overflow hint. The owner confirmed the bag
callback for Iron Bar in the isolated demo before the default filter was added.

With `/fam exchange demo`, hover tradeable Silk Cloth in a bag and a personal
bank tab. Expect only offers. Turn off the offer filter in Exchange settings
and check that both sections appear with one overflow hint. Turn it back on.
Check that pattern 2598 retains both sections and its recommendation star for
a tailoring request and for an exact request. Remove Silk Cloth from your demo
requests and save. Only the requesters should remain. Check that the account
bank, merchant and auction house do not show either section. Demo mail also
previews the filtered item tooltip without needing real items.
Switch off item tooltips while the mail assistant is open. Check that the
assistant keeps its recipients and only the Exchange lines disappear from
item tooltips. The offer filter should be greyed out and remember its setting
when item tooltips are turned back on.
Repeat with `/fam demo` followed by `/reload`. The isolated session registers
the same guarded tooltip callback. Only the hovered slot is read for item ID
and binding. All posts, names and stock counts still come from the samples.

## Exchange binding checks

The owner confirmed in Forever that a soulbound pattern no longer shows requesters.
The mock checks an exact plan request and a profession request against
soulbound, restricted and mixed copies, including a previously opened bank.
In Forever hover a soulbound pattern and a tradeable copy, then compare the
bag badge, help filter and mail assistant. Check stock without a manual offer.

## Exchange mail assistant

On 2026-12-17 the owner confirmed recipient selection, automatic subject
and item attachment in Forever. The inbox screenshot shows the adjusted
panel position, the character's alias and a single unit of Light Leather.

The mock covers opt-in, carried stacks, locked, bound and restricted items,
recipe and exact matches, more than three recipients, event bursts, reading
letters, changing sides, dismissal, profiles and isolated localized demos.
`tests/mail.lua` checks recipient names, draft preservation, tab and cursor
conflicts, invalidated requests, stale stacks, attachment limits, quality
colors and delayed confirmation without sending.
For a live check, run `/fam exchange demo`, enable the mail assistant in
Exchange settings and open a mailbox. Hover a sample recipe to preview
its bag tooltip. The same examples work in the isolated demo. Check the
following results with both fonts and after a language or accent change.

| Item ID | Minimum | Expected recommendation |
|---|---:|---|
| 2881 | 55 | Ena (55, offline) |
| 2882 | 100 | Mira (145, online) |
| 3873 | 170 | Neither smith, both names remain visible |
| 2408 | 50 | Lysa (50, online) |
| 4299 | 150 | Kael (185, offline) |
| 4301 | 175 | Kael, board only because the pattern is in the bank |
| 2598 | 25 | Borin requests the pattern and Lysa offers it for your tailoring request |

Check scrolling and reading a letter. Close the assistant and reopen the mailbox. End the sample
view with `/fam exchange demo clear`. Verify that a real bag change updates
the list and a bank-only match stays hidden. With a real guild request,
click the name, check the address, then click one inexpensive stack.
Compare the attachment to the tooltip and remove it manually. Try an
unrelated draft and a busy cursor. No mail needs to be sent.
See [mail compatibility checks](campfire.md#mail-assistant-2026-12-17).

## 1.0.1 Exchange item search

The mock covers unowned Tin Ore, partial and exact names, accented input,
bag and personal bank discovery, demo isolation, deferred recipe indexing,
bounded requests, cancellation and missing names. In Forever, check a cold
search for an unowned reagent and a recipe, then reopen the editor and
compare responsiveness. Verify a personal bank item after closing the bank.
Use client-language item names even when testing a different addon language.

## 1.0.0 final QA (2026-12-17)

- `tests/clients.lua` runs independent German and French mock clients with
  separate globals, clocks and saved data. It delivers their actual
  `FamulusTrade` guild packets to each other. A tailoring request matches
  stock, stops matching on learning the pattern, survives a recipient
  reload, matches an explicit request again and disappears on withdrawal.
  The owner deferred the two-player in-game test until after release.
  Use two 1.0.0 clients for Exchange. A 0.8.0 peer can only check the
  older shared functions. Neither live channel delivery nor live event
  timing is simulated by the transport.
- Demo checks include the profile preview, character identity, level and
  zone, Battle.net event subscriptions, Guildy refreshes and closing the
  window directly from Readiness. The mock does not propagate parent
  hides to children. Closing the window explicitly hides the grid.
- A local package simulation used a release TOC and omitted the five
  developer notes. The extracted archive loaded all 101 Lua files in the
  mock. For each offered language the test opened all five areas using
  both fonts and five modern accents, once in demo mode and once with
  retained sharing opt-outs from data version 8. After closing, no active
  timers, visible update handlers or outgoing messages remained. The
  GitHub packager and the live WoW client are separate checks.
- A local LuaJIT run of the board model with 1,000 posts, two distinct
  requests per post and 100 measured passes after 25 warm-ups took
  0.58 ms median and 1.26 ms at the 95th percentile. This measures the
  model with mock item APIs only. It excludes drawing and client frame time.

## Isolated demo mode

Use `/fam demo` to arm the next UI load for the current character. Repeat
before reloading to cancel. Run `/reload`, then `/fam`. The chat confirms
the mode. The next reload or logout discards the session. A pending request
also works on the next login of that character if you log out instead.

Only the one-shot flag lives in the saved character table. Both active
stores are temporary. Language, accent, font and window scale start with
the active profile's values. Switching languages refreshes localized samples.
All five areas have sample content. Live tracking and sharing are paused,
including real progress during the demo. In-game item and dungeon names
still depend on client language. Other addons and the game UI are unaffected.

The mock checks isolation across three loads in `tests/demo.lua`. In game,
check all five areas, change an alias, edit an offer, switch languages,
then reload and verify that the original profile returns. The older
feature-specific sample commands still act on the currently active stores.

## Final 1.0.0 exchange review (mock, 2026-12-17)

Regression checks cover a delayed first roster, replay after removal and
relisting, incompatible catalogs, expiry, an edit during a delayed reply,
training changes and targeted recipe events. With 1,000 distinct records
and 40 carried plans, a board pass reads server time once and validates 1,000
records. A second matching query reuses all 40,000 per-item checks. Replacing
one record recomputes 40 checks. Inventory changes invalidate the stock cache.
Twenty rank changes alone cause no spell book reads. In a separate mock run
20 greetings spaced 2.2 seconds apart produced 24 messages instead of 60
for a single requested profession, including the trailing response. These
are call counts, not frame timings. Verify the login sequence with two
clients, including a new recipe learned with an active request.

## Exchange board styling (7.6.4)

The mock checks marker width, neutral item names, backpack hover and reset,
mixed-card hairlines after filtering, theme changes and legend fit across
fonts and locales. In the client compare the unfiltered demo and a search
for Iron Bar. Check marker clarity in each scheme, a coloured quality tooltip,
and the backpack when a row also has an arrow and magnifier.

## Recipe synchronization (7.6.2)

The mock checks requested professions only, event bursts, throttling, lockdown,
empty updates, replay, expiry, malformed messages, all 356 Leatherworking
positions and a guild change. In Forever use two guildmates outside demo mode.
Save one category, learn a plan and withdraw the category. After each step
reload the receiving client to inspect its character exchange post. Check the
knowledge revision and mask, then removal. Repeat with different locales.
For 7.6.3 compare two members requesting the same profession. If one
knows a plan, check the bag tooltip, arrows, both filters, sidebar count,
bag and bank breakdown. Add that same plan as an exact request to restore
the match. The mock also covers expiration, uncatalogued plans, mixed
chips on one row and per-member counts. Verify wrapping in the game with
both fonts and translated labels.

## Exchange recipe requests (7.5.2)

Mock coverage includes category-only posts, mixed item and category snapshots,
invalid packets, partial throttling, duplicate tooltip matches, secret metadata,
stock totals and reuse across searches. In Forever verify a smith can select
plans while Mining offers no recipe request. Save, reopen and remove the last
category. Test item 2881 with a second guildmate, both filters, both directions
of the arrows, bag and personal bank totals before and after a bank visit,
and the same character requesting both the plan and the category. Check long
labels with both fonts, each language and the available colour schemes.

## Recipe feasibility probe (2026-12-17)

Run `/fam test recipes` with the profession window closed, then again with
the character's own profession open, unfiltered and fully populated. Repeat for
another profession if available (especially Enchanting). A further run after
the item cache warms can distinguish a cold miss. Use `/reload` once at the end.
Read the last six lines under `FamulusDB.recipeProbes` with
`tools/read_selftest.lua`. No developer mode, bag scan, unlearning or guild
partner required. This command is separate from the automatic self-test.
Only fixed probe IDs, client details, flags and counts are retained.

Phase 7.6.1 adds a player spell book check. Run the command on the same
character before and after opening Blacksmithing. Compare book164 and
the markers for 5578 (Silvered Bronze Breastplate) and 251336 (Sterling
Silver Leggings). For Cooking compare book185 and 17200 (Gingerbread
Cookie). A known positive should end in /+ on both runs. If a known recipe
fails this check, investigate before using this signal to hide requests.
The 7.5.1 observations below predate these probes.

**7.6.1 live check, Forever 71427, deDE, 2026-12-17.** Both runs reported
6/289/0 for Blacksmithing and 2/107/0 for Cooking with zero probe errors.
The player spell book confirmed 5578 and 17200 both times, even though
the profession list changed from 18 to 508 entries. The original diagnostic
sample checked 10424 (Silvered Bronze Leggings) instead of 251336. The
catalog already mapped 251336 to 1252233. The corrected sample has not yet
been checked in game. Equal counts do not prove identical item sets.

- book<skill> records positive item count / mapped items checked / unreadable
  calls, once per supported trained skill. The last field includes failures
  and protected values. The chat summary adds up these counts. This check
  uses the catalog for those professions, independently of the 64-row samples.

- `frames`: trade, craft, professions. `api`: instant item info, item spell,
  all recipe IDs, recipe info, trade recipe link, craft recipe link (+ present).
- `trade` and `craft`: total rows / rows sampled / numeric recipe links /
  links confirmed learned by the modern API. `modern`: total IDs / sampled /
  explicitly learned / explicitly unlearned. Each source is capped at 64.
- For each fixed sample: item ID = class / subclass (+ expected pair) /
  item-use spell (+ matches candidate) / learned flag for the candidate
  (+ true, - false, ? unavailable). A star indicates the character has
  the corresponding skill line. The final field is the player spell book
  result (+ confirmed, ? unknown). A question mark never proves missing knowledge.
  `errors` counts failed protected calls. No raw links or exception text are saved.
- The mock tests missing APIs, secret values, exceptions, different spell IDs,
  bounded reads, history size and absence of frames, events or sends.
- **Client observation, Forever 1.60.1.71427 (deDE/deDE, 2026-12-17).**
  Two snapshots, profession frames closed and ProfessionsFrame shown, both
  with zero call errors. All nine samples returned class 9 and the expected
  subclass in both runs. GetItemSpell returned no usable ID in the first
  run and the same 402265 for all nine in the second. It cannot identify
  the taught spell for these items. No causal link to opening the frame
  is established. GetAllRecipeIDs returned 508 IDs in both snapshots.
  Of the first 64, GetRecipeInfo reported 10 learned and 54 unlearned.
  The probe recorded no active profession ID, so this is not a per-skill
  total or proof that a cold login has complete data. All nine candidate
  spells reported false, including those outside the player's professions.
  Both legacy recipe link functions were absent. Skill flags included
  164 and 185 despite the player reporting Mining and Blacksmithing.
  Mining has no probe row. Verify secondary skills and ranks before using
  the flags to offer requests. No character names or item lists needed.

## Tests against the mock

- **1.0.0 pre-release review (mock only).** Test a guild change with a delayed
  roster, an ignored contact with queued whispers, interest in a plan that
  ends before dispatch and disabling Readiness during that wait. Switching
  profiles preserves a plan and avoids withdrawing a guild post when the
  respective feature stays enabled. A disabled destination still ends the
  plan and attempts to withdraw the post. Verify these transitions with two
  clients in game, including one running 0.8.0 for the shared protocol.

- **UI regression checks (2026-12-16)**. After visiting each sidebar page,
  repeating the route and changing exchange filters across all five schemes
  must allocate no new mock widgets (including textures, font strings and
  animation groups). The demo checks both font families and all offered
  locales. A burst of 25 bag events must produce one board layout and one
  bank-inclusive query for Silk Cloth. A 1,000-member roster with one status
  change must reuse 999 exchange records. A separate 1,000-post model with
  two distinct requests checks inventory call counts without drawing 1,000
  cards. These measure work counts, not client frame times or heap size.
  In game, check rapid page changes, Alt+Z, loading strips, Escape with
  unsaved changes and bank updates while the board is filtered.

- `luajit tests/run.lua` loads the addon against a simulated client API (`tests/wowmock.lua`)
  and checks every feature, the window and the translations. Must be green before every commit.
  What it checks of the languages is in docs/languages.md ("Checks").
- The mock proves our own logic, not the client's behaviour. For that there is the self-test
  in game, see "Testing in game".
- **The mock runs LuaJIT, the client Lua 5.1.** Where the two differ, the mock cannot show a
  bug. Known: the length of a table whose first slot is empty. `local t = {} t[2] = a t[3] = b`
  has `#t == 3` in LuaJIT and `#t == 0` in Lua 5.1 (four or more such entries count again). A
  loop `for i = 2, #t` over the arrows of a chapter's route never ran in the client and left
  old arrows standing (found by reading, 2026-11-28). Never take `#` of a table that is not
  filled from 1; walk it with `pairs`.
- **What the client measures:** `FontString:GetStringWidth()` is the width of the text as
  shown, so no wider than a width set before; the mock's is unbounded. Set the width to 0
  before measuring a string that is used again (`Feed.lua`, `Fellows.lua`).
- Secret values in the mock: `mock.SECRET` refuses indexing, arithmetic, comparison and
  concatenation. A true/false check (`not x`) cannot be intercepted in Lua; so the test checks in
  the source that `ns.IsSecret(x)` comes before every test of `x`.
- Sizes in the mock: `SetWidth`/`SetHeight`/`SetSize` store their value in `mockWidth`/`mockHeight`,
  not in `width`/`height`. In the client `SetWidth` sets no field on the frame; whoever reads a
  width as a field must set it themselves (`book.width`). Before, the mock hid such a bug
  (see "Bug 2026-11-24"). Tests read the size via `GetWidth()`. The width of a text is its
  letters times 6.5, not its bytes (since 2026-11-26: Cyrillic has two bytes a letter).
- Fonts in the mock (since 2026-11-27): `SetText` on a font string without a font (no `SetFont`
  that succeeded, no template in `CreateFontString`) fails as in the client with
  "FontString:SetText(): Font not set". Found in game: since #75 the live feed's crest number
  got its font only in the layout, after `Fill` had written the number, so the first card with
  a number (`/fam feed test`, level 21) broke. The number now gets its font when it is made.

## State of checks in game

- **UX review follow-up (2026-12-04, `8087802`, client 1.60.1 build 71139, deDE):**
  `/fam test` passed 150 checks with no warnings or failures. In Chronicle → My journey,
  All characters showed the 30 November chapter with 22 events and no combined route or
  level range. The weekly totals matched the saved entries (16 level-ups, 2 deaths,
  10 zone discoveries, 4 profession and milestone events), and the rail showed no live
  level or profession bars in this view. The same date showed 17 events for the logged-in
  character and 3 for the other selected character, each with its own route and weekly
  totals. Only the logged-in character showed its live level and profession bars.
  Selecting a friend on Everyone hid the player's weekly card and narrowed the book
  to that friend's events. With sharing off, opening the chronicle directly from
  Welcome left the sharing switch off in Chronicle settings. The sharing setup step
  offered an explicit opt-in and a continue-without-sharing action while sharing was
  off, and an action to switch it off and continue while sharing was on. Continuing
  without sharing and moving through the friend tracking step left sharing off.
  With the Chronicle category off, opening it from Welcome showed the category's
  off notice and left it paused. With sharing saved on and the category paused,
  declining sharing and enabling friend tracking resumed the Chronicle while leaving
  sharing off. In the German setup, the text beside the opt-in button named the
  recipients, previously recorded milestones and character stats. With sharing off,
  the live feed step disabled the reactions control and explained why. After a reload,
  the revised German live feed introduction fit and distinguished friends-list level-ups
  from shared events. The owner confirmed the settings order with WoW friend tracking
  below the live feed. A German Modern screenshot with the Chronicle category off
  confirmed the pause reason in the settings list and the saved on choice for journey
  recording in its detail pane. The new sharing label fit in the list. Re-enabling the
  category resumed journey recording and kept explicitly disabled friend tracking off.
  In French with Forever bronze, both Welcome channel labels fit. They showed sharing
  and party announcements on with the Chronicle enabled and off with it paused, while
  the two saved preferences were on in Settings. The French paused settings screenshot
  showed the complete pause reason and saved choice; both channel labels also fit in
  English with the Modern skin.
- **Memory in game (2026-11-27, client 1.60.1 build 71139, deDE, 10 of 11 features, developer
  mode on, `/fam report`):** 2960 KB eight seconds after `/reload` without the window, 9158 KB
  after the window had been opened (on 2026-11-26 9263 KB). The mock with the owner's saved data
  estimates about 1.8 MB held before and 9.2 MB with every page and picture (see "Memory" in
  `docs/window.md`); the figure in game also counts garbage not yet collected, and right after a
  login that is the loading itself and the self-test, so the 2960 are not all held. The shared
  paint records and spans since then are checked against the mock only. To tell held memory from
  garbage in game: `/run collectgarbage("collect") UpdateAddOnMemoryUsage()
  print(GetAddOnMemoryUsage("Famulus"))` (not yet tried; the client may refuse it to addons).
- **Bug 2026-11-24 (found and fixed in game, fix confirmed in game):** The window opened without
  content and with almost no text; after a click on "Fellows" everything came back, a
  click on "Chronicle" left the fellows highlighted and cut them off at 600 px. Cause:
  the chapter head with route (`LayRoute` in `UI/Book/Layout.lua`) computed with `head.width`, which only
  the mock knew. The error aborted `Render` after the content area had already been set to book
  width and before the sidebar, header and tabs were labelled. Found via the game's error display
  (see "Testing in game"). After the fix the owner opened the window in game: "Works".
- **First self-test in game on 2026-11-16** (client 1.60.1, build 70938, deDE): 54 checks ok,
  1 warning, 0 failed; no blocked actions, no Lua warnings. Confirmed:
  - The addon loads, the window opens, settings and window position are saved.
  - All 16 features find the API they need.
  - The four TGA textures load (`SetTexture` returns true) and look right in the window
    (screenshot checked).
  - `Texture:SetGradient("VERTICAL", CreateColor(...), CreateColor(...))` works; the
    window frame shows the gradient.
  - Memory: 360 KB with 6 active features and 5 game events.
- **Play session 2026-11-16:** mainly checked the QoL features that have since been removed. What
  holds in general: closing Blizzard's panels from addon code carries a taint risk; the built-in
  history of the chat input (up/down) does not react in Forever; the EventRegistry signal
  `ChatFrame.OnEditBoxFocusLost` fires before Blizzard closes an empty input and resets the
  chat type.
- **Aliases (2026-11-16, checked against the mock only, not yet in game):** category `aliases` with
  three features and the alias list, see "Aliases" below.
- **Aliases in game (2026-11-18):** The alias appears in the normal chat and in Guildy (confirmed).
- **Aliases in online and offline notices (2026-11-25, checked against the mock only, not yet in
  game):** see "Online and offline notices" under "Aliases". Open in game: whether the alias
  shows in "[Name] has come online." for friends and guild members and in "Name has gone
  offline.", and what `/fam test` reports under "online notices".
- **Reactions in the chronicle (2026-11-25, checked against the mock only, not yet in game):**
  see "Reactions" under "Chronicle" and under "Sharing". Seen in game (screenshot from the owner,
  2026-11-25): the reaction at the foot of a friend's card, in the accent; at 15 px the clapping
  hands did not read, reworked since (see "Look" there). Open in game: whether the six icons (since 2026-11-27 also `heart`, `fire`)
  load (`/fam test`, group `media`) and read well at 18 px in the foot of a card, whether the
  game's tooltip on a card looks right, and, with two accounts, whether a reaction arrives at
  once and one to someone offline at their next login. With one account the sample entries
  (`/fam chronicle demo`) show the look: reactions received on the level 40, one given on
  Borin's boss. The button on a friend's card in the live feed: with one account
  `/fam feed test` shows it (it lights up, the card closes, nothing is sent). Tried in game
  (2026-11-25): works. Not yet seen in game: the card closing after a reaction, and clicking it
  in combat. The bar to choose a reaction (2026-11-27, see "A set per kind" under "Chronicle"):
  tried in game with one account (`/fam chronicle demo`, `/fam feed test`), the owner: works.
  Open with two accounts: whether a changed reaction arrives, and that the live feed shows a
  person's reaction to an entry only once.
- **Sound of the live feed (2026-11-25, checked against the mock only, not yet in game):** see
  "Sound" under "Live feed". Open in game: whether `click.ogg` plays after a `/reload`
  (`/fam feed test`), whether it is too loud or too quiet next to the game's sounds.
  Use `/fam feed test 40` and `/fam feed test 60` for local milestone effects,
  simulated reaction counts and the Ardenweald and Bastion sounds. Both kits
  were heard in game via the browser. Check the animation timing, absence of
  the opening click, stopping the sound on skip, stacking, the pause
  exception, right-click to skip and the return of earlier cards in game.
- **Live feed: waiting, sliding, keeping the last three (2026-11-27, checked against the mock
  only, not yet in game):** see "Sliding in, waiting its turn, keeping the last three" under
  "Live feed". Open in game: whether the cards glide and shrink to rows smoothly (`SetPoint` and
  `SetSize` on every frame for 0.4 s), how the stack's edges and its badge look above the top
  card, whether a resting row (content at 0.6) is still readable. With one account, `/fam feed
  test` shows a burst of five sample cards: the waiting, the stack, the rows and a bundle of
  two; with "Keep cards" on Delayed or Always, the cards stay and rest. A first version (three large cards, the whole card faded
  to 0.72 at rest) was seen in game: the translucent cards took on too much of the accent.
- **Settings tabs (2026-11-25, checked against the mock only, not yet in game):** see "Settings
  tabs" in `docs/window.md`. Open in game: whether the list and the detail scroll by the mouse
  wheel, whether the switch in an entry and the one beside the name react (each has a hit area of
  its own), how pills and chips look, whether long names are cut off cleanly.
- **Time and date format (2026-11-26, checked against the mock only, not yet in game):** see
  "Time and date format" in `docs/window.md`. Open in game: the 12-hour clock in the strips of the
  chronicle's cards and its chapter headings, the two new icons (`/fam test`, group `media`: `clock`,
  `calendar`).
- **Data version (2026-11-26, checked against the mock only, not yet in game):** `FamulusDB` and
  every `FamulusCharDB` carry `dataVersion` (see "Saved data" in AGENTS.md). In game: after the
  first login with this version both files have `dataVersion = 1` and `FamulusDB.journal` is gone
  (`/dump FamulusDB.dataVersion, FamulusCharDB.dataVersion`).
- **Class abilities in the chronicle (2026-11-27, checked against the mock only, not yet in
  game):** see "Class abilities" under "Chronicle". In game: `/fam test`, group `chronicle`,
  names every spell and item ID the client does not know; a druid, paladin or warlock learning
  one of them shows whether the entry and its name come.
- **Milestones from statistics (2026-11-29, first seen in game):** see "Milestones from the
  game's statistics" under "Chronicle". `/fam test` found all 22 statistics; a real milestone
  (25 quests given up) was written and shared. Open: the money milestones with the coin letters
  (check "coins G S K" and the numbers in "milestone statistics"), an emote milestone.
- **News page (2026-12-02, checked against the mock only, not yet in game):** see "What is new"
  in `docs/window.md`. In game: `/run FamulusDB.news.read = nil`, then `/fam news` and its button
  "View"; open: how the pictures look there, whether a row's click and "Got it" behave.
- **Welcome page (2026-11-26, checked against the mock only, not yet in game):** see "Welcome
  page" in `docs/window.md`. To see it again in game: "About" › "Start setup"; as a new
  player would, with `/run FamulusDB.welcome = nil` and the four main features off.
- **New window (2026-11-18, checked against the mock only, not yet in game):** see "The
  window" below. The Inter fonts load (see "Font"). Open in game: whether rounded corners, shadows and hairlines look clean, switching
  the colour schemes, the sliding tab marker, gradients and glow effects.
- **Fellows (2026-11-23, checked against the mock only, not yet in game):** its own area,
  see "Fellows" below.
- **Fellows with friends and guild only, cleanup (2026-11-24, checked against the mock
  only, not yet in game):** see "Friends and guild only, cleanup" under "Fellows".
- **New frame and fellows overview (2026-11-24, checked against the mock only, not yet in
  game):** see "The window" and "Fellows". Open in game: ring around the crest (`/fam test`,
  group `media`, check `ring`), class icons (check `class icons`), the page without
  sidebar, the continuous background of header and sidebar. Visible on a screenshot from
  2026-11-24 (sample data): ring with progress and class icon (warrior) on the crest
  in a person's story.
- **Friends, stats and "Your story" (2026-11-24):** Seen in game with the sample data (screenshots from the owner, 2026-11-24):
  tab and rail "Friends", the stats cards, the filter row with "Show all" and "Your
  story" on one line, on the person's card "Set alias" and "In the chronicle"
  side by side, bosses with names as cards of their own, no entries from the chronicle in "Your
  story". Open in game: which way of the boss service (`/fam dev`, `devLog` lines `BOSS`) tells
  a boss in a real group, and whether it delivers the boss name the way the cards show it
  (`BOSS_KILL` does not come in Forever's dungeons, seen 2026-11-29). Also open (issue #146):
  whether `/fam test` finds every boss kill count ("boss kill counts"), and whether a dungeon
  cleared the first time says "for the first time" and a second clear does not.
- **Class icon and character name in the chronicle (2026-11-24, checked against the mock only, not
  yet in game):** see "Class and name" under "Chronicle". Open in game: whether the class icons
  in the rail (30 px) look clean (in the book's strip they are gone since 2026-11-27: at 18 px
  hardly more than a dark speck), whether `className` from the
  friends list in Forever matches `LOCALIZED_CLASS_NAMES_MALE`/`_FEMALE`.
- **Fellows' groups (2026-11-24, checked against the mock only, not yet in game):**
  see "Groups" under "Fellows". Open in game: whether a group stays together across
  `/reload` and disconnects, whether `ZONE_CHANGED_NEW_AREA` delivers a group's zones
  completely, how crests and name plates look in the book.
- **Not yet checked in game:** the remaining aliases (context menu, tooltip, input row in the window),
  in the window the dropdown, the search and scrolling, behaviour in combat (secret values, taint).
- **Self-test 2026-11-19** (client 1.60.1, build 70959, deDE): 80 ok, 3 warnings, 0 failed;
  629 KB with 8 active features and 4 game events.
  - The three Inter fonts do not load (`SetFont` returns false); the window uses the
    game font. Cause (checked via `/run`): the client loads a font file in the background on the
    first `SetFont`; this first call returns false, a later one true. Symlink and
    trimming the files are not the cause (Polestar's untrimmed Inter behaved the same).
    Requesting them at login did not help (self-test 2026-11-24 still false); the explanation
    has been under "Font" since 2026-11-25: the warning was a false alarm, Inter is drawn.
  - The button under Options › AddOns › Famulus closed Blizzard's settings window with
    `SettingsPanel:Close()` from addon code. The game then reported "Famulus wurde blockiert …"
    (German client). Cause: without an argument, `Close` returns to the game menu via
    `TransitionBackOpeningPanel` and in doing so calls the protected `ToggleGameMenu`. Now
    `SettingsPanel:Close(true)` as in FlareUI (Polestar: `HideUIPanel`); confirmed in game (no
    message, Famulus in front). Leaving it open does not work: Famulus
    then sits behind Blizzard's window (both `HIGH`).
  - `devLog` did record the blocks after all (on first reading it was still empty, probably
    read before saving): at 12:13 and 12:15 one `ADDON_ACTION_FORBIDDEN` each for
    `SpellStopCasting()`, `SpellStopTargeting()` and `UNKNOWN()`, at the time of the tests with the
    old `Close()`. Since `Close(true)` no more entries (report 16:39).

## Testing in game

WoW Forever is installed on the development machine: `/Applications/World of Warcraft/_forever_`.
`Interface/AddOns/Famulus` there is a symlink to this repo's `Famulus/` folder, so every
change is in the game after `/reload`. On the Windows machine (since 2026-11-18) the game is
at `D:\Games\World of Warcraft\_forever_`, the repo at `E:\Develop\wow\famulus`;
`Interface\AddOns\Famulus` there is a directory junction to `Famulus\`.

- **An update needs no restart, `/reload` is enough** (checked in game on 2026-11-29, Windows):
  `/reload` reads the `.toc` again (a changed `## Version` shows in `GetAddOnMetadata`), loads a
  Lua file newly listed there and shows a newly added `.tga`. Unlike retail, where addons such as
  DBM and WeakAuras ask for a restart after an update, Famulus therefore has no restart notice.
  Not checked: new fonts and sounds; check that when a release adds one.
- `/fam test` checks against the real client: the API each feature needs, the uncertain spots
  named above (textures, camera zoom, popup names, map, error text globals) and the assumptions from
  "WoW Forever: what you need to know". The report ends up in `FamulusDB.selfTest`.
- `/fam dev` toggles developer mode: the self-test then runs three seconds after every
  login, and blocked actions (`ADDON_ACTION_BLOCKED`/`_FORBIDDEN`) as well as the addon's
  `LUA_WARNING` are collected in `FamulusDB.devLog`. The warning text is the event's only
  payload argument (fixed and checked against the mock on 2026-11-29). Since 2026-11-25 sharing also
  writes every step of the exchange into `FamulusDB.devTrace` (see "Trace" under "Sharing"). Off by
  default, then it costs nothing. Switching it off clears log and trace.
- **Group Finder levels (2026-12-15):** Three deDE snapshots at level 26 on
  build 71346 showed the same 80 activities. Group Finder was already loaded
  before the first measurement. Category 116 returned 40 zone recommendations
  with continent IDs 0/1. Category 2 returned 34 activities across 27 instance
  IDs, including nine Forever additions but no Ragefire Chasm. Replaying these
  74 entries locally matched all 40 zones and 27 instances. The temporary
  command was removed and migration 6 drops its snapshots. In game, check
  Duskwood (18–34), The Barrens (8–30), Winterspring (53–60 after capping)
  and the new dungeons in the editor and on cards.
- **Zone levels (2026-12-15):** On Forever 1.60.1.71346 (deDE),
  `C_Map.GetMapLevels` returned four numeric zeros for all 50 zone maps tested,
  including Duskwood (1431). Both player and pet ranges were zero. The temporary
  developer probe has been removed. The mock also covers positive and secret values.
- **Readiness quests (2026-12-14):** Four snapshots on Forever 1.60.1.71346 (deDE)
  showed the same 25 IDs, eight headings and completion flags through folding and
  travel. In Duskwood the map reported eight of nine quests under its heading.
  In Stormwind the sole map match belonged to Redridge. Use log headings for plans.
  The temporary zone command has been removed. The separate party probe below remains.
  To check with two clients, save Duskwood and The Stockade together with some
  shared and some different quests. Check the two lists, local titles, completion
  updates and withdrawal on switching to open destinations or another character.
- **Quest probe (since 2026-11-29, temporary):** in developer mode the trace also gets lines of
  kind `QUEST`, by unit token and quest ID only: `UNIT_QUEST_LOG_CHANGED` of a party member with
  which of the player's quests it gained or lost (`C_QuestLog.IsUnitOnQuest`, also for a quest the
  player already turned in), whether the member is visible (`UnitIsVisible`) and online; the
  player's own `QUEST_ACCEPTED` and `QUEST_TURNED_IN` with who of the party is on the quest,
  `QUEST_WATCH_UPDATE` and `QUEST_REMOVED`. Question: can the groups (German "Gruppen") list quests done
  together? Open: does the event fire for every bit of a member's progress or only on accepting
  and turning in, and does `IsUnitOnQuest` hold for a member far away or in another zone. Test
  with a second player: accept a quest together, make progress (once close, once apart), turn it
  in one after the other. Remove the probe (`Core/SelfTest.lua`) once the answer is in
  docs/campfire.md.
- **Bug report (since 2026-11-26, issue #47; copying confirmed in game on 2026-11-26):**
  `/fam report` or About › "Copy bug report" runs the self-test quietly (`ns:RunSelfTest(true)`)
  and shows `ns:BugReport()` (`Core/SelfTest.lua`) in a small window of its own (`UI/Window/Report.lua`,
  strata `DIALOG`, built on first use, no global name): a multi-line edit box with the text
  selected, so the player copies it with Ctrl+C (`CopyToClipboard` is protected). Typing changes
  nothing, a click selects it all again, Escape closes it. The text, in English for whoever
  reads the issue: version, client, languages, data version, profile, developer mode; which
  features run, are off or cannot run, areas switched off; idle cost; with sharing on its counts
  (`sharing.Status()`: linked, online, waiting messages); the self-test (failures first, at most
  40 checks that are not ok); in developer mode the whole `devLog` and the newest 80 lines of the
  trace. No names (the log and trace hold tags only), and no "|", which an edit box takes as the
  start of a code. Without developer mode the window's hint asks to turn it on and repeat the
  problem. The GitHub issue form `.github/ISSUE_TEMPLATE/bug_report.yml` has a field for the
  text. Open: the sentence on CurseForge and the website (issues #49 and #50). Players without a
  GitHub account can paste it into a comment on CurseForge. In game (2026-11-26, deDE): the
  window opens and Ctrl+C copies the whole text; the owner's first report showed 9263 KB of
  memory and guildyAliases as a failed check, because the regular Guildy (then without the API) had replaced the fork
  (see "guildyAliases" in docs/aliases.md; since then no failure). Not seen yet: how a long text
  (developer mode with a full trace) scrolls.
- At startup the game sets all files in the addon folder to mode 777, and through the symlink
  also in the repo. That is why `git config core.fileMode false` is set locally here; set it again
  after a fresh clone, otherwise all files show up as changed.
- The game only writes the data to disk on `/reload` or on logout. After that
  `luajit tools/read_selftest.lua` reads the report (with `--all` also the passed checks), the
  `devLog` and the trace. On the Windows machine pass the game folder:
  `luajit tools/read_selftest.lua "D:/Games/World of Warcraft/_forever_"`. Until 2026-11-25 the
  tool found nothing on Windows (it ran `ls` and `grep` through `cmd.exe`); now PowerShell finds
  the newest file there and `findstr` the client logs.
- Course of a round: the owner starts the game, logs in and does `/reload`; the
  assistant reads the report. The assistant cannot operate the game itself, and automating input
  into the game is off limits (terms of use).
- Lua errors are written by Blizzard's error handling via `C_Log.LogErrorMessage` to the client logs
  under `_forever_/Logs/`; which file is not yet confirmed. `AddLuaErrorHandler` is only for
  secure code (`assert(issecure())`), we do not replace `seterrorhandler`.
- **Lua errors are only visible in game with `/console scriptErrors 1`** (then `/reload`). On the
  Windows machine the display was off (no `scriptErrors` in `WTF/Config.wtf`), and the bug from
  2026-11-24 was in no file under `Logs/`. If the window looks half built, ask about this
  first; the message with stack and line then appears as a window in game.
- **BugGrabber and BugSack** are installed on the Windows machine (as of 2026-11-24, plus
  `scriptErrors 1` in `WTF/Account/<account>/config-cache.wtf`). They catch Lua errors before
  the game shows them as a window; in game only BugSack then reports. The errors are saved
  after `/reload` in `SavedVariables/!BugGrabber.lua` (`BugGrabberDB.errors`, with stack).
  Look there first before ruling out an error.
- Screenshots of the game are in `_forever_/Screenshots/` and are the basis for
  layout work.
- What the self-test does not cover: whether the chronicle records the right events and whether
  sharing between players arrives. Only playing itself shows that (for sharing, with two
  accounts).
