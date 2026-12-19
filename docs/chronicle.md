# Chronicle

Part of the project notes; requirements, rules and the index of all files are in
[AGENTS.md](../AGENTS.md). References of the form "see X" point to a heading or a bold entry;
the index there says which file it is in.

**Redesign (2026-12-19).** The [approved concept](superpowers/specs/2026-12-19-chronicle-concept.md) and [design system](design-system.md) define the future character books, navigation and presentation. This file describes the existing addon until those steps ship.

## Private character library

`ns.ChronicleLibraryService` owns `FamulusDB.library` across characters and
profiles. Account version 13 imports older records into library schema 1.
Account version 14 converts the observations to library schema 2.
The existing feed, reader and sharing protocol still use the bounded
`FamulusDB.chronicle`. The library is private and has no age or count limit.

- `Get()` reads the current library. `CurrentBook()` returns a local book ID
  and can create the library and book when personal recording is enabled.
  Activation tries once. A later call can retry if the client's identity was
  unavailable. Demo sessions and incompatible versions leave the store alone.
- `Identify(lib, guid, name)` uses the player's GUID. A rename updates the
  display name in place. Two GUIDs with the same display name keep separate
  books. `ProvisionalBook(lib, name)` groups unverified historical entries by
  exact spelling. A normalized name conflict stays unresolved. Binding a
  provisional book requires independent evidence and its explicit ID as
  the fourth argument to `Identify`. Login never supplies that argument. A
  matching name alone leaves two separate books, one historical and one
  verified. Any later reconciliation needs independent evidence.
- `AddFact(lib, bookId, entry, source, now)` accepts one personal observation
  for the selected owner. A live source enables duplicate checks. It returns
  the key in `lib.facts` and the observation. The game identifier remains in
  `fact.id`. A single increasing `nextId` reserves the event and any new
  participant references together. Day lists use local calendar dates
  (`YYYYMMDD`) and retain insertion order for equal timestamps. A name in
  `people` records an observation and carries no proof of identity.
  `joined` records account onboarding. Local IDs stay out of sharing messages.

### Import before pruning

Account migration 13 calls `ChronicleMigrationService.Import` before
`DATABASE_READY`. It builds a separate candidate, preserving Phase 1.2
books, facts, IDs and anchors. It checks each new fact against its source,
day, participant names and reactions. Only a verified candidate gets
published with `library.import.done` and the aggregate counts. Fresh files
skip the step. An incompatible library or a failed write leaves the old
version and source in place. The Chronicle store stays closed until a
successful retry on a subsequent load. Demo sessions bypass real migration.

- Each personal row with a usable `c` gets its own fact, including identical
  rows in the same second. `historical` marks a date reconstructed from the
  timestamp. Do not infer a session, a guild membership or a chapter.
- Reports with `who` stay in the feed, including relayed copies of the
  player's events. Keep unread, delivery and notification state there.
  Demo rows never enter the archive. Missing or conflicting owners and
  conflicting normalized spellings go to `unresolved` with a reason and
  source position. Malformed, unsupported and unsafe mixed-author rows
  remain available in `chronicle.recovery` outside the active list.
- `library.accountHistory` is a one-time snapshot of historical Campfire
  totals, daily evidence and groups. No aliases, BattleTags, demo records
  or assumed owner. A confirmed Campfire removal also removes that GUID
  from this snapshot. Ordinary expiry does not affect it.
- Migration runs independently of the current profile. It preserves
  recording, sharing, feed and category choices and emits no events.

### Compact observations (Phase 2.1)

`ChronicleFactCodecService` encodes each fact under its original ID.
The header contains the time, book ID and kind reference. Tagged values
preserve numbers, strings, booleans and absent fields. The private
`library.dictionary` holds strings and ordered lists of participant IDs
once per account. The reverse lookup exists only in memory and is built
on the first write. Deletion prunes unused strings without renumbering.

Use `ReadFact(lib, id)` for a detached observation or `Time(lib, id)` for
the timestamp alone. Publication and delayed death updates rewrite just
the affected row. The feed and sharing protocol never read the encoding.

Migration 14 builds separate rows and a dictionary, then decodes and
compares every field in both directions. An unknown field, error or mismatch
leaves the original library at version 13 for retry. Books, day order,
participants, reactions, unresolved records, Campfire history and feed
links stay in place. Subsequent logins skip the conversion.

### Observation recording (Phase 2.1, mock only)

`ownJourney` calls `ChronicleRecordingService.Capture(kind, values, source,
observedAt)` at observation time. The service accepts personal kinds
independently of the formatter. Only known fields and detached participant
references enter the library. It rejects foreign authors, demo records and
caller-supplied book links. A missing identity leaves an unresolved record.
Existing account onboarding and external reports still use `ChronicleService.Add`.

- `t` identifies the observed second, `arrived` the local recording time.
  `source` names the first event or observation method. `place` is the
  optional `ns.ZoneKey()` at capture. These additive fields require no new
  migration. Older records keep their original evidence.
- `Capture` returns the pending entry and archived fact without firing a
  feed event. `ChronicleService.Publish` links the surviving observation
  exactly once via `factId`. `Recording.Add` performs both steps immediately.
  Unpublished observations stay private and cannot receive late reactions.
  The archive itself always stays local.
- A boss is recorded on the first recognized signal with the original
  location and group evidence. The feed may wait for a localized name
  and a statistic. The same fact can gain `killCount` and `statisticAt`.
  The legacy feed still evaluates firsts. A death follow-up also updates
  the original fact. Disabling recording cancels delayed publication.
- Reactions are detached maps keyed by fact ID. Matching checks timestamp,
  kind and game identifiers across both stores. An ambiguous legacy reaction
  changes nothing. A unique reaction after eviction requires the active
  GUID and updates silently. The calendar index always uses the actual
  event day, even when a future summary groups it with another day.

### Progress, presence and own guild (Phase 2.2, mock only)

The existing `ownJourney` observers record level gains, profession milestones,
abilities, mounts, challenges, PvP ranks and discoveries through the compact
recording path. A profession rank seen at activation is a baseline. No
milestone is backdated across disabled recording. Zone discoveries keep
the map key when available. Flying over a zone does not establish a visit.

`ChronicleRecordingService.Observe` adds private signals only to a verified
book. These have no feed, sharing, reaction or notification path. The
recording and Chronicle switches govern all of them.

- `login` and `reload` use the two explicit `PLAYER_ENTERING_WORLD` flags.
  Ordinary transfers and conflicting or unreadable flags do not qualify.
  The current level and guild, if readable, describe that moment.
- `logout` means the client sent `PLAYER_LOGOUT`. This can precede a UI
  reload. No reason, time away or session boundary is stored. A new login
  without a preceding exit cannot establish the length of a break.
- `guild` records a distinct own membership observation. A name is a
  label, `false` is explicit non-membership and an absent field is unknown.
  Ignore hidden or conflicting data and updates for other units. Keep
  same-second transitions in order. A first observation or a different
  name alone cannot date a join or distinguish a rename from a transfer.

### Groups and presence (Phase 2.3, mock only)

With both personal and Campfire fellow recording enabled, private `group`
observations capture changes in the character's party or raid. The Campfire
raid and friends-only filters apply. The feed, legacy party labels on personal
events and Campfire counters continue to work independently. No roster or
group signal travels over sharing.

- `ChroniclePresenceService` sorts observations by character GUID. Changing
  slots, repeating a signal or seeing the same roster on a new scan adds no
  duplicate. A first observation after reload is a fresh sample. `scope` is
  `party`, `raid`, `solo` or `unknown`. Only a confirmed empty group after
  a recorded group produces `solo`. A partial or excluded roster cannot
  establish a departure. No polling, session timer or expiry is involved.
- `roster` holds local person references with explicit online, offline or
  unknown status. GUID plus observed name identifies a reference in
  `library.people`. Two labels can share a GUID. Equal names alone never
  link identities. Legacy `with` and `fell` remain name-only references.
  The dictionary stores identical ordered rosters once. A same-second
  change can reuse an earlier roster without erasing the intermediate one.
- An outdoor place key comes from that unit's map. In an instance the
  player's place and a positive visibility observation are separate evidence.
  No coordinates, character aliases, BattleTags or unit tokens are saved.
  Presence alone proves neither shared travel nor participation in a kill.
- Live level, zone, instance discovery, boss and death events sample their
  own roster at observation time. Deferred publication keeps that snapshot.
  Explicit Campfire cleanup removes matching GUID references across books
  and marks affected observations partial. Ordinary expiry does nothing to
  these records. The group log remains separate from the permanent book.

### Instance visits and encounter evidence (Phase 2.4, mock only)

`ChronicleInstanceService` checks the instance type and map on area changes
and world entry. A missing map or conflicting reports allow one deferred
check after one second. A newer signal supersedes the pending check. If the
reports still conflict, the previous state stays open. With only an outdoor
label after the retry, the ordinary zone discovery path still applies.
Developer mode logs the trigger, observed type and map under `INSTANCE`.

- A first discovery uses the existing `instance` card once. A return to a
  known instance uses a private `visit`. A confirmed exit records the old
  instance in `exit.map` and the current location in `exit.place`. Changing
  instances directly can yield an exit and an entry in the same second.
  Login or reload inside gives `instanceSeen`, without claiming an arrival.
  A map ID identifies the location. A return does not prove a new copy,
  reset, clear or abandonment. Keep short returns for later interpretation.
- `encounterStart` and non-winning `encounterEnd` are private. Preserve
  available identity, name, difficulty, reported size and roster separately.
  A zero result is `success = false`. An unreadable result stays absent.
  A win uses the existing `boss` fact, including intermediate bosses.
  A matching success can enrich the original observation before or after
  publication. Never add a second kill in Campfire for that confirmation.
- A personal death has no inferred cause or group outcome. A confirmed
  revival permits another death within the five-second echo window. The
  15-second follow-up checks original party GUIDs only. `fell` describes
  observed dead or ghost states, without establishing simultaneous deaths.

### Sessions and adventures (Phase 2.5)

`ChronicleAdventureService.Read(library, bookId, fromDay, toDay)` interprets
one compact book on demand. The optional bounds are inclusive local
`YYYYMMDD` numbers. The reader sorts the book's day keys, follows the
stored order within each day and reads adjacent evidence as needed.
It saves no results. A long uninterrupted outing can require more than
the requested week. There is no fixed history cutoff.

- `sessions` contains the window's observations in order. Only a paired
  logout and login at least 1,800 seconds apart establishes a new session.
  An earlier party scan during loading bounds that gap. A reload, missing
  exit or long silence cannot establish time away. The first observation
  of a window need not be the beginning of a session.
- `adventures` contains outings starting in the window, including details
  after midnight or a week boundary. Each activity keeps the original
  fact IDs, days and decoded facts. Use `standalone` for independent
  personal events and unlinked imports. Session events are a separate
  view of the evidence and must not be added again to the daily account.
- Adjacent groups need an overlapping online GUID to connect activities.
  A continuing instance visit can survive a party change. Member counts
  describe roster samples only. Compare a member's `samples` with the
  outing total and check `partial` before describing the observed core.
  Use the roster on each event for individual presence.
- Outdoor activity starts as `contact`. Matching map keys establish
  `presence`. Seeing the same online companion in multiple shared areas
  during one stretch of group membership supports a `journey`. A break
  in that companion's membership separates their routes. These labels
  establish neither participation in a quest nor credit for a victory.
- An `instance` activity keeps explicit entry and exit IDs when known.
  Returns remain separate visits within a continuing outing. The reader
  retains progress, attempts, deaths and individual victories. `finals`
  identifies matches in the existing final-boss list, without inferring
  a reset, a full raid clear or the outcome of an unfinished visit.

### Character relationships (Phase 2.6, mock only)

`ChronicleRelationshipService.Read(library, bookId, throughDay, recentFromDay)`
returns a private GUID map for one verified character. It reuses the 2.5
grouping rules for a single chronological pass through the cutoff day.
Events after that date cannot qualify a pair retroactively. The default
recent period is the last 30 calendar days including the cutoff. Callers
can supply a different starting day. Lifetime history never decays.

For long books use `Begin` with the same arguments. Call the returned
function with a positive row budget. It returns `false` while more work
remains, a completed map on success or `nil` for an invalidated read.
Discard interrupted work. The reader schedules nothing and saves no
counters, relationships or milestones. Unverified names never link to a
pair. Earlier Campfire totals span characters and cannot fill gaps.

- A contact needs online group evidence. Count one contact per outing
  and one shared day per owning calendar day, even for brief encounters.
  A shared journey through several areas or positive instance proximity
  qualifies as an outing. First contact and first outing have separate
  fact IDs. GUIDs survive a change of name.
- Group time runs between roster observations, including quiet play up
  to a reported disconnect or departure. Unknown slots, missing snapshots,
  opt-out and login boundaries interrupt the clock. Never extend an open
  interval to the query time. Outdoor time uses matching zone keys until
  a change. Instance proximity requires visibility at both ends on the
  same map. Both are subsets of group time. They never add to it.
- When both recording features allow it, login, reload, logout and item
  observations also sample the roster. A fresh sample after suspension
  uses `resumed` to prevent credit for the gap. These details use the
  existing compact fields. Older records cannot supply missing endpoints.
- Keep evidence of proximity at levels, inventory checks, instance visits,
  attempts and victories. Count one observed dungeon final per visit,
  distinct maps separately and one raid day even without a victory.
  Visibility does not establish kill credit, a complete raid clear or
  who helped acquire an item. A known transition from guildless to
  membership can anchor a later outing without identifying anyone else's
  guild. Unknown firsts stay unknown.
- `Data/RelationshipMilestones.lua` lists the thresholds from 05.3.2.
  Time milestones link to the closing observation and carry the computed
  crossing time. Calendar anniversaries clamp to the last available day
  of a shorter month and require qualifying days or hours by that date.
  No notices or narrative choices are made here.

### Daily records (Phase 2.7, mock only)

`ChronicleDailyService.Read(library, bookId, fromDay, toDay)` returns a
detached projection of an inclusive local date range. Omit the last day
for one page. `Week(library, bookId, day)` returns the Monday through
Sunday containing that date. Empty pages retain their place. There is
no minimum event count, saved summary, narrative or new UI.

- `days` holds ordered pages. Each page has chronological `entries` and
  separate `context` IDs for technical evidence such as login, reload,
  logout, a group boundary or an unmatched exit. Read the adventure and
  standalone results once. Session lists overlap these and are not an
  additional source of daily entries.
