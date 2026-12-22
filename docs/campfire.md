# Campfire

Part of the project notes; requirements, rules and the index of all files are in
[AGENTS.md](../AGENTS.md). References of the form "see X" point to a heading or a bold entry;
the index there says which file it is in.

**Name:** players see the area as "Campfire" (German "Lagerfeuer", French "Feu de camp",
Spanish "Hoguera", Italian "Falò", Polish "Ognisko", Ukrainian "Багаття") with the tabs
"Nearby" and "Fellows" (German "In der Nähe" and "Gefährten"). The campfire opens on Nearby.
"Readiness" and "Exchange" (German "Bereitschaft" and "Tauschbörse") have their own
sidebar cards, settings tabs and independent master switches.
Groups are a tab of the chronicle. The people at the campfire are its fellows.
The owner chose "Fellows" because "Companions" is the word for pets in WoW (the owner,
2026-12-02). The code uses the same names (`campfire`, `fellows`, `readiness`, `groups`); data
version 5 moved the groups and the master switch to them (2026-12-01). Before: "Fellowship" /
"Gemeinschaft" (from 2026-11-27), first "Fellow travellers" / "Weggefährten". The window's
screenshots on the website may still show an older name until the next capture.

Idea from a list of ideas by the assistant (2026-11-23), picked by the owner: Famulus remembers
who the player was in a group with. Reasoning: Forever lacks "Recently played together" (Recent
Allies, see "WoW Forever: what you need to know" in AGENTS.md), and the feature does not need Famulus on the other side.

- **The owner's decisions (2026-11-23):** an area of its own (not a
  sub-area of aliases or chronicle; one entry in the sidebar). First version: the list (who, when, where, how often, how long)
  and chronicle boss entries that name who was there. **Not** chosen: notes on people,
  a hint in the tooltip, an "Add friend" button. Do not build them without asking.
- **Structure:** category and area `campfire`, one feature `rememberFellows`
  (`Modules/Campfire/RememberFellows.lua`, off by default because it listens to game events), data
  via `ns.FellowService` (`Modules/Campfire/FellowService.lua`). Who is in the group right now comes from
  `ns.GroupService` (`Core/GroupService.lua`), which the chronicle uses as well.
- **Data:** `FamulusDB.fellows = { [guid] = { name, level, class, first, firstZone, last, zone,
  times, seconds, bosses, tag } }`, account-wide, outside the profiles, by GUID (a name can
  change). `tag` is the BattleTag if the person was recognised as a Battle.net friend in the group
  (since 2026-11-24, see below). None of it is sent. At most 500 people; beyond that, whoever has
  been absent the longest drops out (never anyone from the current group). In addition, since
  2026-11-24, the groups in `FamulusDB.groups` (see "Groups").
- **Counting (the assistant's decisions):**
  - **Chronicle 2.3 (mock only).** `GroupService.Roster` applies the same
    filters to one group read. Campfire counts online members. With personal
    recording also enabled, the [private book](chronicle.md#groups-and-presence-phase-23-mock-only)
    can retain explicit offline and unknown states separately. Connection
    and name changes refresh the group. A unit area update refreshes only
    private presence. Confirmed forgetting also removes verified GUIDs
    from permanent rosters. Normal expiry keeps those observations intact.
    Phase 2.8 stages roster edits and dictionary changes before removing
    the Campfire records. An unreadable roster stops both single and bulk
    removal. Cleaning up an unrelated contact preserves the current group
    baseline so its next disband can close the recorded interval.
  - **Chronicle 2.6 (mock only).** The [relationship reader](chronicle.md#character-relationships-phase-26-mock-only)
    derives one character's past from private roster observations. It
    honours the same filters and distinguishes recorded time from recent
    activity. The existing account-wide Campfire counters, bond display
    and retention rules remain independent. They cannot establish which
    character shared a historical encounter.
  - Events: `GROUP_ROSTER_UPDATE` and `PLAYER_ENTERING_WORLD` sync the list with the group,
    a boss from `ns.BossService` counts for everyone present (`OnBoss`; Forever's dungeons send
    no `BOSS_KILL`, see "First victory and instance cleared" in docs/chronicle.md).
    Since Chronicle 2.1 the first signal counts for the original group.
    A localized encounter name can update the same party kill after a
    roster change without counting another victory (mock only).
    `PLAYER_LOGOUT` ends all times
    (the saved data is written afterwards, also on `/reload`). No timer: the time
    is added up on every sync and on logout; only the part since the last sync
    is lost in a crash.
  - A new "time together" starts only after a 30-minute break (`MEET_GAP`); a disconnect
    or `/reload` does not count twice.
  - Not counted: members who are offline (`UnitIsConnected`), names the client does not know
    yet (`UNKNOWNOBJECT`), battlegrounds and arenas (`IsInInstance` returns `pvp`/`arena`).
    Raids count too; option `raids` (on by default) switches them off.
  - "Where" is the player's zone (`ns.Zone()`, the world map's zone, see "Which name a zone
    has" in docs/chronicle.md), not the member's.
- **Friends and guild only, cleanup (the owner's request, 2026-11-24):** Reason: the chronicle
  only hears from friends and guild members, while the fellows remembered everyone from
  a group. Requested were an option for this and a cleanup for former friends and guild members.
  Implementation and texts are the assistant's decisions.
  - **Option `friendsOnly`** ("Only friends and guild", off by default so that nothing changes in
    the previous behaviour): from the group, only those count who are on the friends list,
    are a Battle.net friend or are in the guild (`SocialService.Unit`: `C_FriendList.IsFriend(guid)`,
    `C_BattleNet.GetAccountInfoByGUID(guid)`, `UnitIsInMyGuild(unit)`; all three present and not
    secret according to the API docs of the `forever` branch; the first two run through `pcall`,
    because `IsFriend` requires the friends list to be loaded). While the option is on, the feature
    additionally listens to `FRIENDLIST_UPDATE`, `PLAYER_GUILD_UPDATE`, `BN_FRIEND_LIST_SIZE_CHANGED` and
    `BN_CONNECTED` (Blizzard's friends frame registers all four as well in the Forever source,
    `Blizzard_FriendsFrame/Camelot`): whoever becomes a friend or Battle.net friend while in the
    group counts from then on, whoever stops being one no longer counts from then on. Whoever is
    already on the list stays there. Not on `BN_FRIEND_INFO_CHANGED`, which comes with every status
    change of a friend. Without the option the sync only asks for the BattleTag
    (`SocialService.BattleTag`), not who is a friend.
  - **Battle.net friends count as friends** (the assistant's decision): the game's friends list
    shows them too, and the owner has Battle.net friends (see account aliases). The
    chronicle cannot talk to them; it only whispers character names. Only someone the client
    explicitly calls one counts as a Battle.net friend (`isFriend` or `isBattleTagFriend` true;
    according to the API docs of the `forever` branch both are never nil). When in doubt, someone
    is not a friend, and their BattleTag is not remembered.
  - **Cleanup** (Campfire › Settings, its own entry below the features): removes everyone who is
    currently neither on the friends list nor a Battle.net friend nor in the guild, so also
    strangers from the time before the option. The assistant's decision: "former" cannot be
    determined for older entries, because it was never noted who was a friend back then, and
    whoever wants only friends does not want the strangers either. Whoever is in the group right
    now stays, even a stranger the option is not counting at the moment (`GroupService.Members`,
    not only the counted ones); the sample fellows go too (they are nobody's friend).
    That is why the row is called "Alle außer Freunden und Gilde entfernen" / "Remove everyone but
    friends and guild"; the first version ("Remove former friends and guild members") promised
    less than the button does (review 2026-11-24, approved for fixing by the owner). Should the
    cleanup only hit former friends after all, Famulus would have to start remembering who was a
    friend; ask.
    The row names up to five names
    (alias, otherwise name) and counts the rest. The shared confirmation dialog
    remembers whom the row counted and shows the same summary. Confirmation
    removes only those still outside the circle. Forgetting one fellow also
    asks first, naming the character and warning about the lost history.
    Whoever joins the list in between stays. Works even with the feature switched off, because it
    only touches saved data. A chat line says how many there were. The search finds the
    row by its name, not by the names in it. The lists are only read when the
    row is shown, not already while the tabs are built (the search does that on every key for
    all tabs). Technique: row type `action` in
    `UI/Window/Rows.lua` (button on the right; `item.button`, `usable`, `click`, plus
    `item.find` for the search), `FellowService.Outsiders` and `RemoveOutsiders`.
  - **Sync** (`SocialService.Circle`): one look at the friends list, guild roster
    (`GetGuildRosterInfo`, 17th value GUID) and Battle.net friends; matching is by GUID, by name
    (any spelling, without realm) and by BattleTag. Offline, Battle.net friends can only be
    recognised by their BattleTag (the client names their character only while they are online).
    That is why the list remembers the BattleTag (`tag`) as soon as someone in the group is
    recognised as a Battle.net friend, regardless of the option. An old `tag` stays and then simply
    no longer matches. Limit: whoever has not been in the group since this version has no `tag`; if
    such a person is only a Battle.net friend and currently offline, the cleanup would take them for
    a stranger. The names in the row show this before the click. This does not contradict the rule
    of not collecting Battle.net friends (see aliases): the BattleTag is only remembered for people
    who are on the list anyway.
  - **A list is still missing** (review 2026-11-24: before, the cleanup only waited for the
    guild roster; an empty friends list or a disconnected Battle.net would have turned all friends
    into strangers): `SocialService.Circle` then returns `ready = false` and, as a third value,
    what it is waiting for. The cleanup shows the reason instead of the names, the button is off:
    - `friends`: the friends list is empty and no `FRIENDLIST_UPDATE` has come since login
      ("Your friends list is still loading."). Requested with `C_FriendList.ShowFriends`. An
      empty list counts as real only once the client has sent it; if it has entries, it counts
      immediately.
    - `guild`: in a guild, but `GetNumGuildMembers()` returns 0 and no roster from earlier in
      the session is kept ("Your guild roster is still loading."). Requested with
      `C_GuildInfo.GuildRoster`. Since 2026-11-26 an empty roster later in the session no longer
      waits: the last one stands in for it (see "Empty guild roster" in docs/sharing.md).
    - `battlenet`: `BNConnected()` returns false; without a connection the client knows no
      Battle.net friends ("Battle.net is not connected right now …"). It waits for
      `BN_CONNECTED`; nothing can be requested.
    Requests go out at most every 15 seconds; the event stays registered until it comes, then
    the window rebuilds (`SOCIAL_CHANGED`). Confirmation checks again:
    if a list is missing then (say Battle.net went away in the meantime), nobody goes, and the row
    names the reason.
  - **Not checked in game:** everything. Above all, whether the guild roster in Forever also lists
    members who are offline, and with GUID (otherwise the cleanup would take them for strangers).
    `/fam test` reports this (group `names`, "guild roster" and "friends list", numbers only, no
    names; plus group `api`). Also whether `C_BattleNet.GetAccountInfoByGUID` answers for Battle.net
    friends in the group (otherwise, with the option, no pure Battle.net friend counts), whether
    `C_FriendList.ShowFriends` fires a `FRIENDLIST_UPDATE` even with an empty friends list (otherwise
    the cleanup would stay at "is still loading") and whether `BNConnected` answers in Forever.
- **Secret values (researched 2026-11-23 in the API docs of the `forever` branch):** `UnitName`,
  `UnitGUID` and `UnitClass` are only secret if the unit is not player-controlled or not in
  the group (`SecretWhenUnitIdentityRestricted`); so for group members they are readable even in
  combat. `UnitLevel` is never secret. Every value is checked anyway. The service recognises the
  player's own character in a raid by GUID, not by `UnitIsUnit` (its comparison is secret on
  restricted maps). `C_FriendList.AddFriend` carries `HasRestrictions = true`; whether an addon
  may call it is unchecked.
- **Window (redesign 2026-11-24):** The owner found the two lists "boring" next to the
  chronicle. From four drafts (Profile card, Album, Encounter book, Bond; canvas
  "Fellows – drafts") the owner chose a mix; description and plan:
  `docs/superpowers/specs/2026-11-24-fellows-redesign-design.md` and
  `docs/superpowers/plans/2026-11-24-fellows-redesign.md`. Checked against the mock only.
  - Tabs "Nearby" and "Fellows". "Groups"
    (since 2026-11-24, see "Groups" below) is a tab of the chronicle since 2026-12-02.
    Icon: two figures (`people.tga`).
  - **Tab "Fellows"** (`FellowModel` in `UI/Window/Areas/Campfire.lua`, drawn by `UI.FellowOverview` in
    `UI/Fellows.lua`): on the left "Closest fellows", the three with the most time together as
    tiles (rank I–III, crest with ring, name in the book font, level and class, tier
    badge, numbers, foot "in your group now" or "last together … in …"; under the mouse they glow
    like a clickable card in the book, since 2026-11-24 at the owner's request). Below that
    "Everyone else · N" with a choice of "Last seen" / "Most time together" (sorts only the list)
    and the list with column headers, at most 60 rows (`FELLOW_ROWS`) plus "N more". Up to three
    people there is no list; with no people, the hint on how to get started.
  - A click on a tile or row opens the person's story (the owner's decision,
    2026-11-24: with the sidebar, a person's card next to the list would be too cramped).
    The sorting applies for the session.
  - **Your story** (`FellowStory`): fixed on the left the **person's card** (320 wide): crest, name,
    level and class, online line ("in your group now" or "last together …"), then the bond
    bar, below it the number bar and "met …", with "at level N" in a line of its own
    below it so that the sentence does not wrap (the former second line
    "last together …" below it has been dropped since 2026-11-24, it repeated the online line; the
    owner's request after a screenshot), then at its foot one row of square icon buttons
    (`button:SetIconOnly`, `PlaceButtons` in `UI/Fellows.lua`), each named by the game's tooltip
    under the mouse. "Whisper" (speech bubble, 40 px, in the accent; see "Whisper" below) stands
    on the card's middle axis like everything above it; "Set alias" (tag, `ns:EditAlias`) to its
    left, "Forget" (bin; the cross on the rows has been dropped; a chat line says so) to its
    right, both 34 px and outlined; "In the chronicle" (flag, only if there is one) left of the
    alias, so the row is then one-sided. Without a whisper the rest is centred. With labels they
    needed two rows. To the right of it scrolls a
    book (`UI.SingleRowBook`, 560 wide, one column since 2026-11-29; the owner's request after the first look in game: person
    on the left, book on the right instead of a wide header above a book that was too wide) with
    one chapter per play session as in the chronicle (since 2026-11-25, before that per day with
    the zone as title), the newest first: title by time of day, on the left from–to or the date, on
    the right "N h together". It is still built from the daily log: per day one card "On the road
    in <zone>" (the last zone of the day; without a zone "Together on the road"); an evening across
    midnight, which the log splits over two days, is one card. Limit: the log only knows
    the first and last moment per day, two evenings on one day stay one card; the
    groups could separate them. A boss without counted time stands at 12 noon of its day. Below
    the card (from to; bosses without names, for instance from a raid, as a number
    after it; until 2026-11-24 the duration stood there too, wrapped and repeated the
    chapter head, so it was removed at the owner's request), one card per named boss ("Archaedas
    defeated", "in Uldaman"), "You are
    now <tier>" on the day of a tier-up and "Met" (at level N). If meeting lies
    before the log, it stands in a last chapter of its own. Since 2026-11-24 it holds
    only shared things from its own daily log, nothing from the chronicle (see "Chronicle and
    fellows"). If the chronicle has entries for the person (`ChronicleService.Who`, name
    in any spelling) and it is switched on, the card carries the button "In the chronicle"
    (the flag): it opens Chronicle › Friends, filtered to the person. Instead of the tabs,
    "All fellows" stands at the top; another tab, another page or closing closes
    the story.
  - **Layout of the person's card (the owner's decision, 2026-11-24, on the canvas
    "Fellows – person card", claude.ai artifact `EyiMx3kvy6qkrjnkYKV8eX`: variant B
    "Number bar", with the bond bar above the numbers instead of below them):** Reason:
    the card looked untidy, the time was too large (17 px semibold, wider than its
    column). Rejected: A (calm list), C (large ring, time as a sentence, path of two dots),
    D (left-aligned with sections). The bond bar (`UI.TierBar`, replaces the
    ladder with four dots) names the tier on the left (accent from Trusted) and the next on the
    right, below it three segments for the three steps, filled as far as one has come, and
    centred "… more together". The number bar is a recessed box: the time on
    half the width, times and bosses on a quarter each, separated by hairlines; all numbers
    20 px semibold, with the time "h" and "min" small next to it (under an hour only
    minutes, on the full hour only hours). Seen in game (screenshot from the owner,
    2026-11-24, Mira from the sample data): bar, segments and number bar as planned,
    "h" and "min" sit on the baseline. After that the level at meeting moved into a
    line of its own, because "…, at level 29" wrapped the sentence tightly. The card stays at full
    height (the owner's decision, 2026-11-24, instead of shrinking it to its content); in return
    there are 32 px each between person, bond, numbers and meeting (`SECTION_GAP`,
    before 18 to 22), so that even a two-line "met …" ends well above the buttons.
    Neither has been seen in game yet.
  - **Whisper (since 2026-11-27):** a speech bubble on every tile (top right, opposite the
    rank), at the end of every row of the list, and on the card open the chat box with a
    whisper to the person (`ChatService.Whisper`, `ChatFrameUtil.SendTell` as in "Nearby"); a
    tooltip names it. Nothing is sent until the player writes. A click on the bubble does not open the
    story. Fellows may be strangers and offline; the game says so when the whisper is
    sent. Without `ChatFrameUtil.SendTell` neither bubble nor button shows. The name is the stored
    "First Last" without a realm, unlike "Nearby", which whispers the name as the friends list or
    guild roster writes it, realm and all. **Open in game:** whether a whisper to "First Last"
    reaches someone the lists write as "First Last-Realm".
  - The search still finds every person as a simple person row (`FellowItem`, `tab.search`),
    60 at most with the rest counted (see "Search" in `docs/window.md`).
    Under an alias the name stands in the second line. The class comes from
    `LOCALIZED_CLASS_NAMES_MALE`, so in the client's language.
- **Groups (the owner's decision, 2026-11-24, on the canvas "Fellows – timeline",
  claude.ai artifact `L3v3BWqAv717ro24NVyQGF`: variant B "Groups with their own log"):**
  **A tab of the chronicle since 2026-12-02** (Chronicle › Groups, after "Friends"; before, the
  campfire's): it tells what was, as the chronicle does. It still reads the fellows' record, so
  it stays the campfire's tab (`category = "campfire"`): with the campfire's main switch off it
  says "Campfire is switched off." and its button opens the campfire's settings; with "Record my
  fellows" off it says how to switch it on.
  **Name (the owner's choice, 2026-11-25):** The tab is called "Gruppen" / "Groups" ("Runden" in German until 2026-12-01); the owner did not like
  the first name "Verlauf" / "Timeline" ("a bit unattractive"). Also proposed:
  "Unterwegs" (on the road), "Lagerfeuer" (campfire), "Gemeinsam" (together). In code the tab is
  `groups` as well (`ui_tab_groups`, `GroupsBook`, `GroupsRail`). The owner's
  question was whether a view that shows the stories of all fellows is worth it. The
  assistant's recommendation: not all individual stories one below the other (that would be a
  second book of the chronicle), but when you played together and with whom. Rejected: A,
  a diary from the existing daily log (one card per person and day; who was together in
  a group could only be guessed from it, and there is no total time in groups). Checked
  against the mock only, not yet seen in game. The details of the implementation and the deviations
  from the canvas are the assistant's decisions:
  - **Group log** (`FamulusDB.groups`, account-wide, outside the profiles, nothing is
    sent): per group `f`, `l` (from, to), `z` (the zones in chronological order,
    at most six), `i` (since 2026-12-06: the dungeons and raids among them, each once, at most
    six; `IsInInstance` says `party` or `raid`; groups from before have none), `b` (bosses) and `who = { [guid] = { f, l } }` (who was there from when to
    when). In a raid only `raid = true` and `n` (the most people at once), no names,
    the same rule as for the bosses. At most 30 days (like the daily log) and 400 groups.
    `FellowService.Sync` records them; `Runs()` returns the groups and the current one.
  - **A group** lasts as long as someone in the group is counted. Whoever comes later or leaves
    earlier changes nothing about the group, only their own `f`/`l`. After a break of less than 30
    minutes (`MEET_GAP`) with at least one of the same people the old group continues
    (`/reload`, disconnect, short break), otherwise a new one starts. That is why the evening
    on the canvas (Uldaman, then Tanaris with Mimi) is one group "On the road in Uldaman and
    Tanaris", because Mimi stayed the whole time; Borin and Lysa carry "until 22:40".
  - **Zones:** for this `rememberFellows` additionally listens to `ZONE_CHANGED_NEW_AREA`
    (`FellowService.Move`), only while the feature is on. If you return, the zone appears in the
    log a second time, in the chapter's title only once.
    **Only the world map's name outside instances (since 2026-12-06, seen in game):** a German
    client's map names Stormwind "Stormwind" (untranslated), `GetRealZoneText` "Sturmwind"; around
    a loading screen the map cannot tell and `ns.Zone` falls back on the latter, so a group in the
    Stockade kept "Sturmwind, Verlies von Stormwind, Stormwind, …". Now `rememberFellows` writes a
    zone outside an instance only while the map names it (`Place`: `ns.ZoneKey()` is set);
    otherwise nothing, and on a zone change it asks again two seconds later (`MAP_WAIT`). Where
    the map never names a zone, a group keeps none there. Groups written before keep both names.
  - **Book** (`GroupsBook` in `UI/Window/Areas/Groups.lua`, tab `groups`): **one chapter per
    group (since 2026-12-06, the owner's request: the summary should be no card but a section
    divider; until then one chapter per play session with a card per group).** The chapter head
    is the summary: on the left the times or, for an older day, the date (`UI.BookSessions.SetHeading`),
    in the middle the places (in a raid "Raid in …"), on the right duration, bosses and deaths
    (in a raid also the number of people). Below it, centred (`chapter.content = UI.GroupHead`
    in `UI/Fellows.lua`; the book's heads build such content like a card's, `HeadSet` in
    `UI/Book/Layout.lua`): the bosses that fell outside a clear, per person a plaque with class
    icon and name (alias, otherwise first name; "until …" or "from …" for whoever came more
    than five minutes later or left earlier), and, if a group of at least two of the same
    people comes back, in the accent colour: "Again with Mira and Borin · 6 times in 30
    days". Deviation from the canvas ("For the 3rd time with …"): only what the log still
    knows is counted, so 30 days, and the sentence says that; that way English needs no ordinals.
    The subgroup chosen is the one that was together most often, on a tie the larger one; the
    names are ordered by time together. Below the head hang the group's events: a dungeon
    cleared (see "What happened"), "Met Lysa" (only whoever was met in this group) and "You and Borin are now Trusted" (the moment taken from the groups,
    counted from the time before them like `Milestones`), both with the crest instead of a picture
    (`story.crest`); a click opens "Your story". From Trusted on, the new tier is a
    milestone (larger card), below that not, as with the badge. Groups under one minute
    without a boss and groups none of whose people are still on the list do not appear.
    At most 50 heads and cards together, below them "Older groups are kept …".
  - **Rail** (`GroupsRail`): "This week" (time in groups alone in its row, for that
    `wide` in `UI/Window/Rail.lua`; groups, fellows, met, new bond), "Most frequent
    group" (the subgroup that was together most often in the last seven days, from twice;
    crests side by side, not overlapping as on the canvas, new card type `group`) and "Most
    time together" (up to five people with their time this week, without online/offline; a
    click opens "Your story").
  - **What happened (since 2026-12-06, the owner's request: shared dungeons, deaths and boss
    kills were missing):** the chapter reads the chronicle at drawing time, nothing more is saved:
    the player's own `boss` and `death` entries between the group's start and end (`Happenings`
    in `Groups.lua`, own entries only, sample entries only for sample groups). The head adds
    "2 deaths" (`ui_group_deaths`; only the player's, the client tells no one else's death
    without the combat log) and counts the bosses as the larger of `b` and the chronicle's.
    **A clear is a card of its own (the owner: the most important event for a group, it must
    not go under in a summary):** every boss entry with `instance` (the last boss) becomes a
    milestone card (`ClearEvent`): "Uldaman cleared" (`c_cleared`, never "for the first time":
    the player's first clear is not this group's, the owner after the first look in game), the
    instance's own icon (`UI.ChronicleEvent` reads it by `entry.map` from `instanceIcons`;
    Forever's own dungeons have none and show the boss icon), below the title its time on a line
    of its own, then the bosses of its run, parted by bullets ("Targorr  •  Dextren Ward  •  …";
    one a line and the time after the last were tried in game and dropped, the owner). Its run
    is what fell at its place since the last clear there (`SortBosses`): the Stockade done twice,
    the second time without its last boss, gave the first clear the bosses of both. And it stands **alone in the middle of the line**:
    `story.center` makes the zigzag lay it 400 px wide like a card of the single row, below
    both sides, without dot and stroke; the sides start again on the left below it
    (`LayCentered` in `UI/Book/Layout.lua`). Other bosses get no card, so the clear does not go
    under among them; they are named below the head, a line per place, a run that cleared
    nothing included ("Tanaris: Gahz'rilla", `ui_group_bosses_in`, bullets between the names). With "Record my journey" off only the number of bosses stays. No
    levels; friends' shared deaths are left out. The group log's instances (`i`) are kept but
    not shown yet: the places in the head name them. Checked against the mock only. "Forget" and "Tidy up" also
    take the person out of the groups; a group without people then drops out.
    Both confirmed actions also remove the person and their group memberships
    from the [Phase 1 account snapshot](chronicle.md#import-before-pruning).
    Ordinary expiry only affects the working Campfire lists. The search finds
    nothing here; it finds the people in the overview. Without a group the tab shows how to get
    started.
  - Whoever already had fellows before this state sees under "Groups" only the groups
    from the update on; daily log and "Your story" stay as they are. The website does not show
    the groups yet.
- **Bond (the owner's decision on the mockup, 2026-11-24):** tiers by time
  together, `FellowService.TIERS`: Begegnung under 1 h, Bekannt from 1, Vertraut from 10, Unzertrennlich
  from 40 (German names; enUS: Encounter, Acquainted, Trusted, Inseparable; the assistant chose the
  English names). `FellowService.Tier(seconds)` returns tier, progress and remainder.
  `UI/Widgets/People.lua` shows the bond as a ring around the crest (`UI.Crest`), a badge
  (`UI.TierBadge`, accent from Trusted) and a bar (`UI.TierBar`, until 2026-11-24 the ladder
  `UI.TierLadder`). The ring is a paused `Cooldown` swipe with `ring.tga` (without
  `OnUpdate`; the highest tier stands just short of the end, because an expired cooldown draws
  nothing; `noCooldownCount` keeps OmniCC and similar away); if `Cooldown:Pause` is missing, a full
  ring without progress. The class icon comes
  from `UI-Classes-Circles` with `CLASS_ICON_TCOORDS`, otherwise the initial letter. `/fam test`
  checks both (group `media`).
- **Daily log (since 2026-11-24):** per person `days = { [YYYYMMDD] = { s, z, b, f, l, k } }`
  (seconds, last zone of that day, bosses, first and last moment, the named bosses) and
  `firstLevel` (the player's level when meeting). `k = { { t, n, z } }` (time, boss,
  zone) exists only in a group, at most twelve per day (`MAX_KILLS`); in a raid only
  `b` counts, so that 39 people do not store every boss of the evening (the same rule as `with` and
  `others` in the chronicle). At most 30 days, the oldest drops first. A
  stretch across midnight counts for the day on which it ends. Tier-up days are computed when
  building (`FellowService.Milestones`), from the time before the log (`seconds − Σ s`), so that
  earlier time does not invent milestones. Broken days drop out on load.
- **In the chronicle:** If a boss falls or the player dies in a group (deaths since 2026-11-28,
  also on a bundled wipe, there the newest death's group; who of a party lies dead at the
  player's death or 15 seconds later goes into `fell` and the line reads "fell together with
  Ori" instead, `UnitIsDeadOrGhost`, so a member long a ghost counts too), the entry carries `with` (the names, in a
  group up to four) or `others` (only the number, in a raid, so that 39 names per boss do not
  bloat the data). The line below reads "in Uldaman  ·  with Mira and Tom" (alias, otherwise
  first name) or "with 12 others". This applies as soon as "Record my journey" runs, regardless of
  the fellows' switch. Both fields are missing from `FIELDS` in `Sharing.lua` and are
  therefore not shared. The sample boss in `/fam chronicle demo` has two friends. The fellow
  travellers no longer read `with` since 2026-11-24; they remember their bosses themselves (`k` in
  the daily log).
- **Sample data (2026-11-24, the owner's request):** `/fam fellows demo` adds six
  made-up fellows (classes, levels, zones; Mira and Borin as in the chronicle),
  `/fam fellows demo clear` removes only them (`FellowService.Demo`, `ClearDemo`;
  `FellowService.SamplePerson(index)` gives one as a stored person, never stored, for the
  pictures of the settings, see "Settings tabs" in `docs/window.md`). They carry
  `demo = true` and GUIDs `Player-0-FAMDEMO..`. Language as with the chronicle's samples (since
  2026-11-24 Famulus's); the three others are called in English Kael Thornwood, Tomas
  Greywind and Ena Silverbrook.
  - **Since the groups (2026-11-24)** they come from eleven made-up evenings over three weeks
    (`DEMO_RUNS`, groups with `demo = true` that never merge with real ones); days, times,
    bosses, meeting and the last-seen line are computed from them, the way counting would have
    written them. Before, the days were invented and matched no group. The most recent
    evening is today's once 23:20 has passed, otherwise yesterday's. Times now: Mira 32
    h 20 min, Borin 20 h 50 min, Lysa 3 h 35 min, Ena 3 h 30 min, Kael 1 h 15
    min, Tomas 25 min (before, 25 minutes to 31 hours). Mira and Borin still tell a
    tier-up (Trusted), named bosses exist in Uldaman and the Deadmines, Mira and Borin
    are the regular group (six times in three weeks).
- **Not checked in game:** everything. In particular: whether `UnitName` returns first and last name
  for `party1`… as for `player`, whether `GROUP_ROSTER_UPDATE` comes by itself after login (otherwise
  `PLAYER_ENTERING_WORLD` catches it), whether `IsInInstance` reports `pvp` in Forever and whether
  the boss service hears bosses in Forever dungeons (`BOSS_KILL` does not come, 2026-11-29). `/fam test` checks the functions used (group `api`).

## Nearby (`nearbyFriends`)

Picked by the owner on 2026-11-25 from a list of new ideas by the assistant ("Wer ist in der
Nähe"), because it is of use without Famulus on the other side. Shows who of the player's friends
and guild is in the same zone or at a similar level. It reads the friends list, the Battle.net
friends who play this game and the guild roster; nothing is sent and nothing is stored. The
website shows the tab since 2026-11-27 (see "Demos" in docs/website.md), without the card and
without "Where your people are".

- **The owner's decisions (2026-11-25, on the canvas "In der Nähe – Entwürfe", claude.ai artifact
  `Ste3CibFuPCTWcoBaWXxaY`):** the card in form B, people's crests (class icon, ring of the bond)
  instead of a compass picture like the other live cards; a tab "In der Nähe" / "Nearby" with the
  fellows; guild members count from the start. Everything else was the assistant's
  proposal, accepted without objection: no cards in cities and inns, the whisper button, the rail.
- **Structure:** feature `nearbyFriends` (`Modules/Campfire/NearbyFriends.lua`, category
  `campfire`, off by default because it listens to game events), the reading in
  `ns.NearbyService` (`Modules/Campfire/NearbyService.lua`; the window reads it too). Options
  `guild` (on), `cities` (off: in cities and inns many people are online at once) and `sound` (on).
- **Who:** online friends (`connected`), guild members online and not on the mobile app, Battle.net
  friends whose game is this one (`clientProgram == BNET_CLIENT_WOW`, `wowProjectID ==
  WOW_PROJECT_ID`, as Blizzard's friends frame decides it in `Blizzard_FriendsFrame/Camelot`).
  Not the player, and people in the player's group are left out of cards and list. Someone on
  several lists counts once (by `SocialService.Key`): "from" is the friends list before
  Battle.net before the guild; the zone from the friends list or guild roster beats Battle.net's,
  because Battle.net names it in the friend's language (a friend who plays in English only matches
  where the names are the same). The guild roster gives level and zone since this feature
  (`SocialService.EachGuildMember`, values 4 and 6). A whisper uses the name as the list wrote it,
  realm and all (`ChatFrameUtil.SendTell`, as Blizzard's friends frame does); Battle.net friends
  get a Battle.net whisper (see below).
- **Who uses Famulus (the owner's request, 2026-12-01; seen in game, "Funktioniert"):** a row
  of the tab has a column before the whisper with the logo (16 px, `UI.media.logo`): lit for
  someone whose Famulus answered this session, its tooltip "Uses v0.6.0"
  (`ui_near_famulus_release`, without a plain release `ui_near_famulus`); grey for everyone
  else, one line "Not sharing, or doesn't use Famulus yet" (`ui_near_famulus_off`): without
  sharing a Famulus listens to nothing, so no answer cannot tell the two apart. Telling them
  apart would need an answer with sharing off, against the rules for defaults and idle cost. Read from `sharing.Famulus` (see
  "The sender's release in the greetings" in docs/sharing.md), so the column is there only
  while sharing runs ("Nearby" sends nothing of its own) and never for someone out of reach.
  For it the bond moved from 80 to 73 % of the width, place and level a little too. Not on the
  cards.
- **Out of reach (the owner's request, 2026-11-27):** Forever has no servers as in retail, only
  modes (Normal, PvP, RP, RP-PvP), and friends can only play together in the same one. The tab
  showed Battle.net friends in another mode like anyone else, "Here in Tanaris" and cards
  included, because a zone is compared by its name. The owner still wants to see them and their
  progress. Friends list and guild hold only characters of the player's mode, so only Battle.net
  friends can be out of reach: another mode or the other faction (`factionName ~=
  UnitFactionGroup("player")`). The mode is the middle of the game account's `richPresence`
  ("Forever - PvP - Redridge Mountains", `NearbyService.Mode`), the player's own from
  `C_BattleNet.GetGameAccountInfoByGUID(UnitGUID("player"))` or, failing that (2026-11-30 a
  friend on PvP showed as in reach, so the client probably does not give the player's own game
  account; Blizzard uses this call only for friends), from a Battle.net friend who is also on the
  friends list or in the guild, who shares the player's mode; without either only the faction counts.
  - **Why not the realm (in game, 2026-11-27):** `GetRealmID()` says 0, `GetRealmName()` is
    empty, and `realmID`, `realmName` and `realmDisplayName` are empty for every Battle.net
    friend. `C_BattleNet.IsGameAccountOnSameRealm` (which Blizzard's tooltip uses for "cannot
    cooperate") and the server in the GUID (`Player-6855-…`) differ even for a guild member in
    the same mode, and a whisper by character name to a friend in the same mode with another
    server arrives. Modes seem to be made of several connected realms (until 71037 their names
    read like "CAMWOW EU4 Realm 2 PvP"), and those answers name the home realm. A first version
    used them and set friends in the same mode apart. Layers cannot be read for a friend at all:
    Forever has no layer API, only group members (`UnitPhaseReason`), invites and visible players
    tell (VoidLayer's notes).
  - `NearbyService.People` gives `out` (the reasons as the window says them, "Realm PvP" with
    `ui_near_realm`, the faction's name from `FACTION_<NAME>`, joined by "  ·  "), `mode`,
    `faction` and `bnet`, the account name. Someone out of reach gets no card and does not count
    in "Here in …", "Similar level", "Also online" or "Where your people are"; the tab lists them
    last in a section of their own, "Out of reach · N · other realm or faction" (German "Außer
    Reichweite"), drawn at UI.disabledAlpha (0.78), "Realm PvP" and the faction in its colour instead of
    "Battle.net".
  - The owner chose the proposal ("Ja, umsetzen") with the other faction counting as out of reach
    as well, and the tab keeps its name. The assistant's decisions: the name of the section, the
    words, the faint rows, no option to hide them. Checked against the mock only; the data it
    rests on was seen in game. Open in game: whether a friend in another language writes the mode
    the same way (it is compared as written). `/fam test` reports the player's own mode, the
    friends' modes and for how many the faction is named, without names (group `names`,
    "Battle.net modes").
- **Whisper to Battle.net friends (2026-11-27, the owner's request):** whoever was met on
  Battle.net first (not on the friends list or in the guild) gets a Battle.net whisper
  (`ChatFrameUtil.SendBNetTell(accountName)`, as Blizzard's friends frame does), out of reach or
  not: Battle.net reaches them in any mode. Before, only those found out of reach got it, and the
  character's name (Battle.net gives no realm) cannot reach another mode.
- **Cards** (the assistant's rules): one when the player arrives in a zone (`ZONE_CHANGED_NEW_AREA`,
  `PLAYER_ENTERING_WORLD`, switching on) for everyone there (head "Mira and Kael", title "Also in
  Tanaris"; three names at most, then "and 2 more"), three seconds later so the lists can answer; one when
  someone arrives in the player's zone or comes online there (head "Lysa", title "Now in Tanaris
  too"; the card's rows since 2026-11-27, see "Three rows" in docs/chronicle.md). Whoever
  turns up within two seconds shares a card. Someone who arrives is told only once they are still
  there 90 seconds later (`STAY`; a look then asks for fresh lists): the lists do not say whether a
  friend is on a flight that only passes over the zone, and such a card came before (2026-11-30,
  the owner's report). Whoever is there when the player arrives is told at once.
  `ZONE_CHANGED_NEW_AREA` counts as arriving only if `ns.Zone()` differs from the last arrival:
  the client sends it within a zone too, and a boat leaving Stormwind's harbour brought a card
  "Also in Stormwind" for friends who had been there all along, quiet in the city (2026-12-06,
  a player's report; the cause is the assistant's reading, not seen in game). None in cities and inns (`IsResting`, unless
  `cities`), in instances, in flight; landing (`PLAYER_CONTROL_GAINED` after a look found the player
  on a taxi) is arriving, control back after a stun is not. The same person in the same zone at most
  once in 30 minutes (`REPEAT`). After a `/reload` the first ten seconds are only taken note of
  (`HUSH`). Who was in the player's group is in the last look, so leaving the group brings no card.
  The detail line of one person: level, class, then the bond's tier for a fellow, else
  where the player knows them from ("Friends list", "Guild", "Battle.net"); of several, their
  levels. Crests: the closest bond first; one crest of 48 px or two of 40 side by side
  (`story.people` in `UI/Feed.lua`). Place, duration and "Keep cards" are the live
  feed's (its cards wait their turn and stay like the live feed's); the sound is the same file
  (`UI.Feed.Chime`), with an option of its own.
- **Whisper from the card (2026-11-28, the owner's request):** a card's last action opens a whisper
  (`story.actions` in `UI/Feed.lua`, icon `chat`, never "given", so the card stays after a
  click; until 2026-11-30 it sat in the slot of the reaction). One person: it opens the whisper (`NearbyService.Whisper`). Several players open
  the shared `UI.ContextMenu` anchored at the cursor on `UIParent`. It stays
  when the card fades. Each row shows the full name alongside any alias so
  players who share a nickname can be told apart. The settings' picture shows the button too. Checked
  against the mock only; open in game: the menu at the cursor, and opening it in combat.
- **Up for a group (since 2026-11-30, the owner's request: "explicitly an offer", not a
  hello):** if anyone on the card has Famulus that answered this session (`sharing.CanOffer`,
  so `sharing` and its `reactions` on), the card has two actions (the owner's choice): a waving hand at the end
  (`wave.tga`, Phosphor's `hand-waving` Bold) and the whisper left of it (`story.actions`;
  the slot of the reaction stays empty). A click on the hand offers
  everyone on the card who can take it a group (`sharing.OfferGroup`, `1~G`), lights the hand,
  and the card goes as after a reaction. Without anyone to take it, the whisper stays alone as
  before (Battle.net friends and friends without Famulus). The friend sees a card in the live
  feed: their name, "Up for a group" (`c_group_offer`), the zone below, and two answers: invite
  them into the group (as for help offered, see "Offer help" in docs/chronicle.md) and a speech
  bubble that opens a whisper (`feed.GroupOfferStory` in `LiveFeed.lua`, under the live feed's
  switch "reaction"). `/fam feed test` shows both sides with one account. Not sent:
  the zone (the friend reads their own). Checked against the mock only; open with two accounts:
  the offer arriving, and the whisper to the name sharing gives.
- **Fresh lists:** friends list and Battle.net report changes themselves (`FRIENDLIST_UPDATE`,
  `BN_FRIEND_INFO_CHANGED`); the guild roster only comes when asked. While the feature is on, a
  ticker asks for both every 60 seconds (`POLL`; `NearbyService.Ask`, at most every ten seconds),
  and so does arriving and opening the tab. List events within a second lead to one look.
  `NEARBY_CHANGED` redraws the tab while it is open.
- **Tab "Nearby"** (German "In der Nähe"; its own tab again since 2026-12-02, the owner's
  request: from 2026-12-01 it and the readiness were one tab "Readiness", where those up for
  something were only the top section of a long list) (`O.NearbyTab` in
  `UI/Window/Areas/Nearby.lua`, list `UI.NearbyList` in
  `UI/Fellows.lua`, rail card `places` in `UI/Window/Rail.lua`): sections "Here in <zone>", "Similar
  level" (up to 5 levels apart), "Also online" (40 rows, the rest counted) and "Out of reach"
  (see above). Whoever is up for something stays in their section, their readiness below the
  name and the hand in the logo's place.
  **As tiles (since 2026-12-02, the owner's request):** two buttons at the list's top right,
  beside the first section's title, switch between rows and tiles (`menu`, `tiles` icons;
  "As a list", "As tiles"). A tile is built like one of the closest fellows (three in a
  line, 246 high): crest with the bond's ring, name, class and from where, or what they are up
  for in the accent, the bond, "Level 41  +1", the zone; a sunken foot with
  the buttons side by side, centred together (the hand, then the whisper; no accent); the logo in
  the top right corner (the owner, after the first looks in game: the buttons first stood in the
  top corners, then at the foot's right beside the zone). The choice (`O.nearbyView`) holds on "Nearby"
  until `/reload`, as the fellows' sort does; it is not saved. A row: crest with the
  bond's ring, the alias or name, below it the name under an alias, class and from where; level and
  the difference to the player's; zone (the player's own in the accent); the bond's badge; a button
  that opens a whisper. Each row centres the name and optional second line together
  beside the crest. A click on a fellow's row opens "Your story". Beside it "Where
  your people are": the zones, the player's first, then the fullest, with the levels there.
  Switched off, the tab says how to switch it on. The search finds nothing here.
- **Open in game:** whether `FRIENDLIST_UPDATE` comes when a
  friend changes zones (otherwise the ticker catches it within a minute), whether the guild roster
  is refreshed every minute when asked, whether Battle.net's `areaName`, `characterLevel` and
  `className` are filled for Forever, and whether `PLAYER_CONTROL_GAINED` comes on landing.
  `/fam test` checks the functions used (group `api`).

## Exchange (`exchange`, working name, 2026-12-15)

- Exchange starts on. Manage sharing under Exchange › Settings. The player can browse without posting. The
  three-column notice board groups items by character. Searching a localized item
  name narrows the active filter and highlights matching items on the board.
  Board items use 18-unit icons and plain names. Game tooltips retain quality
  colours. A two-unit accent line marks offers matching a saved request.
  A green line marks requests matching a saved offer. Search gives other
  matches a neutral line. The legend mirrors these indicators. All rows
  align item icons at the left edge. Only the bag and count
  appear on the right. A single inset hairline separates the two sections
  only on mixed cards. Requests use green headings and offers use the
  accent colour. Each section shows three entries
  initially, prioritising recommended recipes, then personal matches and owned requests, with names
  sorted within each group. A chevron below the items shows the hidden count
  and toggles the rest per member and side. Search always
  shows every match. A folded request section sums hidden bag and bank stock
  once per item, with a breakdown on hover. Offline advice and whisper actions
  share the same minimum footer height. An envelope marks offline advice.
  The compact header uses action padding. The crest identifies the class. Shared primary
  professions and ranks use caption size under the name, as does the fold
  control. Long pairs break between professions. See [primary professions](sharing.md#primary-professions).
  The player's saved requests and offers use square icons with item or recipe
  tooltips. The editor keeps the full names and removal controls.
  A fixed 38-unit legend with a full-width divider below the scroll area explains the marks on hover.
  It appears only with cards and includes the neutral line only during a search.
  Its layout follows the width, font, language and visible symbols.
  Each owned recipe is ranked at most once per board refresh, including
  bank stock. A matching exact request takes priority over a category on
  the same card. The star and accent heading appear only on hover. The category
  tooltip lists up to five recipes the recipient benefits from most and
  reports any remaining count. Searching never changes the winner.
  Stock alone adds the bag count and qualifies
  for “I can help” without implying an offer.
  The same pass counts each character once per matching filter and builds
  only the selected cards. The search and filter reset independently. If
  another filter would reveal results, the empty state offers to reset the
  filter. Otherwise it offers to clear the query.
  “For me” finds offers
  matching the player's requests. “I can help” finds requests for items the player
  offers or has in this character's bags or bank. It leaves the saved offers unchanged.
  The sidebar badge counts each matching character once, independent of the current
  search, without loading item names or icons. Clicking it clears the search and
  applies “I can help”. Migration 8 removes the old list preference from both profiles.
- Online guildmates have a whisper button in the card footer.
  Offline requests suggest mailing the items. For an offer,
  the hint suggests asking by mail. Famulus never sends mail.
- A backpack on the right of a guildmate's request shows the character's total
  (e.g. `12x`). All visible badges share the width of the widest localized
  total in the current font, measured once per distinct total per layout.
  Icons align on the left and counts on the right. Both use muted text colour
  until hover, when they take the accent. Hover shows separate bag and bank
  counts, including zero.
  With an empty query the board also supplies the sidebar total. A filtered
  search never replaces that total. The exchange reuses unchanged member
  records between roster updates and keeps demo names for the current locale.
  The board retires only controls that left the layout since its last draw.
  The board and help filter share one stock check per
  distinct request matching the query, including the personal reagent bank and excluding
  the account bank. Bag and bank events refresh the visible exchange. No counts
  are saved or sent. Check bank counts with the bank closed in Forever.
- Bag and personal bank tooltips show guild requests in a section with a green heading.
  The Exchange option `tooltips` defaults to on. Switching it off skips slot
  reads on hover and hides the same additions in the demo mail preview.
  The offer filter is disabled until tooltips return and keeps its saved value.
  The board and mail assistant remain available.
  By default, the Exchange option `offersOnly` hides that section for items the
  player requests, even when nobody offers the item. Recipes keep the requester
  list and recommendations for both exact and profession requests. Disabling
  the filter restores both sections on the next hover. The board and mail
  recipient list ignore this local display preference.
  An accent heading introduces offers only when the player's saved post requests
  the item. The same check as the board covers recipe categories, excludes
  learned recipes and honours an explicit request for another copy.
  Each section lists up to three names with online members in green and offline members in grey.
  By default online members come first, then character name breaks ties.
  Local aliases appear in parentheses
  after real character names, just as on the board and in the list.
  A fourth match in either section adds one shared hint after both lists.
  Demo mode uses sample posts even without a guild. Clearing the demo
  restores live posts on the next hover. The offer index is built lazily
  for players with a saved request and expires with the request index.
  Hovering reads only the current slot and sends no messages.
- For recipes with a known minimum rank, the lowest sufficient rank comes
  first, followed by higher ranks, unknown ranks and then insufficient ranks
  closest to the minimum first. Ties use the default ordering. Confirmed
  knowledge suppresses category matches. An explicit request for a known
  recipe remains last. Only the first sufficient candidate without confirmed
  knowledge gets a recommendation, stored per item in mail. This checks rank
  alone, not reputation or specialization. Rank buckets are shared across
  plans in the same request list and rebuilt lazily after a rank update.
  Bag tooltips align the accent star and padded bullet in equal 12-unit
  texture boxes. Each visible rank follows the alias and localized profession
  name. Unknown ranks omit the suffix. Regular items keep the compact list.
- Exchange keeps duplicate items on the same side and unconfirmed text
  in the input field with an inline explanation. Adding an item on the
  opposite side moves it. Saving an unchanged post skips the outgoing queue.
  Exchange and Readiness confirmations describe the local change. They do
  not imply delivery to other players. Checked in the mock.
- Empty boards offer a first post only when there is no draft or saved post.
  The action opens the editor. Only saving publishes. Clearing a query preserves
  the active filter. A separate reset shows all posts. A missing first roster
  shows a loading state instead of claiming there are no posts. Exchange asks
  for a fresh roster on a guild change. Nearby also waits for the first
  requested friends list or guild roster before reporting nobody online.
  Readiness links to its own switch or to Chronicle sharing as needed.
- Missing item data triggers one explicit request per pending ID. A horizontal
  highlight moves across a placeholder until the name and icon are available.
  Both `GET_ITEM_INFO_RECEIVED` and `ITEM_DATA_LOAD_RESULT` refresh pending items.
  One shared timer handles all visible item deadlines, including names still
  needed to filter posts. Partial results remain usable. A failed request or
  eight seconds without a result hides the suggestion and shows a notice.
  An incomplete search is distinct from a search with no matching items.
  Saved entries remain on the board. Leaving the tab stops animations and lets
  the next visit retry. Check the fade and clipping in the client.
- With Exchange enabled, `/fam exchange demo` shows six sample characters and a
  matching sample post of your own, even without a guild. Board search,
  filters and editing work. Demo edits stay in memory and whispers are disabled.
  Hover over Silk Cloth to see two online requesters, one offline requester,
  Lysa's offer and the common hint for the fourth requester.
  Both Exchange demos build category totals once from the same fictional
  bag and bank items in `FellowService.DEMO_STOCK`. Each sample recipe
  supplies its profession ID so ranking works with a cold item cache.
  The minimum still comes from the live catalog. Hovering a sample recipe
  in the mail assistant previews the bag tooltip's requester list without
  reading a bag slot. Demo rows cannot address a letter or attach an item.
  `/fam exchange demo clear`, disabling Exchange or reloading restores the live view.
  Normal guild sync continues separately while the demo is visible.
- Click Change. Drop a bag item into either field, focus the field and shift-click,
  or type part of a name and click a suggested item. Enter accepts an exact
  known name, item ID or item link.
  Since 1.0.1, both fields share ItemSearchService. It searches guild posts,
  observed bag and personal bank items, the profession suggestions, the
  rank-independent reagent list and all teaching items in RecipeService.spells.
  Names use the game client language, even when the addon language differs.
  Bank IDs are observed on bank opening or a shared inventory scan and stay
  in memory for the session. The account bank is excluded. Demo searches use
  sample stock. No inventory or search index is saved or sent.
  The first query starts a bounded name lookup after a short delay. Batches
  process up to 96 IDs with at most 12 explicit cold requests per pass.
  Exact names rank before prefixes and other substrings. Only the best eight
  matches need icons. Items already in the current draft column are excluded
  before ranking. A thin rule separates results from the current selection
  when both are visible. Matching selections use the skin's chosen state.
  When all matches are selected, an inline gold info notice distinguishes
  one item from multiple items without setting an input error. Clearing both
  fields or hiding the editor stops work.
  With empty fields, Enter can save a nonempty post. Removing a post
  requires clicking Save. The editor replaces the board, toolbar and legend
  and skips building guild cards. Tab cycles between requests and offers.
  The left 70% groups the two columns of profession suggestions with requests
  above the divider for offers. The right side reuses the board card for a local preview,
  sorted by item name and independent of the board query. It excludes stock,
  matches and contact actions. Sharing notices follow available primary professions
  and draft recipe requests. The demo shows a local-only notice instead.
  Publish (or Save for existing posts) and Cancel stack at the bottom right.
  The editor and vertical divider fill the available viewport and grow with
  either column when the form needs to scroll.
  Saving or cancelling restores the previous filter, query and scroll offset
  within the new content bounds. Chips and unconfirmed text survive navigation and search. A
  different guild or demo data owner starts a fresh editor. The editor
  groups suggestions by profession and rank. Click a chip to remove it.
  Adding an item to the other side moves it. Save publishes both sides, including
  empty lists. Cancel discards the draft. No quantities, prices or automatic expiry.
- `ExchangeService.Suggestions` uses approximate skill bands in `Data/Materials.lua`.
  Clicking a suggestion adds it to the draft requests. Independently, learned
  professions with supported recipe subclasses offer whole categories. The
  optional `recipes` field stores selected skill lines outside the two item lists.
  Recipe and material suggestions share one group per profession and selected
  requests wrap together. Labels follow the addon locale. Only confirmed
  knowledge excludes a category match. Exact item requests always take priority.
  For me consults the current character's spell book once per candidate per
  render. I can help, the sidebar, outgoing markers and bag badges consult
  the requester's fresh mask. Inventory counts are shared by item and filtered
  per requester, including separate bag and bank totals. A category stays
  visible on the unfiltered board even if nothing currently matches.
  The tooltip merges exact and category matches before sorting and limiting names.
  Bag tooltips read binding on the hovered slot only. Bound copies and
  unreadable binding flags suppress both exact and profession requests.
  Inventory lookups share a lazy scan of bags and accessible character bank
  tabs. It retains discovered IDs for search, subtracts bound quantities
  from stock and keeps the last observed bank bindings until the bank is
  accessible again. Binding for unseen bank items may be unknown. Inventory
  events invalidate totals. Explicit offers remain separate from stock.
  The editor explains that requesting a profession also shares confirmed
  recipes for that profession while the request is active. See [sharing](sharing.md#guild-exchange) for the protocol.
- Checked against the mock. In Forever verify the guild name and roster, shift-click,
  bag drops, loading uncached items, long labels and tooltip positioning. Test joining, editing,
  removing and disabling with two guildmates, including a reconnect.

### Mail assistant (2026-12-17)

Source review for Forever 1.60.1.71427, matching the installed client.
In-game screenshots confirm the panel beside the inbox, including alias and
quantity. The owner verified recipient selection, automatic subject and item
attachment in Forever. Draft conflicts and delayed confirmation are mock-tested.

**Exchange › Settings › Mail assistant** (`exchange.mail`, off by default).
Forever documents
[mail events](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/MailInfoDocumentation.lua#L93-L149)
and [bag slot data](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_APIDocumentationGenerated/ContainerDocumentation.lua#L766-L782).
The [mail UI manifest](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_MailFrame/Blizzard_MailFrame.toc#L5-L6)
in the same source tree lists only `mainline`. Treat the frame names below
as candidates until verified on Forever. Check capabilities at the mailbox.

- `UI/MailAssistant.lua` listens for `MAIL_SHOW` while enabled. The first
  refresh waits for layout and builds a panel only for matches. The scroll
  viewport reuses up to eleven rows. Closing the panel dismisses it until
  the next visit. Closing the mailbox, disabling the option or changing
  profiles invalidates pending work.
- Prefer the right of the visible mailbox. Compare bounds in the same
  effective scale and try the left if necessary. Hide if neither side
  fits or the anchor is unavailable. The [letter reader](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_MailFrame/MailFrame.xml#L900-L903)
  opens 46 units to the right. Suspend the panel while reading a letter.
  Use guarded visibility hooks and reposition after dragging. Never move
  Blizzard frames, change their strata or replace their handlers.
- Scan carried bags including the reagent bag once per refresh. Sum eligible
  stacks by item ID. Skip locked, bound, account-restricted, unreadable
  and secret values. Recheck unresolved data when available. Bag metadata
  alone cannot guarantee that the server will accept an attachment.
  Exchange stock totals include the bank and the help filter includes
  offers, so neither represents the contents available to mail.
- `EachRequest` in `Exchange.lua` shares the reverse lookup with bag
  tooltips. Mail includes all matches grouped by character with aliases.
  Characters with recommendations come first, then online status and name
  break ties. Within a group, recommended plans appear first with a star.
  The star has its own hover target without a mail action. The item retains
  the regular game tooltip. The same shared item has no star for another recipient. An explicit
  request takes precedence over a known recipe.
  Quantities describe the same stock across recipients. Both demo modes
  use only the positive item IDs and carried counts in `DEMO_STOCK`.
- Bag, mail attachment and relevant Exchange changes share an 80 ms
  refresh while visiting. Each pass scans carried slots once, checks account
  restrictions where supported and resolves each matched item once.
  No per-frame polling, full recipe scan, saved inventory or extra guild traffic.

**Compatibility checks.** Local source inspection found that FlareUI
7.3.12 adds an address book to the recipient field and hooks sending
(`Modules/Tweaks.lua`). OneForAll 6.17.0 lists both mail frames as movable
(`QoL.lua`). No direct mail frame modification surfaced in the inspected
Polestar 0.5.0.3 code. Keep all controls in Famulus. Test with the default
UI first, then with these add-ons together, including dragging, small
screens, opening a letter, rapid close and reopen, empty bags, split stacks,
bank-only matches and disabling Exchange with a pending refresh.

**Composing mail.** A name click selects the send tab and fills an empty
recipient with the full roster name. An item click does the same and adds
one stack. The tooltip specifies the next stack size, the row the total.
Both demos and the settings preview are read-only. Another recipient,
an unaddressed draft with contents, money, COD or reply mode block changes.
A matching recipient can receive additional attachments without replacing
existing ones. Every attachment checks the exact bag slot and quantity.
Only the client sends mail. No retry follows a rejection or timeout.

**Live checks.** If the actions are unavailable, run these read-only probes with the mailbox
open, then repeat on the send tab and while reading a letter.

```text
/dump MailFrame and MailFrame:IsVisible(), OpenMailFrame and OpenMailFrame:IsVisible(), SendMailFrame and SendMailFrame:IsVisible()
/dump type(SendMailNameEditBox), type(MailFrameTab_OnClick), type(ClickSendMailItemButton), type(HasSendMailItem), ATTACHMENTS_MAX_SEND
/dump type(C_Container.GetContainerItemInfo), type(C_Container.PickupContainerItem)
```

Presence alone does not prove that an add-on can call these functions safely.
The reference UI [switches tabs](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_MailFrame/MailFrame.lua#L189-L217),
[fills the recipient on reply](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_MailFrame/MailFrame.lua#L1093)
and [handles attachment clicks](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_MailFrame/MailFrame.lua#L1495-L1499).
Verify each action separately with a disposable item and an unsent draft.
Require explicit clicks, a verified full roster name and an empty or matching
recipient. Preserve existing drafts. Before attaching, recheck the recipient,
cursor, source slot, stack size, locks and free attachment slot. Confirm the
result on `MAIL_SEND_INFO_UPDATE`. Never retry automatically or send mail.
Keep the panel read-only if capabilities are missing or another UI owns the draft.

## Readiness (`readiness`)

Since 2026-12-01 players can share what they want to do and let others know they would
come along. The owner saw plans in game on 2026-12-14. The new layout below has been
checked against the mock only.

- **Structure:** feature `readiness` (`Modules/Readiness/Readiness.lua`, category `readiness`, on by
  default since 1.0.0), no options. Sharing carries it (`1~B`, `1~I`, see "Messages" in
  docs/sharing.md): without "Share events" the Readiness page says so. The dungeons the
  window suggests are `FellowService.dungeons` (`Modules/Campfire/Data/Dungeons.lua`: map ID,
  English name and fallback levels, including the nine Forever additions).
- **Level recommendations (2026-12-15):** `ReadinessLevelService` reads the
  Group Finder catalogue on demand and caches it per category until disabled.
  Empty or incomplete reads retry on demand after ten seconds. Use the suggested
  minimum and maximum, capped at 60. Dungeon activities use instance IDs, with
  wings combined from the lowest to highest suggestion. Missing recommendations
  fall back to the dungeon table. Zone activities use continent IDs, so match
  localized names in the game language, with `Data/ZoneActivities.lua` for
  exceptions. Try `C_Map.GetMapLevels` for unmatched zones. With no valid range
  show only the open quest count in the editor. See docs/testing.md for coverage.
- **What:** up to three kinds (`readiness.KINDS`: dungeon, questing, levelling, professions, PvP,
  company; a fourth chosen pushes the oldest out), a dungeon (any, or one of all those near
  the player's level, named by the client, `GetRealZoneText(map)`, else in English).
  The editor shows the recommended level range below each known dungeon name.
  Dungeon and zone choices share a muted, left-aligned line four units below the
  title. Both append a positive quest count to the level range with a middle dot.
  The generic choice has neither. One account-wide slot holds the plan:
  FamulusDB.readiness = { kinds, dungeon, roles, zone, owner, updatedAt, leftAt, switched }.
  PLAYER_LOGOUT records the owner's departure. A reload or same-character login
  within an hour resumes the plan. Logging in on another character parks it,
  even when Readiness is disabled on that character. Only the owner can resume
  it, within ten minutes of the original logout, inclusive. Subsequent switches
  and reloads do not extend the window. A new plan replaces the parked plan.
  Expiry is checked at login or enable without a timer. Disabling an active
  plan ends it. Migration 10 retains older plans with a known quest owner only.
- **Dungeon roles:** The optional three chips allow any combination, on any
  class. Changing destinations retains the selection. Removing the dungeon
  activity clears it. The editor, filters and cards use Famulus's shield,
  first-aid cross and crossed swords. The saved plan and compact previews
  show icons with a localized tooltip. Board cards put icons and names below
  the panorama or generic activity, wrapping whole roles as needed. Measurements
  are reused until the role combination, locale, font or width changes.
  The dungeon filter (also a dungeon-only board) shows role counts if anyone
  supplied roles. Selected roles match by union, with each person shown once.
  Open roles are visible without a role filter. Unavailable selections clear
  automatically. Demo roles are damage for Mira, tank and damage for Tomas,
  healer and damage for Ena.
- **Who sees it:** everyone whose Famulus answered this session, when it is set or ended, and
  whoever says hello later (`FRIEND_HELLO` from `handlers.H`), also that none runs: an end lost in the queue (a `/reload` during a boss fight) would else stay with them until the player goes offline. Nothing is passed on through
  others and nothing of anyone else is saved: a friend's readiness lives in memory until it ends,
  they go offline (`FRIEND_GONE`) or sharing goes off. Untrusted: three kinds of plain letters at
  most; a kind this version does not know is left out.
- **Quests in common (2026-12-14):** The editor offers "Any zone" and zones with open
  quests, with counts. It also shows open quest counts on the suggested dungeons.
  Saving a specific destination after the disclosure opts the current character into
  sharing its open quest IDs for that destination. A combined plan can share both lists.
  The owner's local GUID binds the destination and permissions to that character.
  No quest list is stored in SavedVariables.
  - `ReadinessQuestService` groups open, readable quests by client heading. The zone
    selector matches those headings to zone maps under `ns.WorldZones()`. Dungeons use
    the instance name, English fallback or an observed client heading in `Data/Dungeons.lua`.
    Different names can leave a destination unmatched. A quest filed under a zone
    stays there even if it takes the player inside an instance.
  - Each activity with shared quests starts with a collapsed count and chevron.
    Clicking shows all shared quests. Rows are allocated on first expansion.
    The open state follows the character, activity and destination across
    refreshes, filtering and reordering. The toggle uses the accent on hover.
    A readable positive `C_QuestLog.GetInfo` level prefixes each title as `[25]`.
    Only the prefix takes the player's quest difficulty colour, following
    [Forever's quest map](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_UIPanels_Game/Mainline/QuestMapFrame.lua)
    (1.60.1.71427). Each title has a separate hover area at least 20 units high.
    Since 2026-12-15, hovering a real quest opens a single reusable Famulus card
    (`UI/Widgets/QuestTooltip.lua`) next to its row. It flips left near the right
    edge. `ReadinessQuestService.Details` reads the brief by log index and progress
    by ID without changing the selected quest. Counters start dim, use the accent
    after the first step and turn green with the completed objective. Forever
    bronze uses the undimmed game tooltip border, game font and gold headings.
    A divider separates objectives from
    fixed rewards and item choices. Reward calls follow
    [QuestUtils](https://github.com/Gethe/wow-ui-source/blob/28a0b3411eda620d36866662e04400b8d27cdd2f/Interface/AddOns/Blizzard_FrameXMLUtil/Mainline/QuestUtils.lua).
    Fictional titles have a demo hint. No levels, objectives or rewards travel.
    Checked against the mock only. Verify tooltip content and colours in game.
    No own plan is required. Two questing plans match as activities if their zone IDs
    agree, including two open choices. Quest list updates leave interest and plan age alone.
  - The log observations are confirmed in game (docs/testing.md). The editor,
    destination matching and exchange have been checked against the mock only.
- **Plan age (2026-12-14, owner's request):** each explicit save sets `updatedAt` from
  [GetServerTime](https://github.com/Gethe/wow-ui-source/blob/734f065329cff4992835b01a84f210a297db91b6/Interface/AddOns/Blizzard_APIDocumentationGenerated/SystemTimeDocumentation.lua#L28-L35)
  (Forever 1.60.1.71037). Queue delays, greetings, replies and quick relogs preserve it.
  Friends' cards with valid timestamps show a clock and “< 1 h” for the first hour and
  completed hours thereafter, including past 24 hours. The player's own plan and cards
  without a usable timestamp omit the clock and reserve no space for it.
  One timer wakes at the next hour boundary among the displayed cards and stops when
  the grid hides or no visible card has an age. An old
  saved plan acquires a timestamp only when saved again. Checked against the mock. Confirm the server
  clock on two clients in game.
- **Interest:** the hand in Nearby, the button on a plan or the live feed sends `1~I` once
  per person and plan. A changed plan allows another reply. Replies appear on the player's
  own plan with separate whisper and invite actions, and in the live feed. Ending the plan
  clears the replies.
- **Sample data (2026-12-02, the owner's request):** `/fam readiness demo` shows five plans from
  `FellowService.DEMO_PLANS` and one interested player. Filter by Dungeon to compare
  three panoramas. Tomas and Ena normally show Uldaman and the Deadmines, using
  only matching open quests. If Mira already has one of those destinations,
  the matching sample switches to the Stockade to keep three distinct images.
  `/fam readiness demo clear` removes only them (`readiness.Demo`, `ClearDemo`). Held in memory
  like any friend's readiness, so `/reload` forgets them; no card, nothing sent; the hand on a
  sample friend only lights up. Needs readiness and sharing on (else the chat line says how).
  Their cards compare the sample level to the current player. Only live data
  supplies a current zone.
  The first two plans simulate shared dungeon and zone quests (2026-12-14, mock only).
  Each uses the character's open IDs for the published destination when available,
  otherwise the destination with the most readable titles. Without usable quests
  for that activity, four fictional titles from `Data/Samples.lua` appear for The
  Stockade or Duskwood. Their tooltips identify them as examples without
  querying the client or inventing progress. These titles never enter the real quest index. Run the
  command again to refresh the sample destinations after changing the plan or log.
- **Live feed:** a switch of its own among the kinds (`readiness`, flame, on). A friend's new
  readiness: their name, "Up for The Deadmines, Questing" and the hand plus the whisper
  (`feed.ReadinessStory`); a changed one brings no card, and one per friend per minute at most.
  An interest: "Would come along", the player's readiness below, invite and whisper
  (`feed.InterestStory`, the answers of "Up for a group"). Not in the feed: ending or changing it.
  `/fam feed test` shows both with one account.
- **Window (2026-12-14, owner's choice of the activity filter and three columns):**
  Plan edits stay local across tabs, pages and searches. Compare the ordered
  activities, dungeon and zone with the original plan before asking about
  unsaved changes. Cancel drops only the draft. Checked against the mock.
  `O.layouts.readiness` uses the full content width. `UI.ReadinessCard` contains the player's plan,
  its editor (`O.readinessDraft`) and replies (`UI.LayPeopleRows`, shared with the rail).
  Nearby rows reserve exactly the width of visible actions and the bond
  badge. Both secondary text and zone names can wrap to two lines. Clipped
  labels share a tooltip. The zone rail also measures the count and level.
  In the readiness editor the left 70% holds three choices per row. Each
  grid shares the height of its tallest choice, including wrapped names.
  The title rises by half the space taken by its second line and gap, so
  the pair stays centered. The icon follows the title. A vertical line
  separates the right column with the plan preview
  (one icon per activity), conditional sharing notice and stacked save and cancel
  buttons anchored to the bottom right. New plans use "Post plan" and existing
  plans use "Save". The taller column determines the position of the form divider. Checked against the mock.
  The published plan occupies one compact bar with room for wrapping. The reply heading
  sits beside the first person, with additional replies aligned below that person.
  Without a plan the player can still browse other plans. The Readiness sidebar
  badge counts all other players with a plan regardless of the activity filter.
  It hides at zero and opens Readiness directly.
  - `UI.ReadinessGrid` offers only activities that match some but not all people. When none
    narrow the list, the whole filter row disappears. An empty or universal selection resets
    to Everyone. The grid has three equal columns, even when a filter leaves fewer plans.
    Pooled cards fit their contents with a minimum height of 180 UI units.
    A named dungeon gets a 72-unit panorama above its quests. A long localized
    title adds height below the fade. The first 20 units are clear, then a
    24-unit fade leads into the dark backing behind the shield and title. The board uses the client's loading screen
    FileDataIDs in `Data/Dungeons.lua` (cross-checked with OneForAll's
    `Data/DungeonLoadscreens.lua`). The crop accounts for both 4:3 and 16:9
    source art. No external files or addon dependency are needed. Generic plans
    and maps without an image keep the compact layout. A texture rejected by
    the client is skipped until reload and triggers a deferred layout refresh.
    The scroll viewport finds the first visible banner per column by binary
    search and unbinds pictures that leave the view. No polling or ticker.
    Mock coverage includes all 28 mappings, long names, scroll reuse and failure.
    Artwork availability, cropping and contrast still need in-game verification.
    In sorted order, each plan goes in the shortest column (leftmost on ties),
    with a 12-unit gap. Expanding quests recalculates the positions and scroll
    offsets without stretching neighbouring cards. The list comes from sharing.
    Nearby can add class, level, difference and current zone. Without Nearby,
    visible dungeon plans can still use levels from one local roster snapshot
    per render. No level is transmitted. Unknown levels have no comparison.
    A shared activity sets the board panel's chosen accent border in addition
    to the link icon. Reusing the card for a non-match restores its normal edge.
    Cards and replies use the character name followed by the alias in parentheses. Cards
    dim the alias, show the class in its colour and put the signed difference in a small pill.
    The difference uses an 8% background tint. Eight units separate the name
    and alias from the detail line. The lightly tinted header centres the crest and text block vertically, including when
    the alias or zone wraps or only a name is available. The dividers below the header
    and the "Open to" row match the full-width footer line.
    Cards sharing the published plan's specific dungeon come first, followed by those
    sharing any other activity (including two open dungeon choices), then the remaining plans.
    Within each group, cards sort by absolute level difference, newest update and finally
    character name. Unknown levels and missing timestamps come last for their respective keys.
    Without a published plan all cards belong to one group. Differences
    of up to three levels are green, four to five yellow, and six or more red. Hovering the
    difference shows the player's level and advice for that range. The class crest shows
    bond progress, with the tier and time together on hover. A fellow's story is available from the
    people icon at the bottom right, even if Nearby is off. The story returns
    to the originating tab, preserving any filter, unfinished plan and scroll position. If the
    card moved, its new position determines the offset.
  - Under "Open to", each activity uses its filter icon at 14 units with an 8-unit gap.
    The quest toggle spans the card's inner width. Its arrow aligns with the role
    icons and the quest titles start under its label. Cards use the
    same level recommendations as the editor, in a smaller parenthesized
    suffix next to each dungeon or quest area. The measured suffix and the
    shared marker reserve space before name wrapping. The panorama title
    and shield sit three units lower, still on the dark portion. A hairline
    with eight units on either side separates activities after their quests,
    including an expanded list. Single activities have no extra rule.
    Missing, secret or invalid ranges stay hidden. Matches with the published plan
    come first on a lightly tinted row. Hovering the linked rings on the right shows
    the activity and explains that both players selected it. Long names wrap beside the rings.
    The age sits opposite "Open to", leaving
    the full header width beside the crest for the name and alias. The interest button keeps
    its width after a reply. A check replaces the hand and the tooltip confirms the reply.
    The footer groups the interest, whisper and optional story buttons on the right.
    The whisper button shows a speech bubble with a tooltip.
    Dungeons match on map ID, including two open choices.
    When only the player named a dungeon, a suggestion on the dungeon row can open
    a draft via `ChatFrameUtil.SendTellWithMessage` (Forever 1.60.1.71037,
    [ChatFrameUtil.lua](https://github.com/Gethe/wow-ui-source/blob/734f065329cff4992835b01a84f210a297db91b6/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua#L342-L359)).
    Only the player sends it. The recipient's current level must fall within the inclusive
    range in `Data/Dungeons.lua`. The padding in the player's own editor does not apply here.
    Hide the suggestion for missing levels, unknown maps, demos, Battle.net whispers and
    clients without the helper. Drafting a whisper sends no addon message.
  - Check in game with `/fam readiness demo` and another player for long zones, filter wrapping,
    replies, story navigation and the editable whisper draft.
- **Open in game:** whether `GetRealZoneText(map)` names a dungeon by its map ID in Forever, and,
  with two accounts, a readiness and an interest arriving.