- Entries contain a language-independent kind, counts and ordered
  `details` IDs. Adjacent level gains, discoveries and deaths can share
  a heading. Adjacent visits to one map can share a heading while
  retaining separate outings, rosters and activities. Each activity's
  `from` and `to` are inclusive positions in the entry's detail list.
  An item or level during a visit stays in its original sequence.
- A lone instance baseline remains context. As an initial interpretation
  of “immediately” in 04.5.2, keep a return as context only when a named,
  mapped `visit` is followed by its exit within ten seconds and the
  activity has no other observations. Discoveries, attempts, deaths and
  unclosed visits remain available as entries. No raw fact is removed.
- `details[id]` exposes the detached fact, original day, owning day,
  current entry and activity IDs where applicable, and received reactions.
  `people[ref]` holds only referenced character labels and known GUIDs.
  Use the original time in each fact. Labels are evidence, never grouping
  keys. Refreshing a page can show a late reaction without changing a
  frozen chapter.
- Store book and fact IDs for links. `Locate(library, bookId, id)` returns
  the owning day under the current rules, including a previous week.
  A heading's first ID or position can change after deletion or a late
  observation. Missing or foreign facts do not resolve. Reading never
  rewrites the calendar index.

### Phase 2.8 acceptance and cost

The feed checks ownership by timestamp, book and kind in the compact
header. Restoring known places from the feed no longer expands whole
rosters. A solo entry with no group snapshot bounds the backwards search
for an outing unless a group scan may have preceded it in the same second.
Long continuous adventures still read as far as the evidence requires.

`DeleteFact` and `ResetBook` remove linked feed entries, reactions and unused
participant references without recycling IDs or rerunning the import.
They remain internal operations for later confirmed reader actions.
Before deleting one fact, check the calendar and validate the surviving
rows in the affected book with the normal parser. Collect dictionary
references across books in the same pass. Equal rows after the timestamp
have identical references. Compare up to 1,024 distinct payloads at a
time and expand each participant list once per list format. Discard all
temporary sets after deletion. A damaged survivor cancels the operation
before the book or feed changes. No query cache or saved index is needed.
Unique rows still require a full scan, so keep deletion outside critical play.

The [client check](testing.md#chronicle-library) confirmed the version 13
import, version 14 conversion, reload and a new zone discovery on Forever
1.60.1.71542. See the [acceptance checklist](testing.md#phase-28-acceptance)
for the remaining client checks.

## Existing Chronicle

The owner's idea (2026-11-19): record the journey of the player and their friends
(level-ups, deaths, achievements and more), presented graphically "like a picture book", ideally
with live notifications. Status: recording, sharing between players, the notification and the
picture-book look are built and checked against the mock only.

- **Structure:** area and category `chronicle`, data via `ns.ChronicleService`
  (`Modules/Chronicle/ChronicleService.lua`) in `FamulusDB.chronicle` (account-wide, outside the
  profiles, at most 2000 entries, kind and values instead of text; see "Limit" below). Tabs "Everyone", "My journey",
  "Friends" (until 2026-11-24 "Companions"), "Groups" (since 2026-12-02, see "Groups" in
  docs/campfire.md) and "Settings"
  (until 2026-11-23 "Recording") (`layouts.chronicle`). In the project notes from before then, the
  chronicle's people are often still called "companions"; in the window and, since 2026-12-01, in
  the code they are "Friends" (`friends`).
  `Modules/Chronicle/ChronicleTextService.lua` formats entry headlines, details and friend
  names. Callers use `ChronicleService.Text`, `TextRun`, `Friend` and `Label`.
  Book chapters, feed stories and previews are prepared in `UI/ChronicleEntries.lua`.
- **New events (2026-12-14):** A new entry from another player gets a local, account-wide
  `unread` flag when added, even if it arrived late. Existing history, samples, duplicates
  and the player's own events do not add to the count. A level report replacing a friends
  list observation inherits its read state. A sparkle beside the time marks cards and light
  lines containing new events. The count is per event, including those in bundles.
  The sidebar shortcut opens Friends with the New events filter so delayed entries can
  be found beyond the normal paging limit. Leaving Friends or closing the window clears
  the flags for the entries loaded during that visit, across filters and pages. This tracks
  loaded pages, not individual scroll positions. Everyone can show the same highlights
  without clearing them. Reacting on a live feed card or celebration immediately
  marks the event as read. Opening the reaction picker alone leaves it unread.
  Checked against the mock only.
- **Limit (since 2026-11-25, the owner's go-ahead after closing issue #12):** at most 2000
  entries (`MAX_ENTRIES`), of them at most 1000 of others (`MAX_OTHERS`, entries with `who`),
  in `Trim` in `ChronicleService.lua`, on every new entry and on loading. Beyond 1000 of others
  their oldest goes; beyond 2000 in all the oldest entry of anyone. Before, the oldest entry
  went whoever it was from, and in a guild with many Famulus users the news of others would
  have pushed the player's own journey out within days (estimate: 40 members with about 10
  entries a day each). A pure "others go first" was rejected: with 2000 own entries no news of
  others would have been kept at all. The half is the assistant's decision. An existing file
  with more than 1000 entries of others loses their oldest on the next login. Checked against
  the mock only.
- **Book with rail (the owner's decision, 2026-11-23, chosen on the HTML mockup "Famulus
  Chronicle": variant A with "Bundle repeats" and "Chapter head on one line"):**
  The trigger was the first screenshot in the 1180 window: cards 428 px wide with about 170 px of
  text, four identical deaths one below the other, chapter heads over 100 px tall. Rejected: B, a
  wide book with cards up to 360 px and the player's own level-ups as a banner above the line.
  Checked against the mock only, not yet seen in game.
  - On the three story tabs the book is 600 px wide (`BOOK_W`, the size before the window was
    rebuilt); to its right, 28 px apart, a rail of 272 px (`UI.Rail`, `UI/Window/Rail.lua`; a tab
    provides it via `tab.rail`). It does not scroll with the book but on its own, in case it is
    taller than the window. During a search there is no rail; rows and cards then take the full
    width (`RowSetItem` is passed the width). "Settings" shows entries and the chosen one instead
    (see "Settings tabs" in `docs/window.md`).
  - "Everyone": card "This week" (level with number of level-ups, deaths, newly discovered zones,
    professions and milestones; only the character being played, last seven days, first name on
    the right; numbers, not a sentence: one was tried on 2026-11-30 and taken back, the owner:
    numbers read better there) and card "Friends" (alias, then time or day and the last event, so a long event is cut off
    rather than the time; level on the right). No online/offline since 2026-11-30 (the owner's
    request): Campfire's Nearby tab shows who is playing, so the line below the name has
    the row's whole width.
    "My journey": "This week" and "Professions" with points and bars. "Friends": one card per
    person with their "Stats" (until 2026-11-24 "Profile"; level, the four shared
    numbers), without shared numbers "No stats shared yet."; these cards no longer stand above
    the book.
  - Friends are everyone with an entry or stats (`ChronicleService.Friends`), most
    recently heard from first. Level: the higher of the last level entry and the profile.
  - A click on a friend (list or stats) shows only their events in the book; above it stands
    "Only events of …" with "Show all", a second click lifts the filter. Another tab, another page
    or closing the window forgets the choice (`chronicleWho`). If the fellows know the
    person (`FellowService.Find`, name in any spelling) and are switched on, "Your story" also
    stands there and opens their story. While Everyone is filtered to a friend, the player's
    weekly figures are hidden.
  - **My journey by character (since 2026-11-29, the owner's request):** the chronicle is
    account-wide, so My journey holds every own character. With more than one
    (`ChronicleService.Characters`: the one playing first, the others by their latest entry) the
    rail starts with a card "Character" and a dropdown (`kind = "select"` in `UI.Rail`), and above
    the book stand "All characters" and "Only <name>" (`window.journeyFilter`, the chosen one in
    the accent). The one playing is chosen at first; another tab, page or closing the window
    forgets the choice (`journeyCharacter`, `journeyAll`). An entry without `c` counts as the one
    playing in both the book and its weekly counts. The week follows the selected character,
    or sums the recorded events of all own characters when "All characters" is selected.
    Only the character being played shows a live level and profession ranks. Other selections
    show the number of recorded level-ups instead. Checked against the mock only.
    **One column (since 2026-11-29, after a UX review; the layout the owner's idea after a look
    in game):** the filtered book reads top to bottom. Every card is 400 px wide and centred on
    the line, which stays in the middle as in the zigzag and runs behind the cards; the dots sit
    in the gaps between them (26 px between two lines, `SINGLE_GAP`; 44 px where a card stands
    on either side, `SINGLE_CARD_GAP`, since 2026-12-07), all 5 px, without the stroke to a card
    (`UI.SingleRowBook`, `SINGLE_W` in `UI/Book/Layout.lua`). The line reaches 14 px above the first
    card and below the last and fades out there (`SINGLE_REACH`). In every book the line keeps to
    whole screen pixels and the dots sit on its middle (`lineX`, `center` in `SetChapters`):
    centred on a half pixel, the client had snapped the line aside and not the dots (seen in
    game, 2026-11-29). Tried first in game: the line at the
    left and the cards beside it, their widths by weight (the right edge frayed) or 440 px (the
    cards stood off the centred chapter heads). The zigzag stays for the whole book. The website
    does the same (`.is-single`).
    **Two books (since 2026-11-29, the owner's request):** the layouts are two widgets,
    `UI.ZigzagBook` and `UI.SingleRowBook` (`UI/Book/Layout.lua`), with the same `SetChapters`;
    they share chapter heads, cards, pictures, the line and the footer and differ only in where
    cards and dots stand (`ZIGZAG.Lay`, `SINGLE_ROW.Lay`). One person's events read in the single
    row: Chronicle › My journey (`tab.single`), Chronicle filtered to one friend, and "Your story"
    with the fellows; Everyone and Friends keep the zigzag. The window keeps one book for
    the chronicle and switches it (`book:SetLayout("singleRow" | "zigzag")`): the cards are made
    once and never freed, so two books would hold every card twice. The settings' pictures stay
    zigzag (two cards side by side fit the low stage). Checked against the mock only.
  - **By kind (since 2026-12-07, the owner's request):** Everyone, My journey and Friends carry
    a dropdown at the right of the row above the book (`window.kindFilter`, 180 px, tab flag
    `kinds`): "All events" or one group of kinds (`KIND_GROUPS` in
    `UI/Window/Areas/Chronicle.lua`, texts `c_kind_<id>`): progress (levels, abilities and
    riding, professions, milestones, achievements, PvP ranks, joined), dungeons and bosses,
    deaths, travel (zones only), items. Groups, because players tell "skill" from "profession"
    poorly; one group at a time. Narrowed, its text stands in the accent; a group with nothing
    in the book says `c_empty_kind`. It combines with the friend and the character chosen, and
    another tab, page or closing the window forgets it (`chronicleKind`). The rail's week is not
    narrowed. Checked against the mock only.
  - **Bundle repeats:** If deaths in the same zone or level-ups of the same friend follow
    each other directly in the book, they share one card (`SameRun`, `ChronicleRun` in
    `UI/ChronicleEntries.lua`; sentence from `ChronicleService.TextRun`): "Fallen 3 times in
    Darkshore" with the number in the corner of the picture, "Reached levels 21 to 22" with the
    highest level in the picture. Until 2026-11-25 all times stood below the line as small
    badges. The card now names the first and the last ("20:02 – 21:14", in its strip since
    2026-11-27, see "Weighting"); since 2026-12-06 only when they lie five minutes or more
    apart (`SPAN_MIN` in `UI/ChronicleEntries.lua`), else the first alone ("20:27 – 20:27"
    was seen in game, the owner).
    The player's own level-ups stay single. The number of
    events in the chapter head still counts every entry.
    Zones one person discovers one after another share a card too (since 2026-11-29):
    "Discovered 3 new zones", below it the zones in the order found, three at most ("A, B and
    6 more zones", `ns.NameList` with `ui_near_places_more`), no place in the foot.
  - **Full hours (since 2026-12-07, the owner's request):** where a full hour passes between two
    cards of a chapter, its time stands across the book between them (`story.mark`, set in
    `UI.ChronicleBook`): in the middle, in the chapters' book font and colour (14 px, `accent2`), with a faint dashed line (`dash.tga`, tiled) to each side in the
    trail's colour that fades out; the line down the middle breaks for it (`book.segments`).
    Both sides of the zigzag end above it and start again below it; in one column the card below
    it has no dot. One mark per gap, the hour the card above began in, so a gap of two hours shows
    only the later one. Only the chronicle's book, not the fellows'. Checked against the mock
    only.
  - **Chapter head on one line:** the time on the left (until 2026-11-24 the day), in the middle
    the title in the book font (22 px; until 2026-11-24 the zone), levels and number of events on
    the right, on the outside a line on each side that fades out towards the edge. About 36 px
    tall instead of over 100, with the route below it 30 px more. The ornament with the ember is
    gone.
- **A chapter is a play session (the owner's decision, 2026-11-24, on the canvas
  "Famulus Chronicle – Chapters", claude.ai artifact `Sp9tF6ba6wfgKroNqejVoT`: variant C):**
  Trigger: a chapter per day was named after the zone most of its entries named ("Today ·
  Feralas"), yet while playing you pass through several zones. The friends' zones were counted
  too, and midnight split a play session. Rejected: A (day with route), B (waypoints on the line;
  "the place matters less than the events themselves"), D (the most important moment as the
  title), E (levels as chapters). Checked against the mock only, not seen in game.
  - A new chapter begins after a break of two hours between two shown entries (`UI.BookSessions.GAP`
    in `UI/Book/Sessions.lua`). What counts is what the tab shows, so in the filtered book only the
    person's entries. There is no query of login and logout; a long break splits the
    session.
  - **Title** by the time of day the session began (`SessionTitle`): morning from 5, midday
    from 11, afternoon from 14, evening from 18, night from 23 o'clock. Until 5 in the morning the
    night counts towards the day before (`NIGHT_SHIFT`), so that a session until 2 o'clock stays
    "Last night" and is not called "Tonight". "This evening", "Yesterday afternoon"; older ones
    are named after the weekday ("Sunday night", the German "Sonntagnacht") and carry the date on
    the left instead of the time. Texts `c_when_<today|yesterday|day>_<part>`, `c_weekday_0` to
    `_6` (own weekday names, because it is unclear whether Forever knows
    `CALENDAR_WEEKDAY_NAMES`).
  - On the left from–to (`c_ch_span`), with only one time just that one.
  - **Route** below the head: the zones of the player's own entries in chronological order, as
    long as those entries belong to one character. A chapter with several own characters
    keeps its time and event count and omits the route and level range. The zones appear as
    badges with arrows (`chevron.tga`, rotated); a zone appears again when you return to it.
    Friends' zones do not count. If the row is wider than the book, the oldest zones give way to
    a "…". The route only knows zones in which something was recorded (whoever only rides
    through does not appear); recording every zone change would be possible but has not been
    asked for.
  - In game the route hit a bug the first time (`head.width`, see "Bug 2026-11-24"); fixed,
    after that the chronicle ran in game ("Works").
  - Since 2026-11-25 also in "Your story" with the fellows (see there). The chapter
    head is shared via `UI.BookSessions.SetHeading`. The fellows' books ("Groups" and
    "Your story") share `SessionChapters` in `UI/Window/Areas/Campfire.lua`. All books are drawn by `UI.ZigzagBook` or `UI.SingleRowBook`.
    The website shows it too since 2026-11-27 (see "Demos" in docs/website.md).
- **Picture book (2026-11-19):** The owner found the HTML draft "pretty cool already" and had it
  built that way. The three story tabs no longer show rows but a book
  (`UI.ZigzagBook`, `UI/Book/Layout.lua`; a tab provides it via `tab.book`, `Render` places it below the
  cards): per day (since 2026-11-24 per play session) a chapter with a heading, below it a
  line in the middle on which the events hang alternately left and right as cards, with a
  picture, a dot on the line and the time on the opposite side. The assistant's decisions, not
  yet seen in game:
  - A chapter was named after the zone in which most of its events take place; since
    2026-11-24 it is a play session with its own title (see above). There is no chapter number
    as in the draft (the book starts with the last 50 events, so a count would not be
    stable).
  - **Older events (since 2026-11-29):** the book shows 50 events (`CHRONICLE_ROWS`); below it
    a button "Show older events" (`c_more`) adds the next 50 (`O.chroniclePages` in
    `UI/Window/Areas/Chronicle.lua`, `onFooter` of `book:SetChapters`), up to four pages, 200 events
    (`MAX_PAGES` in `UI/ChronicleEntries.lua`, the owner's choice); then the closing line
    "Older events are kept, but not shown here." (`c_more_kept`). The limit, because card frames
    are never freed (the window keeps as many as the longest book it showed) and every event
    that comes in lays the whole book out again. The scroll position stays; another tab,
    another person, another page or closing the window starts again at 50.
  - Pictures are own icons (`skull.tga`, `swords.tga`, `peaks.tga`, `star.tga`, 64 px) or, for
    levels, the number; death and boss have fixed hues of their own, the rest follows the colour
    scheme. The player's own level-up is the milestone: larger card, accent border, accent mark
    on the left (the glow has been gone since the alignment with the options cards).
  - Every card names whose event it is in its strip, by name alone (see "Strip with name and
    time" below; until 2026-11-27 with the class icon, see "Class and name").
  - Headings and the level number are in the game's book font, read from the font object
    `QuestTitleFont` (`UI.SetDisplayFont`), so that every language gets its file; if the object
    is missing, the window's text font. `QuestTitleFont` exists in the Forever client
    (screenshot 2026-11-23, deDE: chapter headings in the book font). Italic type as in the
    draft does not exist.
- **Rework after the first screenshot (2026-11-19, four proposals by the assistant, all accepted
  by the owner):**
  1. **Name in the strip:** The heading of a friend event no longer names them in the book
     ("Received: Schlafsack" instead of "Mira receives: Schlafsack"); the name (or alias) stands
     with the initial in the sunken strip at the bottom (since 2026-11-25 in the card's head, see
     "Weighting"). `ChronicleService.Text(entry, true)` returns
     the heading without the name; since 2026-11-27 the live feed too names the person in a
     head row of its own (see "Three rows" under "Live feed"); `story.fullTitle` is gone.
     Since 2026-11-24 as "Alias (character name)", see "Class and name".
  2. **Icons fill the frame:** The frame now has only slightly rounded corners (5 px), the icon
     sits two pixels from the edge and is cropped more (10 % per side), so that the black
     built-in border of the game icons disappears.
  3. **Columns run independently:** The cards still alternate sides, but each side continues on
     its own, so that the sides interlock (before, each event took a row of its own). Only the
     dots on the line keep a distance (`DOT_GAP`) and stay in chronological order. On a side,
     two events stand 14 px apart (`GAP`), a card 32 px from what stands above and below it
     (`CARD_GAP`, since 2026-12-07, the owner: the head of the next card clung to the one
     before). The line now
     belongs to the chapter (`book.trails`); the time no longer stands freely on the opposite
     side (see below).
  4. **Number on icon:** Levels and profession milestones show their number on a darkened
     game icon (level: `UI.gameIcons.level`, profession: the profession icon) instead of on a
     flat tile. Since 2026-11-29 (the owner's choice) the level icon is `XP_Icon`, and levels
     10 to 60 show `Achievement_Level_<n>` (`level10` … `level60`) without a number on it: the
     icon has it. A friend's bundle ending on such a level shows its count in the corner instead.
  Seen in game (second screenshot): all game icons load, including the fixed ones for
  level, boss, zone and the riding icon from the spell. Improved afterwards (the assistant's
  decisions, not yet confirmed): the time stands at the end of the line below the heading
  ("in Tanaris  ·  22:07") instead of in the card's corner, where it took width from the heading;
  the dots on the line are smaller (22 px) and have a short stroke to their card, because with
  interlocking columns it is otherwise unclear which dot belongs to which side; the
  darkening under a number is stronger; sample entries do not name a chapter that has real
  entries.
- **The picture frame in the book was the same size for every event** (54 px; the owner's
  requirement, 2026-11-19). Since 2026-11-25 it has its own size per weight in the chronicle's
  book (since 2026-12-06 36 px for medium, 56 for heavy; light events are lines with 28), see "Weighting"; the fellows keep 54 px.
- **Weighting and structure of the cards (the owner's request, 2026-11-25; checked against the
  mock only, not yet seen in game):** Applies only to the chronicle's book. Every event there
  has a weight (`story.weight`, table `WEIGHT` in `UI/ChronicleEntries.lua`, sizes in
  `WEIGHTS` in `UI/Book/ChronicleCard.lua`):
  - **Light** (`low`): so far arrivals in new zones; **every light event is no card since 2026-12-06**, whatever kind `WEIGHT` makes light (a line has no reaction button, so a kind people react to is not light) (the owner: the three
    weights differed too little; what is trivial should take less room, so that what matters has
    it): no frame (`story.line`; the book draws nothing for it, `EventSet` in
    `UI/Book/Layout.lua`), but built like a card with its head outside (`UI.ChronicleLine` in
    `UI/Book/ChronicleCard.lua`, the owner's wording): above, whose it is (`story.whose`, the
    playing character's name too) and, as faint and right-aligned, when (name and time in the same quiet `textMuted`); 8 px below, a ground of
    the card's colour without border or light edge, which the book lays below the head (10 px inside the
    edge at the sides, 7 at top and bottom) with the card's picture made small (28 px,
    `UI.BookPicture`) and the headline without the level, beside the picture's middle; a
    bundle names each entry on a line of its own, in the order of time (`story.lines`), and the
    picture keeps its size at the top. As wide as every card. Tried on the way,
    all on 2026-12-06: one line without ground and a muted line icon, hugging the line; then
    two lines ("{Name} {time} / {Place} discovered"); then the card's ground, the picture, the
    time inside at the right of the name (too cramped), then the time alone above. Until then a light card (picture 40 px,
    heading 12 px), and deaths were light too.
  - **Medium** (`medium`): deaths (since 2026-12-06: friends react to them, and a line has no
    room for the button), profession milestones and everything the owner has not classified
    (challenges, items, abilities, profession learned; the assistant's decision). Picture 36 px
    (48 until 2026-12-06: the owner, on the ability card, wanted medium cards lower), heading 12 px Medium.
    **No foot (since 2026-12-06; heavy cards too, the owner: "the new design" for every card):**
    a card is as high as its picture or its text, whichever is taller, plus the room inside the
    edge; both stand in the middle. A heavy card keeps its larger picture (56 px), title and
    accent. The place joins the detail line ("at level 3 · Elwynn Forest"; a death since
    2026-12-06, the owner: "Fallen", below it the place, and only if anyone was there a third
    line with who ("with Mira", "fell together with Ori", `ChronicleService.Party`; not for a
    bundle), no level), the reaction button
    normally sits at the right. When the measured text is taller than the
    picture and reaction stacked together, the reaction moves under the
    picture. The title and detail then use the recovered width. Compact
    lines wrap within the book. Chapter labels and route plates have bounds
    and show clipped text on hover. Checked in the mock.
  - **Heavy** (`high`): bosses and level-ups, plus whatever the tables mark with `big`
    (riding). Picture 56 px. The previous milestone look: accent border, accent mark on the left,
    heading 13 px Medium. Implemented literally by kind: level-ups and bosses of friends
    are heavy too (before, only the player's own level-up).
  - **Structure next to the picture:** head, content, foot. The head names the person
    (`ChronicleService.Label`). Since 2026-11-25 (the owner's request) it is a row of its own
    above picture and text, flush with the picture, no longer above the text to the right of the
    picture; the row is a sunken strip across the full card width like the name at the bottom
    used to be (`sunken`, rounded at the top, a fine line at the bottom, 28 px tall).
    **No strip since 2026-12-06 (the owner, after the light events' lines):** name and time
    stand above the card, outside it, both in the quiet `textMuted` at 11 px (the name was a
    step brighter, `textDim`), the name from the card's left edge, the time at its right; 8 px
    below begins the card (`HEAD_GAP` in `UI/Book/ChronicleCard.lua`). A content builder
    returns how much of its height stands above the card as its third value, and the book lays
    the card's look (ground, border, glow, accent mark; the light top edge is gone since 2026-12-06, the owner) from there down
    (`FrameBelow` in `UI/Book/Layout.lua`); the light lines use the same and draw no ground of
    their own any more. The fellows' cards keep their strip. What follows on the strip is the
    state before.
  - **Strip with name and time, dots without icon:** The strip stands on every card of the
    chronicle, for the player's own events with the name of their own character
    (`ChronicleService.Character`; set in `ChronicleRun`). The name starts at the card's inner
    edge, above the picture's left edge, in `textDim`, a step brighter than the time in
    `textMuted`; `story.chip` is `{ text }` alone.
    Right-aligned in it the time (`story.when`), for a bundle the first and the last
    ("20:02 – 21:14"). The name runs up to the time and is cut off there; it is anchored to the
    time instead of given a measured width, so it follows when the font loads late (see "Font"
    in docs/window.md). **No icon of the kind (since 2026-11-27):** until then a 13 px icon of
    the kind stood there in the accent (before 2026-11-25 on the dot on the line). It told
    nothing that picture, heading and weight do not already say, and the time took the foot's
    room from the place: a light card is 222 px wide, which left about 106 px beside the
    reaction button for "21:18 · Rotkammgebirge" (seen cut off in game). With a bundle's span
    the name gets less room; the alias stays readable, the brackets go first.
    **No class icon (since 2026-11-27):** first the circle with the initial went (2026-11-25),
    then the class icon (18 px) that stood left of the name: in game it was hardly more than a
    dark speck and pushed the name off the picture's edge. Tried and dropped the same day: the
    name in the accent. It became the loudest thing on every card, louder than the headline,
    took the accent's meaning ("active / here": the milestones' border, a given reaction) and
    did not tell people apart, every name being the same yellow. The rail keeps its class
    icons. The dots on the line are glowing dots in accent colour like the former
    "x of y active" display (`UI.GlowDot`, glow three times the size of the dot), in
    all books, so also with the fellows (book design). The book sets the size by
    weight (`DOTS`: light 5, medium 7, heavy 9 px; without weight medium, with `big`
    heavy; the owner's request, the assistant chose the sizes). **Since 2026-11-30 only a heavy
    event's dot glows** (`DotLook` in `UI/Book/Layout.lua`; the owner chose it from the
    assistant's proposal to calm the timeline): a medium dot is a plain accent square, a light
    one `textMuted`; the stroke from dot to card is `divider` instead of `accentLine`, and the
    line itself `accentTrail` at 0.18 instead of 0.28. The website's demo does the same
    (`.story--high .story__dot`, `--accent-trail`); its heavy dots have the soft glow only,
    without the square ring they had. A milestone's accent mark at the card's left edge is short
    and at the top, beside the name (`event.bar`: 22 px, 6 px below the edge; before, the whole
    card but for 14 px at each end; the website's `.story.is-big .story__card::before` the
    same). The owner's choices, seen in game for the dots.
    The foot names only the place (`story.place`, "Darkshore"); a card without a place and
    without a reaction button has no foot.
  - **Height by content, equal edges (the owner's request after the first screenshot,
    2026-11-25):** The first version kept the head row free even without a name and always kept
    two lines of text free, and tied padding and picture size to the weight; in game that looked
    hollow and restless (empty areas, picture and text in a different place per weight). Since
    then the card is as tall as picture or text plus padding at top and bottom. At the sides all
    cards have the same padding (`SIDE`), the picture is left-aligned, and the text always keeps
    the same distance from the picture (`TEXT_GAP`; three sizes 40/48/56, left-aligned and fixed
    distance at the owner's request, 2026-11-25; a picture column as wide as the largest picture
    left too much space on light cards). So the text edge moves with the picture size. Picture
    and text start at the same height, the foot ends with the picture if the picture is taller
    (the owner's request, 2026-11-25; before, both were centred on each other and had
    different distances from the top edge).
  - **One width for all since 2026-12-06** (the owner, once the cards had lost strip and
    foot: the shares by weight frayed the edges at the line and outside; picture, title and
    accent tell the weight now): every card, light lines included, is as wide as its side of
    the book; `WIDTHS` and `story.wide` are gone. Before:
  - **Width by weight, set by the book (the owner's request, 2026-11-25):** The
    feature only passes `story.weight`; the zigzag turns it into the card's width (`WIDTHS`
    in `UI/Book/Layout.lua`: medium 90 %, heavy 100 % of its book page; the shares are
    the assistant's decision). A narrower card hangs on the line, so that the
    stroke from the dot reaches it. Without weight (fellows) the card is as wide as
    before. The content is passed the width and adapts to it. The weight only affects picture
    size, padding at top and bottom, heading and accent. Since 2026-11-25 (the owner's request
    after a screenshot: with HIGH the distance to the name bar was larger than with MEDIUM and
    LOW) the book sets the inner padding, `UI.BookPad` (14 px), the same on all sides, for every
    weight and below the name bar. Measured from the outer edge; because the hairline and the
    highlight edge at the top inside each take about one pixel and the name bar's line lies
    inside the bar, there is one pixel less below the name bar (every card of the chronicle has
    the bar at its top, so nothing needs the one pixel more at the top any longer). Re-measured on the screenshot of 2026-11-25 (visible before: below the
    bar 32, at the sides 30, at the top 27 screen pixels); the weight now only affects width,
    picture size, heading and accent. A light card with two lines of text can therefore be taller
    than a medium one with one. The fellows have kept their own padding (12, for
    milestones 15 px). The assistant's decisions in detail; not yet seen
    in game. The sunken strip with the name below the card
    is gone; the fellows keep their strip (`story.foot`).
  - **The place never stands in the text, except for a zone discovered:** The book reads the
    sentences with the zone hidden (`Placeless` in `UI/ChronicleEntries.lua`): "Fallen" instead
    of "Fallen in Darkshore". The line below a boss drops "in Uldaman" and keeps "with Mira and
    Tom". A zone discovered is its place (since 2026-11-29, after a UX review: "Discovered a new
    zone" said nothing, the zone stood small in the foot): the book's headline names it,
    "Discovered Feralas" (`c_zone`), and the foot stays empty; so does the rail's line of a
    friend. Since 2026-11-27 the live feed uses the placeless wording ("Discovered a new zone",
    `c_zone_nowhere`) and names the place first on its detail line (see "Three rows").
  - **The book sets the design, each feature the content of its cards** (the owner's
    requirement, 2026-11-25, after the first version had also rebuilt the boss cards in "Your
    story": "that way each feature can decide for itself what the card's content is, but we
    always have the same book design"). The book only knows
    chapters, line, dots and the card's style (background, hairline, highlight edge, glow under
    the mouse, accent via `story.big`, click). The content is built by `story.content(part, story,
    width)` into a frame of its own in the card and returns its height; the card grows with it.
    Per builder function each card has its own frame, which is reused (hence
    the same function for all cards of a kind, no new closure per story). Contents:
    `UI.ChronicleCard` (`UI/Book/ChronicleCard.lua`, set in `ChronicleRun`) and `UI.FellowCard`
    (`UI/Fellows.lua`, set in `SessionChapters`; look as before, in the mock card by card
    the same height as on `main`). Shared building block: the picture frame (`UI.BookPicture`,
    `UI.SetBookPicture` in `UI/Book/Layout.lua`: game icon, own icon, number, count badge,
    tooltip). `ChronicleEvent` still only supplies the data, also for the live feed, which is
    unchanged.

- **Pictures are game icons (the owner's request, 2026-11-19):** They are square and there are
  very many; the own drawings (`skull.tga` etc.) now only appear as a fallback and on the chips
  of the live feed's kinds in its settings (until 2026-11-27 also small in the card's strip).
  Order (`EntryTexture` in `UI/ChronicleEntries.lua`):
  1. the icon stored with the entry (`entry.icon`, a file ID): for professions
     from `GetProfessionInfo`, for challenges from `GetAchievementInfo`; it is shared;
     for the first time in an instance and clearing it, the instance's own icon by its map ID
     (`entry.map`, see "Instance icons");
  2. the icon of the item (`C_Item.GetItemIconByID`) or of the spell of an ability
     (`C_Spell.GetSpellTexture`);
  3. the icon of the kind from `UI.gameIcons` (`UI/Theme.lua`): death, boss, PvP rank (a
     banner, the number stands on it), dungeon or raid (a key), zone, challenge, profession,
     ability, mount, item.
  The names in `UI.gameIcons` are icons from Vanilla and not checked in game in the Forever
  client; `/fam test` reports per kind (group `media`, "icon …") whether the client has the file.
  The icons are not tinted and do not follow the colour scheme; the frame around them does.
- **`ownJourney`:** `PLAYER_LEVEL_UP`, `PLAYER_DEAD`, bosses from `ns.BossService`, `ACHIEVEMENT_EARNED` and
  `ZONE_CHANGED_NEW_AREA`. A zone leaves exactly one "arrival" per character
  (`FamulusCharDB.zones`), and only when the character newly discovers it (the owner's request,
  2026-11-19):
  - When switched on, the feature reads the world map and pre-marks every zone with an explored
    part as known (`C_Map.GetMapChildrenInfo` below the top map,
    `C_MapExplorationInfo.GetExploredMapTextures`). If that fails (for example in an instance),
    the next zone change tries again. If the API is missing, "for the first time since the
    chronicle has been running" applies as before. Whether both functions answer like this in
    the Forever client is not checked in game.
    **Parts every character has (since 2026-12-01):** Selma, a new level 13 human, had
    Moonglade and Alteracgebirge in her list without a visit. In game, `GetExploredMapTextures`
    gave one ordinary part for each (not shown under the mouse), and all four characters of the
    account had both, a bank character in Stormwind among them. So a zone counts only with more
    uncovered parts than `ChronicleService.mapBaseline` names for it
    (`Modules/Chronicle/Data/MapBaseline.lua`: world map ID to the parts every character has;
    1450 Moonglade, 1416 Alterac Mountains, IDs and names confirmed in game). Migration step 4
    forgets both zones, by name and key, in every character's list once; whoever was there has
    more parts uncovered and is marked again at the next login. Parts the map shows only under
    the mouse (`isShownByMouseOver`, Blizzard's `MapExplorationDataProvider`) do not count
    either (`Uncovered` in `OwnJourney.lua`); none is known in Forever so far. Checked against
    the mock only: whether a druid who was in Moonglade has more than one part.
  - **Places the map cannot tell (since 2026-12-01):** cities have no fog of war, so the map
    gives them no explored part, and instances are no zones of the map. After the character's
    saved data was lost (the owner emptied Kip's during development; Stormwind came again as
    "for the first time"), `FamulusCharDB.zones` is filled anew from the chronicle: every
    `zone` and `instance` of the character's own entries (`PlacesBefore` in
    `ChronicleService.lua`, as `SeeBoss` does for bosses). An instance is no first time either
    when the server counts a kill of its last boss (`ChronicleService.BeenInside`,
    `ChronicleService.instanceKills` in `Modules/Chronicle/Data/InstanceKills.lua`: map ID to
    the statistics of `finalBosses`, map IDs from the DungeonEncounter table); this also holds
    for a character that played before Famulus. Limits: a city with no entry of the character
    and an instance whose last boss it never killed (or that has no statistic) still come
    once. **Flight paths tell nothing** (in game, 2026-12-01): `C_TaxiMap.GetTaxiNodesForMap`
    answers without a flight master, but lists every node of the continent, the other
    faction's and old test nodes included, all with `isUndiscovered = false`. Quests would prove
    a city (`C_QuestLog.GetAllCompletedQuestIDs`) but need a table of quest IDs per city; not
    built. Checked against the mock only.
  - **Known by map ID too (since 2026-12-01):** a name changes with the client's language, and
    Forever's German client is partly untranslated ("Moonglade" beside "Alteracgebirge"; Kip's
    list held "Elwynn Forest" and "Wald von Elwynn"). So a zone is also kept under a key the
    same in every language (`ns.ZoneKey()` in `Core/Init.lua`, built by `ns.PlaceKey`, the one place that knows the form): `m<map ID>` of the world map's
    zone, `i<map ID>` inside an instance (`GetInstanceInfo`), in the same `FamulusCharDB.zones`
    beside the name. A place is known if its name or its key is (`SeeZone(zone, key)`); the
    pre-marking by the map writes keys too, and the entries' `map` gives their instances' keys.
    Old lists of names stay valid, no migration step: at every pre-marking a zone of the map
    (cities included) whose name the list holds gets its key (`ChronicleService.ZoneSeen`), in
    whatever language the client speaks then. A migration step would have run once, in one
    language. Instances known by name only get no key this way (the map has no instance IDs);
    a language change before the next visit still brings them once, unless the server counts a
    kill of their last boss. Checked against the mock only.
  - **Which name a zone has (since 2026-11-29):** `ns.Zone()` (`Core/Init.lua`) names the zone
    as the world map does: the first map of type Zone from the player's map upwards
    (`C_Map.GetBestMapForUnit`, `GetMapInfo`). `GetRealZoneText` names an inn by itself (in game,
    2026-11-29: "Lakeshire Inn" inside the inn of Redridge), so an inn was written down as a new
    zone and stood in the route. Now the arrival is Redridge Mountains, the same name the
    pre-marking reads from the map. Inside an instance, and where the map tells nothing, it is
    still `GetRealZoneText` (the instance's name). Everyone who asks for the player's zone gets
    this: the entries' places, the live feed, the fellows' groups and "Nearby". Old
    entries keep their names. Not checked in game: caves and the cities.
  - On a flight (`UnitOnTaxi`) nothing is written and nothing is marked as seen. After
    landing (`PLAYER_CONTROL_GAINED`, one second later) the landing place is checked like a zone
    change.
  - **Professions (the owner's request, 2026-11-19):** `SKILL_LINES_CHANGED` with
    `GetProfessions` and `GetProfessionInfo` (both in the Forever client's UI source code, folder
    `Camelot`; not checked in game). Kinds `profession` (profession learned, picture: hammer
    `hammer.tga`) and `skill` (milestone every 75 points, picture: the number). The last state per
    profession is in `FamulusCharDB.skills`. A profession that shows up for the first time with
    75 or more points already existed before the chronicle and is only remembered; switching on
    creates no entry. Both kinds are shared (`FIELDS` in `Sharing.lua`); the profession name
    travels in the sender's language. This includes the two main professions, First Aid, Fishing
    and Cooking.
    **A profession learned, in the book since 2026-12-06** (the owner): like an ability's card,
    a quiet line "Profession learned" above (`c_learned_profession`, `story.kicker`) and the
    profession as the title; the milestones every 75 points keep their sentence.
    A click on the card opens the profession window (the owner's request):
    `C_TradeSkillUI.OpenTradeSkill(skillLine)`, not in combat (`story.onClick` in `UI/Book/Layout.lua`,
    the card glows under the mouse). For friends the click opens their recipe book following
    Guildy's pattern (`Game/TradeSkill.lua`, `OpenBook`): the profession link can be built
    directly, `trade:<guid>:<spell>:<skill>`, and `SetItemRef(link, text, "LeftButton")` opens
    Blizzard's window. The GUID comes from the friends list or guild roster at the time of the
    click (`ChronicleService.BookLink`), the spell per profession from `LINK_SPELL` (Mining:
    Smelting; Herbalism, Skinning and Fishing have no book and are not clickable). Only works
    while the person is online (according to Guildy also only on the same shard); otherwise a
    chat line says so. Professions of the player's own other characters are not clickable. The
    assistant's earlier statement that other players' professions could only be opened via a
    posted link was wrong.
    Not checked in game.
  - **Abilities (the owner's request, 2026-11-19):** What the character learns and can be
    recognised by its spell is in a table: `ChronicleService.abilities`
    (`Modules/Chronicle/Data/Abilities.lua`) with `id`, `spell`, optionally `skill`
    (`{ line, rank }`, fallback via `C_SkillInfo.GetSkillLineInfoByID`), `also` (other spells
    that count as the same ability, another race's version), `class` (only this class asks for
    it), `sentences`, `picture` (name in `UI.media`) and `big` (milestone in the book).
    `ownJourney` checks the table in a loop on `SPELLS_CHANGED` and `SKILL_LINES_CHANGED`
    (`CheckAbilities`), only rows of the character's class (`UnitClass`) it has not learned yet.
    Since 2026-11-29 it checks `C_SpellBook.IsSpellKnown` in the player spellbook. The original
    `IsPlayerSpell` lookup is a fallback for clients without that API. The mock exercises the
    spellbook lookup with the compatibility function absent.
    One kind `ability` for all: entry `{ ability = "<id>", name = <spell name>, level }`, state
    in `FamulusCharDB.abilities`; what is already learned when switching on is only remembered.
    - **A new ability is one row in the table.** The sentence names the spell as the reader's
      client names it (`C_Spell.GetSpellName` of `spell`; "Learned Bear Form", the texts
      `c_profession`/`c_their_profession`), otherwise with the name sent along. Only a row with
      `sentences` (riding) has its own `c_ability_<id>` and `c_their_ability_<id>` in every
      language; the test checks that the others have none. The book shows the spell's icon and
      tooltip; if the client has no icon, the picture is `picture`, without one the sparkle.
      **The book's card since 2026-12-06** (the owner): above the title a quiet line "Ability
      learned" (`story.kicker`, 11 px `textMuted`, 2 px above the title; `c_learned_ability`,
      riding too), the spell's name as the title (`ChronicleService.AbilityName`), no level. The
      first try had them the other way round. The live feed and the rail keep the sentence,
      which there is the only place the name stands.
    - `riding` (spell 33388) and `ridingFast` (33391), both with horseshoe (`horseshoe.tga`) and
      as a milestone, fallback via skill 762 from 75 or 150 points.
    - **Class abilities (since 2026-11-27):** what a class quest teaches, for every class; the
      table names the level per row. The class mounts (paladin, warlock) are milestones with the
      horseshoe like riding. The Forsaken paladin's steeds are `also` of `warhorse` and
      `charger`; the sentence then names the main spell. The shaman's totems are items (see
      "Special items"); Ghost Wolf (2645, level 20) is the trainer's, taken for the shaman
      since 2026-12-06 as cat form is for the druid. Moonkin is a talent, not a quest; a talent reset and relearning it
      writes nothing again. Poisons fall back on skill line 40.
      - The IDs come from Wowhead (Classic and Forever) and warcraft.wiki.gg, researched by the
        assistant; none checked in game. `/fam test` names every spell and item the client does
        not know (group `chronicle`, `CheckChronicleIds` in `Core/SelfTest.lua`); such a row
        is never recorded. Doubtful: `elunesGrace` (2651, reworked in Forever), `feedback`,
        `senseUndead`, `summonIncubus`.
      - Missing for want of IDs: the priests' Forever racials Divine Grace (human, 10),
        Confounding Flash (gnome, 10), Contingency Plan (gnome, 20); class quests of the
        Skyborne; Teleport: Moonglade (unclear whether quest or trainer). Left out on purpose:
        the mage's Study (Forever, for library books), the hunter's further pet spells and the
        totem spells (one entry per quest), level-60 quest weapons.
    - If a version does not know a friend's `id` (newer addon), it shows the
      spell name sent along ("… learns Swimming").
    - Only `ownJourney` queries learned spells. Since 2026-12-15 `ProfessionService.List`
      reads the player's professions (name, icon, points, maximum, skill line) for
      `ownJourney`, the rail and the exchange editor at the campfire.
  - **Special items (the owner's request, 2026-11-19):** the same principle via the
    item ID. Table `ChronicleService.items` (`Modules/Chronicle/Data/Items.lua`) with `item` (ID), optionally `class`, `picture`
    (default: chest, `chest.tga`) and `big`. `ownJourney` checks on `BAG_UPDATE_DELAYED` with
    `C_Item.GetItemCount(id, true)` (bags and bank) and only queries items the
    character has never had (`FamulusCharDB.items`); once they have all of them, the event costs
    nothing. Kind `item`: `{ item = <ID>, name, level, zone }`. The sentence names the item the
    way the reader's client names it (`C_Item.GetItemNameByID`), otherwise with the name sent
    along; there are no sentences of their own per item. **A new item is one row in the
    table.** What is already in the bags when switching on is only remembered. So far: 211527
    (the German "Schlafsack", a sleeping bag; ID from the owner) and the shaman's four totems
    from their class quests (5175 to 5178, `class = "SHAMAN"`). In the book an item shows the
    icon the game gives it (the owner's request; `C_Item.GetItemIconByID`, `story.texture` in
    `UI/Book/Layout.lua`): in its own colours, so without `UI.Tint`, with a cropped edge in the round
    frame. If the client knows no icon, the chest stands in the picture. This is
    the only place where the book shows a game texture instead of an own icon.
    The mouse over the picture shows the game's tooltip (the owner's request): for
    items `GameTooltip:SetItemByID`, for abilities from the table `SetSpellByID`
    (`story.item`, `story.spell`). Only such pictures catch the mouse; others do not. An
    ability this version does not know has no tooltip (the spell ID does not travel along).
    Not checked in game; an item that is used up immediately on receipt
    or never reaches the bags is not detected this way.
    **The book's card since 2026-12-06** (the owner): like an ability's, a quiet line "Item
    received" above (`c_received_item`, `story.kicker`), the item's name as the title
    (`ChronicleService.ItemName`), no place and no level (a card with a kicker names no place).
    Item names are often long; the owner asked for the full width, which every card has since
    the widths were made one. The live feed and the rail keep the sentence "Received: …".
  - **First victory and instance cleared (the owner's request, 2026-11-28):** A boss the
    character defeats for the first time carries `first = 1` ("Archaedas defeated for the first
    time"); known bosses are in `FamulusCharDB.bosses` by encounter ID. The first call takes the
    character's boss entries already in the chronicle as known, so a kill from before the
    chronicle counts as a first. The last boss of an instance (`ChronicleService.finalBosses` in
    `Modules/Chronicle/Data/FinalBosses.lua`,
    one row per wing) makes the entry "Uldaman cleared" instead: `instance` carries the
    instance's name (`GetRealZoneText` inside it), on every clear, not only the first. Both
    fields are shared; older versions drop them and show the plain boss.
    **True first clears from the server (issue #146, since 2026-11-29; checked against the mock
    only):** `first` only knows kills since Famulus runs. The server counts kills of each last
    boss from the character's first on: statistics category 14821 "Boss Kills"
    (`ChronicleService.BOSS_KILLS`), one statistic per dungeon's last boss. Its ID stands in
    the boss's row of `FinalBosses.lua` in place of `true` (from the client's Achievement table,
    build 1.60.1.71139 on wago.tools, matched by name; 26 bosses have one). Without one: the
    Scarlet Monastery's Graveyard, Library and Armory, Dire Maul East and West, Stratholme's
    living side, five of Forever's own dungeons and every raid but Onyxia; Hyjal Summit and
    Barrow Deeps have statistics but no row yet. `ownJourney` reads the count two seconds after
    the kill (`KILLS_DELAY`, only the feed waits for it) by category and position, as Forever's
    window does (`GetStatistic(category, index)` returns quantity, skip and ID;
    `ChronicleService.BossKills`, "--" counts as none). A count of exactly one sets
    `firstEver = 1`: "Uldaman cleared for the first time" (`c_cleared_first`), in the book and in
    the party chat. Not shared, so friends see the plain clear. If
    the server counts the kill later than two seconds, a second clear can pass for
    the first. `/fam test` (group `chronicle`, "boss kill counts") says whether the client finds
    every statistic. Not checked in game.
    **`BOSS_KILL` does not come in Forever's dungeons** (in game, 2026-11-29: the Deadmines
    cleared in a group, neither the chronicle nor the fellows' group counted a boss;
    on 2026-11-23 the same character's run there had no boss either, while OneForAll's run
    tracker counted four). Both events are declared alike for Forever (API docs, build
    1.60.1.71037), but no UI of Forever's own uses either: the boss banner that listens to
    `BOSS_KILL` (`BossBannerToast.lua`) loads only in retail.
    **Bosses come from `ns.BossService`** (`Core/BossService.lua`, the idea from OneForAll's run
    tracker, no code taken; OneForAll is GPL-3): it listens while a feature with `OnBoss` is on
    (`ownJourney`, `rememberFellows`) and tells each boss once, by `feature:OnBoss(encounterID,
    name, signal)`. Ways: a won `ENCOUNTER_END` (`success == 1`) or `BOSS_KILL`; inside a dungeon or raid
    also `UNIT_DIED` and `PARTY_KILL` by the NPC ID in the dead unit's GUID, and looting a boss
    (`LOOT_OPENED`, `GetLootSourceInfo`, every corpse of a slot from area loot). The NPC IDs are in `Core/Data/BossCreatures.lua`
    (`BossService.creatures`, 240 bosses of all dungeons and Onyxia, with their encounter rows
    and English names; facts from OneForAll's dungeon data, matched by name). One NPC per
    encounter (the test checks it): in a fight of several bosses (Ukorz and Ruuzlu, the Lost
    Vikings, Doom'rel and Anger'rel, Rend and Gyth) only the one the encounter is named after,
    or the first to fall would end the fight and clear Zul'Farrak with Ukorz alive. A boss with several
    encounter rows (Classic Era's and Forever's) is named by its last ID on every way, so it is
    one boss (`FinalBosses.lua` has Thermaplugg's 2940 for that). The ways tell one kill together:
    signals within 30 seconds (`ECHO`) merge unless a fresh encounter start separates them.
    Loot alone counts only once per boss until a different instance or an hour outside
    (`RESUME`). This conservative filter can miss a repeat known only through loot.
    It does not determine run boundaries. A GUID signal is recorded
    immediately. The feed waits at least a second (`WAIT`) because `UNIT_DIED` comes
    before `ENCOUNTER_END`, and the encounter's name is in the client's language. Without the
    encounter and without a unit of that boss in sight at its death (`target`, `mouseover`,
    `focus`) the name is the English one from the data. Left out: the XP line in the chat and a boss
    seen lying dead (OneForAll uses both); a boss without an encounter row (Arugal's
    Voidwalker) is not counted. OneForAll's notes say the client hides most GUIDs in Forever's
    dungeons, so the GUID ways may say nothing there. In developer mode every boss writes a line
    `BOSS` with its way into the `devLog`. None of it checked in game. The encounter IDs come from the
    client's DungeonEncounter table (wago.tools, Forever build 1.60.1.71139), none checked in
    game. Forever's nine new dungeons are in it too (since 2026-11-28): their last boss is the one
    the table orders last (`OrderIndex`), which the guides on Wowhead and Mobalytics confirm. A
    tenth map with encounters (3002: Deathulus, Crushfist Bloodbreaker) has no name in the map
    table and is left out.
  - **First time in a dungeon or a raid (the owner's request, 2026-11-28):** A zone the
    character discovers while `IsInInstance` says `party` or `raid` is kind `instance` instead of
    an arrival: `{ instance = <name>, level }`, with who came along as for a boss (`with` or
    `others`, not shared). The name stands in `instance`, not `zone`, so the book, which leaves
    the place out of the sentence, still names it ("First time in The Deadmines"). It uses the
    same list as the zones (`FamulusCharDB.zones`), so a dungeon visited before this version is no
    news. Picture: shield, in the colours of a boss; weight high; reactions `cheer strong fire`;
    a switch in the live feed, on by default. Not checked in game: whether
    `ZONE_CHANGED_NEW_AREA` fires on entering an instance in Forever, and whether
    `GetRealZoneText` names the instance there.
  - **Instance icons (the owner's request, 2026-11-29):** the first time in a dungeon or raid
    and its clear show the instance's own game icon, mostly the one retail gives its
    achievement (the last boss): `ChronicleService.instanceIcons`
    (`Modules/Chronicle/Data/InstanceIcons.lua`), by map ID, an icon name or a file ID (Gnomeregan:
    Blizzard's file name has a space before `.blp`). Found via retail's Achievement table and the
    community listfile; Forever's own Achievement table has no dungeon achievements. The map IDs
    are those of Forever's Map table (the classic ones unchanged). Forever's nine own dungeons have
    no icon and keep the kind's; Blackrock Spire is one map, so lower and upper share the upper
    one's icon. The entry carries `map` (`select(8, GetInstanceInfo())`), shared with friends;
    older entries without it keep the kind's picture. `/fam test`, group `media`, "instance
    icons", names any the client lacks; only Onyxia and Upper Blackrock Spire are known to be in
    the client (Forever's own Achievement table uses them). Checked against the mock only.
  - **Mounts (the owner's request, 2026-11-28):** `NEW_MOUNT_ADDED` with
    `C_MountJournal.GetMountInfoByID` (the collections with the mount journal load in Forever,
    `Blizzard_Collections/Camelot`). Kind `mount`: `{ mount = <mount ID>, name, icon, level, zone }`;
    the sentence names the mount as the reader's client does, otherwise with the name sent along.
    The picture is the mount's icon (`icon`), else the horseshoe; weight high; reactions
    `cheer clap fire`; a switch in the live feed. A mount whose spell is an ability of
    `ChronicleService.abilities` (the paladin's and warlock's class mounts) is not told again
    (`AbilityBySpell`). Nothing is pre-marked: the event only comes for a mount just learned.
    Not checked in game: whether the event fires in Forever and whether a bought mount reaches
    the journal at once.
  - **PvP ranks (the owner's request, 2026-11-28):** Forever keeps the honour ranks of old as
    a renown track of its own, faction 2800 (`Blizzard_UIPanels_Game/Camelot/PVPRankFrame.lua`).
    `MAJOR_FACTION_RENOWN_LEVEL_CHANGED` for that faction with a higher rank than before is
    kind `pvpRank`: `{ rank, name }`, "PvP rank 6 reached", below it the title as Blizzard's
    window builds it (`GetText("PVP_RANK_<Enum.PvPRanks.Rank_1 + rank - 1>_<1 Alliance, 0 Horde>",
    UnitSex("player"))`). The title travels along as the one who reached it saw it (it depends
    on their faction and sex). A rank lost (decay, a new season) is no news. The picture shows
    the number, like a level; weight high; reactions `cheer strong fire`; a switch in the live
    feed. Not checked in game: whether the event fires for the PvP track and the titles.
  - **Milestones from the game's statistics (the owner's request, 2026-11-29):** a statistic
    passing a mark is kind `milestone`: `{ milestone = "<id>", count = <mark>, level, zone }`,
    "Hugs given: 100". The rows are in `ChronicleService.milestones`
    (`Modules/Chronicle/Data/Milestones.lua`: `id`, `stat`, `at` = the marks, `money` = the marks
    are gold, `picture` = a name in `UI.gameIcons`: a kind's icon, or one only milestones use
    such as `gold`, `INV_Misc_Coin_02`); **a new milestone is one row plus its text
    `c_ms_<id>`** in every language. So far 22: deaths, falls, drowning, Hogger, creatures and
    critters killed, quests done and given up, hugs, facepalms, /lol, /violin, hearthstone, flight
    paths, food, fish, duels won and lost, epics looted, gold earned, most gold owned, gold spent on
    flights. The IDs come from the Forever client's Achievement table (wago.tools, build
    1.60.1.71139, rows with the statistic flag; 205 statistics, none for gold spent on repairs).
    - The texts are "label: number" (`c_ms_<id>`, a friend's `c_their_milestone` "Mira – …"), so
      they need no plural or gendered forms in any language; the number through
      `BreakUpLargeNumbers`. A row this version does not know shows `c_ms_unknown`.
    - **Reading:** the client tells no change of a statistic and lists them only by category
      (`ChronicleService.Statistics(wanted)` walks them all; sharing's stats use it too).
      `ownJourney` reads them 5 seconds after what may change them, several moments sharing one
      reading (`MilestonesSoon`): death, money, leaving combat, a quest turned in or given up, a duel, the
      player's own emote (`CHAT_MSG_TEXT_EMOTE` by the sender's GUID), bags changed, a new zone
      or landing. `FamulusCharDB.milestones = { [id] = <highest mark passed> }`; the first look
      at a row only takes note (`PassMilestone`), so marks passed before are no news, also for a
      row added by an update. Only the highest mark passed in one reading is told. The first look
      comes with the first such event after login, not by a timer (nothing runs while idle).
      Not checked in game: whether the statistics are there by then; if the client reads 0
      before its data arrives, old marks would come as news once.
    - Money: Forever writes it with the client's coin letters, "13G 39S 58K" on a German client
      (seen in game, 2026-11-29); `StatisticValue` reads it as copper by `GOLD_AMOUNT_SYMBOL`,
      `SILVER_AMOUNT_SYMBOL`, `COPPER_AMOUNT_SYMBOL` (else g, s, c); a letter that is no coin
      gives nil. `/fam test`, group `chronicle`, "milestone statistics", shows the three letters
      and each row's name, raw text and number.
    - **In game (2026-11-29, deDE, Kip):** the client knows all 22 statistics; a statistic never
      counted reads "--", which counts as 0, so its first count is news ("Done in by Hogger: 1";
      before a review found it, that first look only took note of the 1). The first look took note of 2,125 creatures and 205 quests without an
      entry; giving up the 25th quest wrote "Abgebrochene Quests: 25" and sent it to a guild
      member. It came only after a `/reload`, so `QUEST_REMOVED` reads them too since then.
      Not seen yet: an emote milestone (`/hug` at a target), money milestones with the coin
      letters, a friend's milestone in the book.
    - Picture: the row's game icon (`picture`), else `INV_Scroll_03`; the money rows the coins,
      the flight paths the zone's map (`INV_Misc_Map02` since 2026-11-29, the owner's choice,
      for zones too; before `INV_Misc_Map_01`); weight medium; reactions
      `clap cheer heart`; a switch in the live feed (on). Shared with friends. Checked against
      the mock only.
  - The kind-specific identifiers in `ChronicleRecordingService.marks` distinguish
    same-second observations, including different bosses and challenges.
    A friend's entry keeps the time the friend wrote
    (see "Numbers and times that come in" in [sharing.md](sharing.md)).
- **Sample entries (2026-11-19):** `/fam chronicle demo` writes 21 made-up entries over three
  days (own ones and from two made-up friends, every kind at least once; since 2026-11-23 also
  three deaths in a row and two levels of a friend, so that the bundling can be seen; since
  2026-11-24 at the owner's request also a third friend, Lysa, and stats with
  level and statistics for Mira, Borin and Lysa, so that the "Friends" tab shows something; a
  real friend's stats of the same name is not overwritten), `/fam chronicle demo clear`
  removes them again (`ChronicleService.Demo`, `ClearDemo`). They carry `demo = true` and
  never leave the client: neither the live sending nor the catch-up nor the relaying
  sends them. Meant for looking at the book and for screenshots.
  `ChronicleService.Sample(kind, own)` gives one entry of a kind with the same people, zones and
  names, never stored, for the pictures of the settings (see "Settings tabs" in
  `docs/window.md`); `SampleClass(name)` their class, and a sample may carry `sampleAlias`, the
  alias the chronicle then names the person by.
  **Language (2026-11-24, the owner's request, for English screenshots):** Zones, names
  and people of the samples follow Famulus's language (`ns:GetLocaleCode()` in
  `Core/Locale.lua`), no longer that of the client (`GetLocale()`). In English the people are
  called Mira Stormfeather, Borin Ironbeard and Lysa Morningdew (German: Sturmfeder, Eisenbart,
  Morgentau), the same in both services, so that the references between chronicle and fellow
  travellers work. After a language change, write the samples again; the old ones stay in their
  language. What the client names itself stays in its language: items
  (`C_Item.GetItemNameByID`, "Schlafsack") and classes (`LOCALIZED_CLASS_NAMES_MALE`, "Magier").
  So for a fully English picture the client must be set to English. The test checks every
  language on a German client (see "Samples" in docs/languages.md). Checked against the mock only.
- **`friends`:** on `FRIENDLIST_UPDATE` compares the levels in the friends list with the last
  remembered state (by GUID). Shows friends under their alias.
  - **Together with `sharing` (since 2026-11-28; checked against the mock only):** a friend with
    Famulus tells of a level-up themselves (`level`) and the friends list shows it too
    (`friendLevel`), at different times. `ChronicleService.Add` writes one person's level once:
    a `friendLevel` is dropped if either is there already, and the friend's own `level` takes
    the place of a `friendLevel` (it has the time it happened and can be reacted to), without a
    second card in the live feed. `NewestFrom` leaves `friendLevel` out: its time is this
    client's, and with it the mark in a hello said "I have your news up to now", so what the
    friend did while the player was offline was never asked for.
- **`sharing` (the owner's decision, 2026-11-19):** Famulus talks to Famulus via
  whispered addon messages to friends and guild; protocol, relaying, statistics and
  queue are in [sharing.md](sharing.md).
- **Reactions (the owner's request, 2026-11-25: "celebrate the achievements of other players
  like on social media"; checked against the mock only, not yet seen in game):** A click on the
  reaction button of a friend's card in the book reacts to their event, a second click takes it
  back (since 2026-11-27 only the button, see "On the card"). The message
  and when it goes are under "Reactions" in [sharing.md](sharing.md); an option of `sharing`
  (`reactions`, default on), no feature of its own, so no service for the exchange is needed
  yet (see "No service of its own" there).
  - **One default reaction per kind (the owner's decision):** death 😢 `sad`, boss 💪 `strong`,
    level-up 🎉 `cheer`, profession milestone 👏 `clap`, special events (abilities such as riding,
    special items) 🎉 `cheer` (`ChronicleService.REACTIONS`, the first of each set). The assistant
    added: challenges 🎉, a profession learned 👏, arriving in a zone none (it happens all the
    time). A level seen on the friends list (`friendLevel`) has none: its time is the reader's, the
    friend's own entry has another one, so the two could not be matched.
  - **A set per kind (the owner's request, 2026-11-27: the fixed icons stay the defaults, holding
    the button brings a choice; a death gets no laughter or applause, rather something
    encouraging or sad; tried in game with one account, 2026-11-27, the owner: "Funktioniert";
    the exchange between two accounts not yet seen):**
    `ChronicleService.REACTION_SETS`, the default first: level `cheer clap strong`; challenge,
    ability, item `cheer clap fire`; boss `strong cheer clap fire`; death `sad strong heart`;
    profession and its milestones `clap cheer`. Two new icons, `heart` and `fire`, Phosphor Icons in the
    Bold weight like the other four (`heart-bold`, `fire-bold` in `tools/phosphor/`, from
    `@phosphor-icons/core` 2.1.1; the TGAs written by a temporary port of `phosphor()` to Node that
    redraws the other four byte for byte). Sets, the two icons, their names (`c_reaction_<id>`) and texts on the
    live feed (`c_reacted_heart`, `c_reacted_fire`) are the assistant's decisions, at most four a
    set so the bar stays short.
    - **The bar (`UI.ReactionPicker` in `UI/Widgets/Reactions.lua`):** holding a reaction's button
      for 0.35 s (`HOLD`) or a right-click on it fades in a bar at its left with the kind's set (buttons as
      large as the one held, the one given lit, each naming itself in the addon's tooltip). A click
      on one gives it; letting go of the held button over one does as well; the one given, picked
      again, takes it back (in the book). The click that ends a hold or the right-click does
      nothing else (`Picker.Consumed`); a plain click reacts and closes a bar still open. The bar goes once picked, once the mouse has been away from
      bar and button for 0.5 s (`LEAVE`), or with its button. Always at the left: the button sits
      at the right of the book's foot and of the feed's band, so the bar stays on its own card.
      One bar for all, built on first use, strata `FULLSCREEN_DIALOG`, no catcher over the screen
      (the feed lies over the game world); nothing runs while it is closed. A hold opens it only
      while the mouse is still on the button (pressed and dragged off, as when turning the
      camera, it would open with the mouse elsewhere, and with no catcher nothing would close
      it). Its buttons are sized for the button that opens it (32, 24 or 26 px) and never built
      anew, as frames are not freed. Long-press is unusual
      with a mouse, so the right-click does the same and the book's tooltip says so
      (`c_react_more`).
    - **Given:** `entry.mine` holds the chosen reaction; another one replaces it
      (`ChronicleService.React(entry, reaction)`, `true` for the default). The friend's button
      shows the one given.
    - **Received:** `r = { [name] = reaction }` already held it; no migration. The player's own
      card shows the two given most (`ChronicleService.ReactionGroups`, each person once in a
      bundle): the first in front, the second 10 px further right half behind it, on a disc of the
      button's ground so the line icons do not cross (`button:Set(icon, lit, count, second)`), and
      the count of all. Its tooltip has a line per reaction, its icon then the names. Older
      versions take a reaction they do not know, or one of another kind's set, as the kind's
      default, so nothing breaks.
    - The website's demos still give only the default (`website/main.js`).
  - **Look (the owner's requirement):** one colour, following the colour scheme. The emojis are
    white icons (`sad.tga`, `cheer.tga`, `strong.tga`, `clap.tga`) tinted via `UI.Tint`, so they
    change with the colour scheme like everything else. The client cannot draw Unicode emojis.
    Shown at 18 px (in the book's reaction button at 16 px).
    **From Phosphor Icons since 2026-11-27 (the owner's choice):** our own line drawings read
    badly at that size (the clapping hands like a rune, even with a stronger line), so the four
    are Phosphor Icons in the Bold weight (MIT): `smiley-sad`, `confetti` (a party popper),
    `hand-fist` (Phosphor has no flexed arm) and `hands-clapping`. The SVGs and the licence are in
    `tools/phosphor/`; `tools/make_media.py` fills their paths (its own small SVG path reader, no
    library) into 64 px TGAs. The licence goes into the zip as `Famulus/Media/Phosphor-LICENSE.txt`
    (MIT wants it with every copy) and is named in `LICENSE` and on the website's legal page.
    Lucide and Tabler were looked at: neither has clapping hands. Not yet seen in game.
  - **On the card (`CardReaction` in `UI/ChronicleEntries.lua`, `UI/Book/ChronicleCard.lua`):** a button at
    the right of the foot, on the line of the place: the same button as on the live feed's
    cards (`UI.ReactionButton` in `UI/Widgets/Reactions.lua`), a rounded square with the reaction's
    icon. In the book it is 26 px with a 16 px icon, as the foot is only 14 px tall. On the feed
    it is 32 px with an 18 px icon. Since 2026-11-27 (the owner's request, "the same as on the
    feed cards") only the
    button reacts; until then a click anywhere on a friend's card did, and the card carried the
    tooltip. A friend's card: the button muted until the player reacted, then in the accent on
    `accentDeep`; it glows under the mouse and its tooltip says "Click to react", "You
    reacted. Click again to take it back." and, while the friend has not been told yet, "… will
    see it as soon as you are both online.". The player's own card: the button in the accent,
    wider with the number of people who reacted, their names (with alias) in its tooltip, a
    click does nothing; no reaction to oneself. A bundled card reacts to its newest entry; a click on a
    bundle with a reaction anywhere in it takes them all back; on the player's own bundle the
    people who reacted to any entry count once.
    Reaction buttons use the shared Famulus tooltip, including pending
    delivery and one line per reaction group with its icon and names.
    The event and character dropdowns tint active selections and each reset
    independently. The event control moves down if the other controls need
    the full row. Checked in the mock.
  - **Professions:** a click on a friend's profession card opens the recipe book, as on the
    player's own card. From 2026-11-25 to 2026-11-27 the click on the card reacted and the book
    opened from the picture (`story.onPicture`, gone since the button reacts).
  - **Live feed:** a friend's reaction to one of the player's events appears as a card ("Mira
    celebrates with you", below it the event), with the reaction as the picture (kind
    `reaction` in `UI.BookPictures`). Its own switch `reaction` (default on), signal
    `CHRONICLE_REACTION`. Not limited to fresh events: a reaction that waited for the next
    greeting is still news. Once per person and entry (the owner's request, 2026-11-27): a
    reaction changed to another, or taken back and given again, keeps the book up to date but
    brings no second card; another friend's first reaction to the same entry does. Kept in
    `heard` on the entry (saved, so a `/reload` does not show it again). The same reaction of
    several friends to one entry within 60 seconds shares a card while it is on screen or
    waits (`JoinReaction` in `LiveFeed.lua`, `story.within` in `UI/Feed.lua`): their names in
    the head, the count in the corner, the sentence in the plural ("Mourn with you",
    `c_reacted_<reaction>_several`). An offer of help stays on its own card (its answers are
    for one person).
  - **Reacting from the live feed:** a friend's card in the feed carries a button at the band's
    right end (32 px, the kind's reaction icon; `story.reaction` in `UI/Feed.lua`, built by
    `Reaction` in `LiveFeed.lua`; the look is `UI.ReactionButton`, shared with the book). A click
    gives the reaction as the button in the book does (`ChronicleService.React`, sent by
    `Sharing.lua` as before): the button lights up
    (accent icon on `accentDeep`), and the card closes a second later (`CLOSE`), whether the
    mouse is still on it or not; while cards are kept, it stays with the button lit. The feed only gives: a reaction is taken back in the
    chronicle, so a lit button does nothing more. Since 2026-11-30 (the owner's request: the icons
    alone did not say what they do) every button of a card names itself in the addon's
    tooltip under the mouse (see "Technique" in docs/window.md): the reaction its name (`c_reaction_<id>`, and with a set "Hold or
    right-click …"), the actions "Offer help", "Offer a group", "Invite to group" and
    "Whisper" (`tip`, a text key on the slot, read on hover; `c_action_*`, `ui_action_whisper`).
    Until then none: the click and the lit button were to say enough. Only while reactions are on
    (`ChronicleService.ReactionsOn`, shared with the book); no button on the player's own
    cards, on reaction cards or on `friendLevel`. `/fam feed test` shows the button on its
    sample cards too; there it only lights up and closes the card and sends nothing, so the look
    can be checked with one account.
  - **Two slots on a card (since 2026-11-30, the owner's naming):** `reaction` at the band's
    right end (a reaction, the news card's "View") and `action` left of it, or at the end
    without a reaction: up to two buttons, right to left, of help (offer help), assist (offer a
    group, who is nearby), invite (answer an offer) and whisper (`story.reaction`, `story.actions` in `UI/Feed.lua`;
    buttons `card.react`, `card.actionButtons`, all 24 px on a slim row).
  - **Offer help (since 2026-11-30, the owner's request: the reaction replaces the "gz", a
    death asks rather "do you need help?"):** a friend's death in the live feed carries a second
    button left of the reaction (an action, `story.actions` in `UI/Feed.lua`), the
    first-aid cross (`help.tga`, drawn in `tools/make_media.py` like Phosphor's `first-aid`;
    the owner chose it over a lifebuoy). It gives the reaction
    `help` (`ChronicleService.HELP`, kinds `death` only; never in the bar), so it goes as `X` like
    any reaction. One or the other (the owner's requirement): the entry keeps one reaction, so
    once either button is given both stop, and only the one given is lit (`lit` in `Buttons`,
    `LiveFeed.lua`). On a kept card neither button shows a press effect or action
    tooltip after the choice. Repeated clicks send one offer in the mock, and
    duplicate delivery shows one notification. A slim row keeps both, at 24 px like its reaction (the owner, after
    `/fam feed test`: the next card comes too fast to click the large one). None on a bundle
    (a wipe: to whom?), and none
    for a death inside an instance (the owner's request: dungeon, raid, battleground, arena;
    the group or the match is there): `ownJourney` marks such a death `inside = 1` when
    `IsInInstance` says so, shared with friends (`FIELDS` in `SharingCodecService.lua`); a
    death from an older version does not say and gets the offer (`ChronicleService.CanHelp`). The book
    offers no help: it is for the moment; a `help` given shows on the book's button and the bar
    can replace it. The friend's card: "Offers help" (`c_reacted_help`), its actions
    (`Answers` in `LiveFeed.lua`) an invite into the group (`invite.tga`, Phosphor's `user-plus` Bold,
    `GroupService.Invite`, `C_PartyInfo.InviteUnit`; only while the player may invite, out of a
    group or leading it, `GroupService.CanInvite`; given once, then the card goes) and a speech
    bubble that opens a whisper (`ChatService.Whisper`, never "given", as "Nearby"). Only for a death of the last five minutes (`HELP_FRESH` in `LiveFeed.lua`): an
    offer that waited for the friend's next login is kept in the book but brings no card. The
    settings' picture shows the button on a death card too. Older versions take `help` as the
    death's `sad`. Seen in game with one account
    (`/fam feed test`, 2026-11-30, the owner: looks good); open with two accounts: the offer
    arriving, the whisper to the name sharing gives, and no offer for a death inside.
  - **Data:** on a friend's entry `mine` (the player's reaction) and `told` (what the friend was
    last told); on an own entry `r = { [<name>] = <reaction> }` and `heard = { [<name>] = true }`
    (whose reaction the live feed showed). Never sent with the entry
    (`FIELDS` in `SharingCodecService.lua` leaves them out). When `Trim` drops
    the entry, the private archive retains received reactions on saved facts.
    Sample entries (`/fam chronicle demo`) bring a few: three friends cheered the level 40, Borin
    mourned a death, the player reacted to Borin's boss.
  - **Open:** who else sees reactions (see "Who sees what" in sharing.md). The website shows
    them since 2026-11-27. The clapping hands still look odd in game after the rework (the owner,
    2026-11-25: "later; the function matters first"); the other three icons are fine for now.
- **Rejected:** reading other players' statistics via the game's achievement comparison, as
  Guildy does. That only works for the targeted unit within sight and has led to disconnects
  with Guildy.
- **Live feed** (now part of the [Famulus widget](window.md#famulus-widget), `liveFeed`, originally requested on 2026-11-19). What the chronicle is recording
  right now appears as a card in the HUD, stays for a while and fades out
  (`Modules/General/LiveFeed.lua`, display `UI/Feed.lua`). Tried out in game by the owner
  (2026-11-19, "works perfectly", following the instructions: sample card, moving
  with `/fam feed`, Edit Mode, settings); which real events were triggered in the process is
  not recorded.
  - The feature listens to the internal signal `CHRONICLE_CHANGED`, not to the game: no
    game event, no timer of its own. That is why it is **on by default** (it does not act on
    the player's behalf). Only what is at most 120
    seconds old is shown: fresh events of friends (on request also own ones, see below),
    nothing caught up and no sample entries.
  - **Friends, own events only on request (the owner's request, 2026-11-24):** By default the
    feed only shows what friends experience. The option `own` ("My own events too",
    default off) adds the player's own. The former switch `companions` (events of
    friends, default on) was dropped for it, the assistant's decision: the friends are
    now the core of the feature, switching them off would mean switching the feature off, and
    with both switches off the feature would be on but show nothing. Whoever wants one of the two
    cases (own events only) can no longer have it; if that is missed, ask. With default values
    something only appears once "Share events" (`sharing`) or "Follow my friends"
    (`friends`) is running. A stored value of the old switch stays unused in the profile until
    "Reset" removes it. Checked against the mock only.
  - **Not for the group (the owner's request, 2026-11-29):** a friend in the player's group
    (`GroupService.Members(true)`, name by `SocialService.Key`) gets no card while both are in
    the same zone (`entry.zone`, for a dungeon `entry.instance`, against `ns.Zone()`): the player
    most likely saw it. One select `group` ("Group members"): `show` (always), `away` (only from
    other zones, the default), `hide` (never). First two switches; the owner found the feed's
    options too many, so they became one select. The book still has the entries. Zone rather than distance: `UnitInRange`/`UnitIsVisible` may be secret
    in combat, when deaths and bosses happen. An entry without a zone always comes. Checked
    against the mock only.
  - Switches per event kind (`level`, `death`, `boss`, `pvpRank`, `instance`, `achievement`,
    `ability`, `mount`, `item`, `profession`, `skill`, `milestone`, `joined`, `readiness`, `zone`; `joined`: see "A newcomer
    is welcomed" in [sharing.md](sharing.md), `readiness`: a friend's readiness and an interest
    in the player's, see "Readiness" in docs/campfire.md); only `zone` is off by default (the
    owner's requirement: zones rather not, level-ups yes). Plus `own` (own events too, default off),
    `sound` (see below), `duration` (4, 7 or 12 seconds), `keep` and `count` (whether and how many cards stay, see
    "Sliding in, waiting its turn, keeping the last three"). A kind without a switch (newer
    version at the friend's end) stays invisible. A new kind needs an entry in `KINDS` and its
    two texts. **Which bosses (since 2026-12-03, the guild found every kill too much):** the
    select `bosses` under "Which events": `first` (the default, a card only with `first` or
    `firstEver`), `all` (every kill) or `cleared` (only the last boss of an instance, every run).
    The book keeps every kill. A clear the server counted more than once loses `first`
    (`OwnJourney.lua`), so a player who cleared it before Famulus brings no card.
  - **Sound (the owner's request, 2026-11-25: "a simple 2-click sound"):** A card comes with a
    soft double click, `Media/click.ogg` (`UI.Feed.Chime` in `UI/Feed.lua`, which the fellow
    travellers' cards use too; `feed:Chime` in `LiveFeed.lua` plays it if the option is on, also for
    `/fam feed test`). The owner chose a file of Famulus's own over the game's click played twice
    (the assistant's advice: a menu click as a notice sounds like "I clicked something", and the
    `SOUNDKIT` IDs are unchecked in Forever). Option `sound` ("Play a sound", default on, because
    it only plays with a card that comes anyway). The assistant's decisions, except for the
    timbre:
    - **Timbre (the owner's choice, 2026-11-25):** a soft, round "tock-tock". The first version
      (two bright clicks at 1650 and 1852 Hz, 85 ms apart) did not please; of four tries
      (mechanical, soft, bright, both clicks at one pitch) the owner liked "soft" best, "maybe a
      little lower". Since then: two clicks 110 ms apart at 800 and 898 Hz (the second a whole
      tone higher), a faint wood-block overtone, little noise at the attack, 260 ms in all, peak
      about -6 dB, mono Ogg Vorbis, 5.9 KB. The owner chose 800 Hz over the same at 670 Hz
      ("800 Hz fits"), having heard both outside the game.
    - Written by `tools/make_sound.js` (the settings in `SOUND` at the top; other tries via
      `make({ ...SOUND, pitch: 670 }, 'try.ogg')`): Node draws the wave, ffmpeg (`libvorbis`) encodes it;
      the game plays only `.ogg` and `.mp3` from an addon folder. The noise is seeded and the
      encoder leaves out its version, so the script writes the same file again. ffmpeg was
      installed on the Windows machine via `winget install Gyan.FFmpeg` for this (2026-11-25).
    - Played with `PlaySoundFile(path, "SFX")`: it follows the game's sound effects volume and
      mute, like the game's own notices.
    - One sound for cards that come together: none within two seconds of the last (`QUIET`), a
      time stamp, no timer.
    - The game only finds a file that was in the addon folder at login or the last `/reload`.
    Checked against the mock only, not yet heard in game.
  - The card uses the book's pictures (`UI.BookPictures`, `UI.FeedStory`): icon, number
    or item icon. At most three cards one below the other, the newest on top. Live cards track
    mouse motion across the entire band. Right-click a card to dismiss it.
    Shift-right-click clears all visible and queued cards. Both actions leave
    recorded events intact. Action buttons keep their own click behaviour,
    including right-click for the reaction picker. Once compact, a card accepts left clicks to toggle
    its full layout in place. Cards below it slide to make room. Multiple cards
    can stay expanded independently. Toggling preserves timers, queue order and
    action state. Reusing the frame resets the choice. The shared
    overflow tooltip shows only visible labels the client reports as truncated. Hovering a
    card restores its brightness and holds it past expiry, even without buttons.
    New arrivals wait in the queue until the pointer leaves the card and its
    reaction picker. Expired cards start fading or resting after another 1.5 seconds
    (LINGER). Previews ignore the pointer. Checked in the mock only.
    After a reaction the card goes anyway (see there), unless the
    cards are kept.
  - **Sliding in, waiting its turn, keeping the last three (since 2026-11-27, variant B
    "Groß, dann Zeile" on the page "Live-Feed: die letzten drei", claude.ai artifact
    `NG2VrKDsUdstcMhxs4orDQ`):** checked against the mock only, not yet seen in game.
    - **Only the newest card starts large.** A new card comes in at the top from a little above
      (`ENTER_FROM`); the one before it shrinks to a slim row (`card.slim`, 34 px: a 24 px crest,
      then whose it is, a dot and what happened on one line in 11 px caption text; no line below, no glowing dot, no
      bundle badge; the reaction button 24 px), the others glide down (`SLIDE`, `UI.Tween` with
      keys of their own per card, `card.slide` and `card.resize` for the band's size), and a
      fourth sinks a little and fades at the bottom (`Drop`). Before, the fourth vanished at
      once and the rest jumped. `Arrange` lays a card out for its form; `Layout` decides the
      form (`index > 1` or resting). In a row the name takes at most half of the room. People
      ("Who is nearby") show the people icon in a row instead of their crests.
    - **Every card is seen:** the newest stays on top for a moment before the next comes
      (`STEP` 1.2 s; with three waiting 0.9), so each is on screen for at least
      three of them. What comes sooner waits (`Feed.Waiting()`) as a stack behind the top
      card: up to two edges above it and a softly tinted count inside the top right
      corner. A held slim row reserves space for the count before its actions
      (`Deck`, `PaintDeck`; they hang on the top card and move with it). Before, ten cards in
      one second showed only the last three; the other seven flashed by. A timer runs only
      while something waits (`Pump`; a sooner one takes over when more join, the older one
      then does nothing). This applies with the option off as well. The sound still comes
      when the news arrives, once for a burst, not when a waiting card comes in.
    - **Option `keep`** ("Keep cards": `hide` from the start, `delayed`, `always`; the owner's
      request, 2026-11-30; until then a switch, migration step 3 turns it on into `always`) with
      `count` (2 to 8, default 3; only for `delayed` and `always`, `Feed.SetKeep(count, linger)`):
      past its time a card rests instead of fading out, with `always` until newer cards push it
      out, with `delayed` for 30 seconds more (`liveFeed.LINGER`; a row the mouse is on goes once
      it leaves). The newest too becomes a row then, so at rest `count` rows stand there (about
      115 px for three). Without keeping the feed shows three at most (`MAX_CARDS`). `duration` says how long a card
      counts as new. **Resting fades only the content** (`card.body`, alpha `REST` 0.6; its
      line gone), never the card: a translucent band takes on the colour of what lies behind
      it. The first version faded the whole card to 0.72, and the owner found it took on too
      much of the accent (most likely the Edit Mode mark's, which the kept cards lie on).
      Pointing anywhere on a resting card restores its brightness. After a reaction the
      card stays with its button lit. Switched off, the resting cards fade at once
      (`Feed.SetKeep`, set by `LiveFeed.lua` on enabling and in `OnOptionChanged`). The cards of
      "Who is nearby" stay too while the option is on, as they are cards of the same feed;
      with the live feed off, nothing stays. After `/reload` or login the feed starts empty;
      showing the last three from the chronicle again was rejected (reactions and "Who is
      nearby" are not in the chronicle and could not come back).
    - **Bundles:** the same event of several friends within six seconds (`BUNDLE`) shares a
      card: a boss by its ID (else its name), deaths in one zone (a wipe), a challenge by its
      ID. `LiveFeed.lua` gives the story `bundle` (the key), `join` and `names`; the feed joins
      a story that waits or one on screen (not one fading), fills that card again and starts
      its time anew. The head names them ("Jaina, Thrall and 3 more": alias, else first name,
      three at most, `c_feed_others`), the crest's corner counts them like a bundle in the book
      (`card.badge`), the line below names only the place (who was with whom belongs to one of
      them), and a bundle has no reaction button. The player's own events never join.
    - **Edit Mode:** while cards are kept, the mark is as tall as one card and the other kept ones as rows
      with its label at the top (`Mark`, `MARK_HEAD`), and the cards lie in it instead of below
      it. The anchor itself keeps the size of one card, so a saved place does not move; the area the
      screen keeps grows with the kept cards to the whole mark (`Clamp`, `SetClampRectInsets` with
      a negative bottom, as Blizzard's PTR reporter does), so a feed placed low keeps its lowest rows
      on screen. Checked against the mock only: whether the client clamps again when only the
      insets change.
    - Rejected: A (three large cards, about 250 px for good; built first, then the owner
      preferred B) and C (no waiting; the feed grows to seven for a burst and shrinks back).
    - **Sample burst (`/fam feed test`, `feed.Test` in `LiveFeed.lua`):** so that waiting,
      rows and bundles can be seen with one account, the command shows a burst instead of one
      card: first the player's own level with all three rows (the player's name and zone), then
      at the same moment four of the chronicle's samples (`ChronicleService.Sample`): Borin's
      boss and the same boss of Mira (one card for both), Borin's death (with the button to
      offer help) and Mira's item; last Mira's offer of help after a death of the player's,
      the card the dead player sees, its speech bubble opening a whisper to her; then Mira
      arriving nearby with the offer of a group and the whisper beside it, and Borin's offer of
      a group to the player (since 2026-11-30, so both sides of "Offer help" and "Up for a group"
      in docs/campfire.md show with one account). They
      wait as a stack, come in one after another and shrink to rows; with "keep" they stay.
      The cards are built as real ones are (`Story` in `LiveFeed.lua`, shared with
      `OnChronicleChanged`), only their buttons light up and send nothing (`SampleReaction`).
      The kinds' switches do not apply; nothing is stored or sent; one sound. A bundle needs
      friends, so only the sample shows one with one account.
  - **Three rows (the owner's choice, 2026-11-27, variant A on the canvas "Famulus
    Live-Feed-Karten", claude.ai artifact `Nc3TTNw84YyQTuXhekkBNQ`):** The text stood on one
    line as a whole sentence ("Papa (Borin Ironbeard) defeats Edwin VanCleef"), so the band grew
    up to 460 px and long sentences were cut off. Since then the card orders its text like a card
    of the book: a head row with a glowing dot in the accent and whose it is, small (11 px
    semibold, `textDim`; `story.chip`, as in the book); the dot is the one on the book's line
    (6 px, `UI.GlowDot`), in place of the class icon of the first version, which
    at 14 px was only a speck of colour in game (the owner's idea, 2026-11-27); the event without name and place (12 px
    medium); below it the place first, then what else the line says (11 px, `textMuted`). With
    three single-line rows the band is 68 UI units tall, with a minimum height of 60.
    A long title can wrap once, otherwise the detail can use that extra line.
    Four rows take up to 84 units. Compact cards stay on one line. The 42-unit crest
    and 28-unit buttons with 16-unit icons leave more space for text within the
    fixed width of 340. Longer text is clipped. Checked against the mock only. `UI.FeedStory` in `UI/ChronicleEntries.lua` reads an entry that way (`Placeless`, as the book).
    A friend's reaction: the friend in the head, "Celebrates with you" (`c_reacted_<reaction>`,
    without the name since then), the event below. "Who is nearby": the names in the head,
    "Also in Tanaris" or "Now in Tanaris too"
    (`ui_near_here`, `ui_near_came`, the zone only), levels below. The player's own events have
    no head. `/fam feed test` shows all three rows with the player's own name and zone (see
    "Sample burst").
    Rejected: B (the name as the title), C (the event as the title, the name below), D (the
    sentence wrapping onto two lines), E (the name as a tag on the band's top edge). Checked
    against the mock only, not yet seen in game.
  - **Running-out line (since 2026-11-25):** along the card's foot (2 px, 10 px in from its
    ends, accent gradient, 60% opacity on slim rows) a line shrinks to the left over
    the duration plus the fade-out, so it
    is gone when the card is (`card.bar`, a `Scale` animation of the client; hidden when it ends,
    stopped when the card goes). A card under the pointer stays past
    its line. The picture of the feed in its settings loops it. With it the accent mark at a
    milestone's left is gone; a milestone keeps the accent border (`cardActive`). Checked against
    the mock only, not yet seen in game.
  - **Shape "crest on the banner" (chosen by the owner on the mockup, 2026-11-19, draft B1):**
    The picture is a square crest (72 px, corners 14, border two pixels in the colour of the kind)
    and sits centred on a banner (56 px tall), 14 px from the left end of the banner; it sticks
    out 8 px at the top and bottom. The owner's requirements: the picture is larger than the area behind
    the text, banner remains visible to the left of the crest, and the banner must not be too
    narrow compared with the crest. Rejected: medallion (round, text slides out from under it),
    banner (picture centred above centred text), a crest that only sticks out upwards (B2), and
    the first crest with a 40 px tall banner without margin on the left. Since 2026-12-18, the toolbar and all cards
    share a fixed width of 340 UI units. Cards have no outer shadow. The gap below the
    toolbar and between cards is 6 units, also used between cards in previews.
    Previously the width followed the text. Milestones (`story.big`) carry an accent border (see
    below). The crest was seen in game (the owner then asked for left-aligned cards).
  - **Crest in the banner (the owner's decision, 2026-11-19, after looking in game):** The
    crest no longer sticks out beyond the banner but sits inside it (banner 64 px tall, crest
    48 px); the gap of 14 px to the left of the crest stays. Seen and confirmed in game ("that's
    good like this"). The details on the overhang in the paragraph
    above are therefore outdated.
  - **Look like the options cards (the owner's request, 2026-11-19):** The card of an
    event in the book and the banner of the feed are built like the card of a feature in the
    window (`CreateCard` in `UI/Window/Rows.lua`): background `card` with hairline and highlight
    edge; what stands out (there a running feature, here a milestone) has the accent border
    `cardActive` and the accent mark on the left (the feed's banner no longer has the mark, see
    "Running-out line"). The glow behind milestones was dropped for it.
    In the book additionally: heading 13 px medium like the rows, the glow under the mouse
    (`hover`) on clickable cards, and "whose event" stands in a sunken strip at the bottom
    (`sunken`, like an option below its feature) instead of as a mark in the text. The feed
    also carries the window's background: grain that fades out towards the bottom (`UI.Grain`),
    and the darkening towards the bottom (`dusk`). What "take cues from the options boxes" was
    meant to mean exactly was interpreted this way by the assistant; not yet seen in game by the
    owner.
  - **Level celebrations** (2026-12-18, mock only). The game announces ordinary
    personal level-ups. With `level` on, fresh personal and friend
    milestones at 40 and 60 get an eight-second celebration. Personal milestones
    are independent of `own`. Existing group filters still apply. The toolbar
    stays visible, the normal stack suspends its timers and new stories wait.
    Right-click skips one celebration. A second milestone plays before the
    normal stack returns. The opt-in `celebratePaused` exception leaves other
    notifications muted. Its preview shows ordinary cards to keep milestones a surprise. Bar-only mode never shows real celebrations.
    The player's counter follows the distinct reactions on the chronicle entry.
    Friends' cards offer the existing reaction picker when sharing permits it.
    No new network messages are needed. Both milestones use native WoW
    SoundKits on SFX and respect the widget sound switch. Neither plays the
    feed click. Level 40 uses Ardenweald (171878), with silver motes gathering
    at the horseshoes and rising after the swell. Level 60 uses Bastion
    (171877), with a gold wave, rotating rays, a shower and a name highlight.
    UI/Celebration.lua measures the accents from playback (+0.54 s and
    +0.48 s respectively). Skipping stops the active sound handle.
  - **Open (2026-11-19):** On reaching level 20 the owner did not see a card
    ("I think"). The entry was correctly in the saved data, the feed was on,
    duration 4 seconds, position right of centre. Whether the card did not come or was overlooked
    is unresolved. Since then the feature writes one line per card into the `devLog` in developer
    mode (`FEED`, "shown: <kind>", since 2026-11-27 also "waiting: <kind>" and "joined: <kind>",
    or "failed: …"; `ns:DevLog`), without names or text.
  - **Position:** default top centre; saved account-wide in `FamulusDB.feed` like the
    window position. Moving in the game's Edit Mode or with `/fam feed`
    (`/fam feed reset` resets it, `/fam feed test` shows a sample card): then a highlighted area
    shows the position and can be dragged. The role model is FlareUI, which brings a fork of
    LibEditMode for this (`Libs/FlareEditMode`). Famulus only adopts the core: `HookScript` on
    `OnShow`/`OnHide` of `EditModeManagerFrame`, via `feature:HookScript`. Not adopted: snapping
    to the grid, settings dialog in Edit Mode, position per Blizzard layout; for those the library
    calls methods of the manager and notes taint itself in the process. Whether the hook stays
    without a warning in the Forever client is not checked in game.
- **Telling the group (`groupChat`, the owner's request, 2026-11-29; checked against the mock
  only, not yet seen in game):** the player's own challenges and instances cleared (the last boss
  of an instance, `entry.instance`: "Uldaman cleared", on every run) go to party chat as
  `{rt2} Famulus: <the chronicle's headline>`, in the sender's language, a challenge as the
  game's link (`GetAchievementLink`). Other bosses stay out, a first victory too: `first` only
  knows kills since Famulus runs (`FamulusCharDB.bosses`), so after installing every boss would
  be "defeated for the first time", false for whoever played before (the owner chose clears on
  every run, 2026-11-29). A true first clear says so ("Uldaman cleared for the first time. Thanks, …!"), from the server's kill count (see "True first clears from the server"). A clear was the group's work (the owner's request): its
  line thanks the group, "Uldaman cleared. Thanks, Mira, Tom and Lysa!" (`c_chat_thanks`), by
  first name from `with`, never by alias (aliases are the player's own); without names "Thanks,
  everyone!" (`c_chat_thanks_all`). A challenge gets no thanks: many are earned alone
  (exploring, professions). Everyone in the party reads it, with Famulus or without
  (the idea: make Famulus known, as Polestar does with its quest lines). The client draws
  `{rt2}` as the orange circle raid icon; an addon cannot send pictures (the server removes `|T`),
  so a chat filter on the party and instance channels puts the flame (`logo.tga`) in its place for
  Famulus users. The player sees their own line too (Polestar hides it by default, so its line
  shows only as a speech bubble). Only in a party or an instance group: not solo, in a raid, a
  battleground or an arena. Left out on purpose (the owner: only what matters to a group):
  level-ups ("they make no sense in a group"), deaths, zones, dungeons entered, professions, abilities, mounts, items, PvP ranks, friends'
  news. Lines go out 1.5 s apart, wait during chat lockdown, and are dropped after 120 s or when
  the player leaves the group. Delayed lines also require the same chat channel
  and the same readable party GUIDs at dispatch. Slot order does not matter.
  The first line tells the player once per account where to switch
  it off (`FamulusDB.groupChatTold`). On from the start (see "Defaults" in AGENTS.md); it listens
  to `CHRONICLE_CHANGED`, not to the game. Not checked in game: whether `{rt2}` and
  `C_ChatInfo.SendChatMessage` work in party chat as Polestar's code assumes, and whether the
  filter's `|T` shows in the chat frame.
- **Class and name (the owner's request, 2026-11-24; checked against the mock only):** Next to
  a friend's name stood a circle with the initial; now the game's class icon stands there
  (`UI-Classes-Circles`, `UI.ClassIcon`/`UI.SetClass` in `UI/Widgets/People.lua`, which the fellow
  travellers' crest also uses) in the rail (list "Friends", stats cards); if the class is
  unknown, the rail keeps the letter. In the head of a card in the book it stood too until
  2026-11-27; since then the name stands alone there (see "Strip with name and time"). The
  player's own characters' classes are still read by the settings' picture of sharing (the
  player's crest). After an alias the character name stands in brackets,
  "Papa (Borin Eisenbart)" (`ChronicleService.Label`), everywhere the chronicle names the
  person: strip, rail, filter line "Only events of …" and the sentences of the live feed. Without
  an alias only the name stands there. An alias that is the first name ("Ori" for Ori
  Schattenflut) would stand twice; then the character name alone stands there (since
  2026-11-29), on the website too.
  - **Option** "Character name behind the alias" (`general.chronicleNames`, default on) as its
    own entry under the heading "Display" in Chronicle › Settings, below the features (until
    2026-11-25 a card of its own, see "Settings tabs" in `docs/window.md`). Off: only the alias. The
    option only applies to the brackets; the class icon has no switch (confirmed by the owner,
    2026-11-24).
  - **The character name no longer stands in the line below the heading** ("Jaina Proudmoore ·
    in Duskwood" was the former place below an alias). The assistant's decision: with the
    option on it would otherwise appear twice, and whoever switches the option off does not want
    to see it. It is likewise dropped as the second line of the stats cards.
  - **Where the class comes from** (`FamulusDB.chronicle.classes = { [name] = "MAGE" }`, via
    `ChronicleService.Class`): friends with Famulus send their class with the stats (`1~S~…`,
    see "sharing"); "Follow my friends" picks it up from the friends list when it records a
    level-up (`className` in the client's language, translated back via
    `LOCALIZED_CLASS_NAMES_MALE`/`_FEMALE`, `SocialService.ClassFromName`); the player's own
    characters enter their class with every own entry and at login (only if the
    chronicle already exists). The sample data have classes as with the fellows (Mira
    mage, Borin warrior, Lysa priest). Only stored for people with an entry or stats; the
    rest drops out on loading. The fellows' data are not read.
  - **Guild roster and friends list as a source (the owner's request, 2026-11-24, separate PR;
    checked against the mock only):** When the window shows the chronicle's "Everyone" or
    "Friends", it looks once into the friends list and guild roster (`SocialService.Classes`,
    built like `SocialService.Online`) and remembers the classes of the chronicle's people
    (`ChronicleService.LearnClasses`). The guild roster names the class of every member, even
    offline, already in the form `MAGE` (eleventh value of `GetGuildRosterInfo`, passed on by
    `SocialService.EachGuildMember` as the fifth value); the friends list only for
    friends who are online. This happens while
    building the tab, before the rail, so the
    class is visible right away. No game event, no timer: without an open window nothing
    runs for it. Only remembered for people with an entry or stats; "My journey" does not
    look. Not checked in game: whether the client loads the guild roster by itself after login
    (otherwise only once "Share events" requests it or the guild window was open).
  - **Gaps:** A friend with an older Famulus, not in the guild, who has neither levelled up
    since the update nor been online while the window was open, still shows the letter.
  - The website's book names people by name alone, as the addon since #69; its rail keeps
    initials in the class colour (no graphics from Blizzard on the page).
- **Defaults audit (Phase 1):** `ownJourney`, `sharing` and its reactions are
  on by default. The separate friends-list observer `friends` is still off.
  Sharing currently covers friends and guild together. Version 13 leaves
  these choices intact. Separate audience controls and the quiet event
  selection remain part of the feed and sharing redesign.
- **What the client provides (researched 2026-11-19 in the UI source code, branch `forever`, and
  in the wiki; none of it checked in game):**
  - Without the friend's involvement only level, zone and online status are visible (friends
    list, Battle.net, guild roster). Other players' deaths, bosses, loot and achievements are not.
  - Addon messages exist (`C_ChatInfo.SendAddonMessage`, 255 bytes, throttled). According to
    the measurements of the addon BFF, WHISPER and PARTY arrive on Forever, CHANNEL does not. In
    boss fights and locked maps nothing is sent and anything received is discarded; nothing is
    delivered later if someone was offline.
  - The combat log is locked for addons: there is no cause of death.
  - Achievements are called "Legacy Challenges" in Forever; `ACHIEVEMENT_EARNED` and
    `GetAchievementInfo` exist.
  - Death of a group member via `UnitIsDeadOrGhost`, not via `UnitHealth` (secret).
  - Pictures: class and race icons, item icons, map art; portrait and 3D model
    only for units present; no screenshots in the window.
- **Similar addons:** "BFF – Best Friends in Forever" already has a friends feed with
  level-ups and deaths via a whisper network between the addons; "Guild Chronicle" a
  guild death book with a parchment look. So the data alone are not a unique selling point; the
  opportunity lies in the presentation and in the connection with the aliases.
