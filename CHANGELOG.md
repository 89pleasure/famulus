# Changelog

Every release has a section `## <version>` (the tag without the `v`, for example `## 0.2.0-beta.1`).
That section becomes the changelog of the file on CurseForge.

## 1.1.1

### Fixes

- The widget now updates the unread Chronicle count when you leave the
  Friends tab or close the window.
- Reacting to a feed card or a level celebration immediately marks that
  event as read. Other unread events stay in the count.
- After you offer help or react to a death, only your choice stays lit.
  Neither button shows a tooltip or responds to further clicks on that card.

## 1.1.0

### The Famulus widget

- Check new Chronicle events, see who's ready and find guildmates you can
  help from one compact bar. Drag the Famulus logo to move it. Open
  **Settings > Widget** to choose the bar, event cards or both.
- Click pause to silence notifications for 30 minutes. Right-click to
  choose the duration. Widget settings can also pause alerts in instances.
- Hover over a card to keep it on screen. Left-click a compact card to
  expand it or fold it back up. Right-click to dismiss one card or
  Shift-right-click to dismiss them all.
- Celebrate levels 40 and 60 with new animations, WoW sounds and a live
  reaction count. Other cards wait their turn. You can let these
  celebrations through even while notifications are paused.

### Guild exchange

- Turn on **Mail assistant** in **Exchange > Settings**. At the mailbox,
  see which guildmates need items in your bags. Click a name to address
  the letter or an item to attach a stack. Review the letter and send
  it yourself.
- Bag and personal bank tooltips now show guild offers for items you
  need. Choose whether to show only offers for those items. Recipes
  still show requests, with recommendations based on profession rank.

### Find items you don't own

In **Exchange**, type part of a name in your game's language, such as
**Tin** for **Tin Ore**. Requests and offers
now search a larger range of crafting materials, all 1,495 recipe items in
Famulus, guild posts and items seen in your bags and personal bank.
Search results skip items already on that list. A thin line separates
suggestions from your selection. Matching items on your list are highlighted,
and a hint tells you when you've already added all matches.
If an item is missing, try its link or item ID.

## 1.0.0

Who needs the Wool Cloth in your bags? Open **Exchange**, the new guild
notice board in Famulus 1.0. Find a guildmate who needs it, offer your
spare materials or ask for blacksmithing plans you still need to learn.

### Sharing is now on by default

- This applies to new and existing profiles. Guildmates and mutual WoW friends
  using Famulus can receive past and new milestones, selected character stats
  and reactions. Review **Share events** under **Chronicle > Settings**.
- Readiness shares saved plans with those players. Exchange shares saved
  requests and offers with your guild. Each has its own Settings tab.
- Stored off switches stay off. Previous versions omitted settings that
  matched the old default, so an earlier choice to turn sharing off may
  have no saved value. Check your settings after updating.

### Guild exchange

- Browse without posting, or list what you need and what you can offer.
  No quantities required. Drag in items, paste links or pick suggestions
  based on your professions and skill levels.
- Request a whole category of recipes for a profession. While the request
  is active, Famulus shares which recipes you know with your guild. Once
  Famulus confirms you've learned a recipe, it skips it in bag tooltips.
  An individual request always takes priority.
- Search the board or filter for offers that match your requests. A left
  arrow marks what you need and a right arrow marks what you offer.
  Hover over the legend for details.
- Click the Exchange count in the sidebar to see who you can help with
  your offers or items in your bags and bank. Hover over the backpack for
  separate counts. Only you can see your stock.
- Hover over an item in your bags to see up to three guildmates looking
  for it, with online players first and your aliases alongside their names.
  Open Exchange for the full list. Saved posts remain visible offline,
  so you can whisper someone online or send items by mail.

### Readiness in the main menu

- Pick one or more roles for a dungeon run and filter plans by tank,
  healer or damage. Dungeon cards show a panorama and the level range.
- Choosing a zone or dungeon shares your open quests there with guildmates
  and mutual WoW friends using Famulus. The cards show quests you have in common.
- Reloading the interface keeps your plan. Switching characters pauses it.
  Return within 10 minutes to resume it. Older plans without a known
  character end once on upgrade.

### A redesigned window

- Readiness and Exchange have their own sidebar entries, counts and switches.
  If you had disabled Campfire, both sections start switched off.
  The separate online list has been removed.
- Find each section's settings under its gear tab. General settings,
  the installed version and a Discord invite you can copy are at the bottom left.
- Explore all five areas in **Setup**. See who receives your information
  and adjust sharing as you go. Revisit Setup from **About** at any time.
- Open **What's new** in the sidebar to try the sample item tooltips
  and show interest in a dungeon run without sending a message.
- Search highlights matching items on the board. You can undo an alias removal
  and confirm before discarding edits or removing an Exchange post.

- Open Sans is the new default font. Choose Inter under **Settings > Appearance**.
  All five colour schemes have darker backgrounds and clearer secondary text.
- The taller window and the bug report scale down to fit smaller screens.
  Click or drag the scrollbar to navigate long lists.
- Section headers, the sidebar, cards, lists and forms now share a consistent
  layout. Buttons, switches, dialogs and search fields give clearer feedback.

### Performance

- The window reuses more controls and skips unnecessary redraws. Exchange
  reuses unchanged guild records and avoids duplicate inventory checks.

## 0.8.0

Find quests you can do together, catch up on friends’ news and look back on each group
in its own chapter.

### Campfire
- Under Campfire › Readiness, pick a zone or dungeon. See recommended levels and how
  many open quests you have there before you choose.
- Saving a specific destination shares the IDs of your character’s open quests there
  with players who receive your plan. Save an existing plan again to start sharing.
  Choosing any zone or any dungeon keeps that activity’s quest list private.
- A friend’s card lists the quests you have in common. Expand the list to see them all
  or hover over a title to check your objectives and progress.

### Chronicle
- Click the new event count in the sidebar to see what your friends have been up to.
  A sparkle marks new entries, including ones that arrived late.
- Filter the book by event type. Hour markers and simpler cards make it easier to
  follow a session and spot the moments you’re looking for.
- Open Groups to see who joined each run, where you went and how long you played.
  Each chapter includes bosses, deaths and completed dungeons.
- Learning Ghost Wolf now appears in a shaman’s journey.

### Live feed and window
- When several friends react the same way to an event within a minute, their names
  share one live feed card. Offers of help stay separate so you can reply individually.
- The close button now sits beside the tabs, leaving more room for content.

## 0.7.0

Tell your guildmates and WoW friends what you’re up for and see who wants to join. The Campfire
has separate views for people online, current plans and past companions. The chronicle now
holds past groups and keeps the book and its sidebar in sync when you switch characters.

### New: readiness
- Under Campfire › Readiness you say what you are up for right now: a dungeon (any or a chosen
  one), questing, levelling, professions, PvP or company. It runs until you end it, or until you
  have been logged out for more than an hour.
- Guildmates and WoW friends with sharing enabled see it at the campfire and in the live feed,
  and can show interest with one click. You see who would come along, with their class, level and
  zone, and whisper or invite them with a button each.
- The tab Readiness lists only who is up for something right now, and its name shows how many.
- Off at first: switch it on under Settings › Campfire. It needs "Share events".

### Campfire and chronicle
- The area "Fellowship" is now the Campfire, with the tabs Nearby, Readiness and Fellows (before:
  Overview): who is online, who is up for something now, and who you play with.
- Nearby and Readiness show their people as a list or as tiles; two buttons at the list's top
  right switch the view.
- The groups moved into the chronicle, which tells what was: Chronicle › Everyone · My journey ·
  Friends · Groups.
- In My journey, the book, chapter headings and weekly figures follow the selected character.
  The current level and profession bars appear when you select the character you’re playing.
- Your saved data and settings move along by themselves.

### Live feed
- A boss brings a card only at its first kill, no longer on every run of a dungeon. "Bosses"
  under the feed's "Which events" chooses: first kills only, every kill, or instances cleared
  only. The chronicle still keeps every kill.

### What's new
- After an update, the card in the live feed opens a page with each piece of news, its picture
  and its text. About › What's new opens it again.
- Paths through the window in Famulus's texts, such as Settings › Appearance, stand in the accent
  colour.
- Aliases and About no longer keep the room of an empty tab bar.

### Welcome and settings

- Open the chronicle directly or go through setup. The welcome page shows the current state of
  sharing and party chat announcements separately. The sharing step explains who receives your
  milestones, including past ones, and character stats before you choose.
- Declining sharing in setup keeps it off if another step resumes the Chronicle.
- Paused settings show which category paused the feature and display its saved preference.
- The sharing switch is called "Share events". "Follow my friends" explains that it watches
  level-ups from your WoW friends list and appears below "Show events on screen".

### Guild
- A player who joins the guild while others are online is linked at once when they greet the
  guild. Before, they stayed unlinked until someone reloaded.

## 0.6.0

Still a beta. The big news: you can offer a friend help after a death and tell friends nearby
that you are up for a group, each with one click from the live feed. Besides that, the window
can wear the bronze and gold of WoW Forever's own windows, Nearby shows who uses Famulus, Famulus
introduces itself right after installing, and the live feed can keep its cards on screen.

### New: offer help
- When a friend dies, their card in the live feed has a second button beside the reaction, a
  first-aid cross: "Offer help". One click, no typing.
- Your friend sees a card "Offers help" with your name and two answers: invite you into their
  group, or whisper you.
- It is one or the other: you either react to the death or offer help.
- No offer for a death inside a dungeon, raid, battleground or arena; the group is there already.
  An offer is for the moment: it reaches your friend only for a death of the last five minutes.

### New: offer a group
- When Famulus tells you a friend is nearby, the card has a waving hand: "Offer a group". The
  whisper button stands beside it.
- Your friend sees a card "Up for a group" with your name and the same two answers: invite you,
  or whisper you.

Both need "Share with friends" and its reactions switched on, for you and your friend; offering a
group also needs "Nearby". Every button on a card now names itself under the mouse.

### Forever bronze
- A second look for the window: the bronze frame, gold and font of WoW Forever's own windows.
  Choose it under Settings › Appearance › Look or on the welcome page; it switches at once, no
  `/reload`.

### Live feed
- "Keep cards" has three choices: fade out, keep for 30 seconds more, or keep always. You choose
  how many stay, two to eight.
- Kept cards stay on screen when the feed is placed low.

### First start
- The window opens by itself on the welcome page a moment after your first login with Famulus,
  once per account. Before, nothing happened until you typed `/fam`, so sharing often stayed off.
- The welcome page starts with a list of the four areas and a picture of the one you point at,
  and lets you choose the look beside the colour scheme.
- At every login one chat line names the installed version and where to give feedback. "Chat
  feedback" under Settings › General switches it off.

### Nearby
- A new column shows who uses Famulus: the logo lights up for a friend whose Famulus answered,
  and its tooltip names their version. It shows while "Share with friends" is on.
- A friend who only flies over your zone no longer brings a card: someone who arrives is told
  only if they are still there 90 seconds later.
- A Battle.net friend in another mode than yours (PvP or not) no longer shows as in reach.

### Chronicle
- A city, dungeon or raid you already know is no longer told as "for the first time" after lost
  data or a change of the game's language.
- Moonglade and Alterac Mountains no longer count as discovered without a visit.
- The rail's list of friends no longer says who is online; "Online now" in the sidebar does.

## 0.5.0

Still a beta, and a design update: Famulus looks new from corner to corner. On top of that, the
sidebar shows who of your friends and guild is playing right now.

### A new design
- Sharp corners on every window, card, button and switch.
- New fonts: Commissioner for text and the game's own Friz Quadrata for headings, so the window
  feels at home in Azeroth.
- Finer lines, lighter than the grounds they part. Head and sidebar share one ground; only the
  content has an edge.
- A finer grain that lies evenly over the whole window.
- The three areas in the sidebar show icons of the game: grey until chosen, then in colour.
- A calmer chronicle: only a big event's dot glows, the others are plain or muted squares, and the
  line from dot to card is quieter.
- The window opens at 90 % instead of 100 %, so lines stay one pixel wide more often. If you
  never changed its size, it is now a little smaller; Settings › Appearance changes it.

### Online now
- New in the sidebar, below the three areas: who of your friends and guild is playing and where,
  your own zone first; group members are left out. A click opens Fellowship › Nearby. It needs
  "Nearby" switched on and says so while it is off.

## 0.4.0

Still a beta. Your group hears about your challenges and cleared dungeons, bosses count in every
dungeon, the chronicle records milestones from the game's statistics, and Famulus tells you when a
newer version is out. Famulus is now on Wago as well as CurseForge.

### Party chat
- New: "Tell my group in chat". In a party, your completed challenges and cleared dungeons go to
  party chat, and after a dungeon Famulus thanks your group by first name. Everyone in the party
  can read it, with Famulus or without. Never in a raid, a battleground or an arena. It is on from
  the start; the first line tells you where to turn it off (Settings › Chronicle).

### Chronicle
- Bosses in Forever's dungeons count reliably. Famulus hears them from the encounter, from the
  boss's death inside the instance or from looting it, and counts each boss once.
- "Cleared for the first time" only for a true first clear: Famulus reads the server's count of
  the last boss's kills. Before, every dungeon after installing counted as a first.
- Milestones from the game's statistics: an entry when one passes a round mark, such as
  "Deaths: 100", "Done in by Hogger: 1", "Most gold at once: 1,000" or "Hugs given: 100". They are
  shared with friends, and the live feed has a switch for them.
- Events have their own icons: level-ups, money, zones and flight paths, and each dungeon and raid
  its own.

### What is new in game
- When a newer Famulus is out, a card in the live feed says so, and "About" says where to get it.
  Friends and guild members with Famulus tell it (sharing on both sides); it takes two of them
  telling the same version.
- The news card comes even with the live feed switched off, and its button says "View".

## 0.3.0

Still a beta. Your chronicle is easier to read, the live feed shows fewer cards you have already
seen, and every setting now lives on one page.

### What is new in game
- After an update, Famulus tells you what changed. Once per account, a card in the live feed
  points you to "About", which lists each change. Until you have looked, a dot marks the minimap
  button and "About". No window opens at login.

### Chronicle
- With more than one character, pick one from the dropdown in "My journey". Above the book you
  switch between all characters and the one you picked.
- My journey, a single friend's book and a fellow traveller's story now read top to bottom in one
  column. Everyone and Friends keep the zigzag.
- Below the book, a button shows the next 50 events, up to 200. Before, the book stopped at 50.
- Zone cards name the zone ("Discovered Ironforge"). Zones you discover one after another share a
  card.
- Walking into an inn no longer counts as discovering a new zone. Famulus names your zone the way
  the world map does.
- An alias that matches a friend's first name no longer shows the name twice.
- A friend's line in the rail starts with the time, so a long event gets cut off and the time
  stays.

### Live feed
- While you and a friend from your group are in the same zone, their events get no card. You most
  likely saw them happen. Under "Group members" you choose: always, only from other zones (the
  default), or never. The book keeps every entry.
- The live feed's settings sit under headings, with shorter texts.

### Window
- Every setting is on the Settings page, with a tab each for Chronicle, Fellowship and Aliases.
  Each tab starts with the area's main switch. The areas' own pages keep only their views.
- Every action button has a border, so buttons look alike across the window.

### Welcome page
- The sharing step says what goes out: your milestones, including those recorded before, and your
  stats. Below "Later", the page says that the chronicle keeps recording and sharing stays as it
  is.

### Fixes
- Famulus checks learned abilities like riding with Forever's spellbook API.
- Developer mode now catches Famulus's Lua warnings. Before, it missed them.

## 0.2.0

Still a beta. Thanks to everyone who tried 0.1.0 and told me what they saw; much of what follows
comes from that. Famulus now has a Discord server too, linked in the help panel, on the website
and on CurseForge.

### Chronicle
- New moments in your journey: the first time in a dungeon or raid, a boss defeated for the first
  time, a dungeon or raid cleared (including Forever's own dungeons), a new mount and a new PvP
  rank.
- A death in a party or raid names who was with you, and who fell too.
- When someone starts using Famulus, their friends and guild members with Famulus are told once,
  and can welcome them with a reaction. You can switch this off under "New on Famulus".
- A friend's old history no longer shows up as just happened when you first share with them, and
  a friend's level-up is written once instead of twice.

### Sharing
- Entries lost during a boss fight or a `/reload` are asked for again instead of missing for good.
- What friends pass on arrives oldest first and in full, not only the newest twenty.
- Nobody on your ignore list is heard, and a single sender can no longer flood you with entries.
- Old saved links and stats of people you no longer hear from are cleaned up, so the saved data
  stops growing.

### Fellowship
- The cards under "Nearby" have a whisper button: one click to write to the friend in your zone,
  or a menu when several are there.

### Fixes
- Names with letters beyond A–Z (like "Émile") match however you type them.
- The search and the window react faster, dropdowns stay open while the page updates, and a few
  drawing glitches in the chronicle's book are gone.
- The reaction bar opens on a hold only while the mouse is still on the button.

## 0.1.0

The first beta, and the first version of Famulus you can find in the CurseForge app. If you are
new: welcome! Below is what Famulus does today, then what changed since the last alpha. Famulus
also has a website now, famulus.camp, with screenshots, demos to try in the browser and answers
to common questions. Things will still move, and sharing gets better with everyone who tells me
what they see: type `/fam report` and paste the text into a comment on CurseForge or an issue on
GitHub.

### What Famulus does
- **Chronicle:** your journey as a picture book, one chapter per play session: levels, deaths,
  bosses, challenges, new zones, professions, abilities like riding and special items. Share it
  with friends and guild members who use Famulus too, react to their moments, and see their news
  as cards on screen.
- **Fellow travellers:** everyone you grouped with, when and where you met, the bosses you beat
  together and how close you are. "Nearby" shows who of your friends and guild is in your zone
  right now.
- **Aliases:** your own names for other players, in chat, tooltips and the online notices.
- **Welcome page:** set up the main features step by step, each with an example of what it does,
  or all at once with one click. Your own journey is recorded from the start and stays with you;
  nothing that sends anything to others runs before you choose it.
- English, German, French, Spanish and Italian.

### New since 0.1.0-alpha.6

#### Chronicle
- Your own journey is recorded from the start; it is the heart of Famulus and stays with you. You
  can switch it off under Chronicle > Settings.
- The abilities class quests teach now go into the chronicle and reach your friends, like riding:
  stances, forms, pets, totems, Poisons and the class mounts.
- A card names the person and the time in the strip at its top, and the place at its foot.
- Reacting to a friend's event works through the button at the foot of their card, the same as on
  the live feed; a click on the card itself no longer reacts.
- New reaction icons from Phosphor Icons that read better at their small size: a sad face, a party
  popper, a fist and clapping hands.
- More reactions to choose from: hold the button or right-click it, and a bar offers the ones that
  suit the event. A click still gives the usual one. A death gets comfort or courage (a heart, a
  fist), never cheering or applause; bosses and special moments can also get a flame. Your
  own cards show the two reactions given most, and the tooltip who gave which.
- Live feed cards tell whose event it is, what happened and where in three rows, so long events
  are no longer cut off.
- Only the newest live feed card is large; the two before it move down as slim rows.
  When many come at once, each gets its moment on top while the rest wait in a stack behind it,
  with their number.
- When several friends beat the same boss, fall in the same zone or complete the same challenge
  within a few seconds, they share one card with their names.
- New under "Show events on screen": "Keep the last three" lets the cards stay as rows instead of
  fading out.
- `/fam feed test` shows a burst of sample cards, so you can see the stack and the rows. Nothing is
  stored or sent.
- Guild members with Famulus are no longer taken for strangers when the game briefly reports an
  empty guild roster.

#### Fellowship
- The fellow travellers are now called the fellowship.
- Whisper someone right from the overview, a list row or their card. The card's buttons are now
  icons in one row.
- Nearby: Battle.net friends in another mode (Normal, PvP, RP, RP-PvP) or of the other faction
  can't play with you, so they no longer get a card or appear under "Here in …". They stand last
  under "Out of reach", with the mode and the faction as the reason. A Battle.net friend's
  whisper goes by Battle.net, so it reaches them in any mode.
- Classes and factions are named in their colours, softened so they don't outshine the rest.

#### Window
- The chronicle, the fellowship and the aliases are cards in the sidebar, each with its count.
- The welcome page tells what Famulus does in the words of the website and walks you through the
  main features one at a time: what each does, an example, the one option worth deciding now,
  switch on or skip. "Switch everything on" still does it in one click.
- The settings of the chronicle, the fellowship and the aliases are a gear at the right end
  of their tabs.
- `/fam report` or "About" > "Copy bug report" shows a text to copy with Ctrl+C and paste into a
  report. It holds no names.
- The window needs noticeably less memory once it has been opened.

#### Aliases
- Aliases in the [Guildy](https://www.curseforge.com/wow/addons/guildy) addon now work with the regular
  Guildy, version 1.18.0 or newer. Before, they needed a special build of Guildy.

## 0.1.0-alpha.6

### Welcome
- The first time you open the window, a welcome page shows what Famulus does. One button switches
  on recording your journey, following and sharing with your friends, remembering your fellow
  travellers and "Who is nearby"; "What exactly?" lists them and what goes to friends and guild.
  "Choose myself" opens the chronicle's settings, "Later" just closes the page. If you already use
  any of these, you won't see it; "About" > "Welcome" shows it again.

### Chronicle
- React to a friend's event right from the live feed: a button on their card gives the reaction
  and closes the card a second later. Take a reaction back in the chronicle.
- The live feed's cards show a line along their foot that runs out while they stay.
- An empty chronicle that is already recording says so instead of asking you to switch it on.

### Fellow travellers
- "Who is nearby" (off by default): a card when you arrive where friends or guild members are, or
  when one of them arrives in your zone or comes online there. None in instances or in flight, and
  in cities and inns only if you want. A new tab "Nearby" shows who is here, who is of a similar
  level and everyone else online, with level, zone, bond and a button to whisper. It reads your
  friends list, Battle.net friends and guild roster; nothing is sent, and the others need no
  Famulus.

### Window
- Famulus now speaks French, Spanish and Italian, next to English and German. Spanish also on
  Mexican Spanish clients.
- Settings has a new tab "Language & time" with the language, the time format (24-hour or 12-hour
  clock with AM and PM) and the date format (the language's order or one of four fixed orders).
  Resetting "General" no longer resets the language.
- Every entry of the settings shows a live picture of what it does, in your colour scheme and
  language.
- English no longer says "1 bosses" or "with 1 others".

## 0.1.0-alpha.5

### Chronicle
- React to your friends' events: a click on a friend's card in the chronicle celebrates a level-up
  or a boss with them, applauds a profession or mourns a death; a second click takes it back. Your
  own cards show who reacted. A reaction reaches your friend at once while you are both online,
  otherwise as soon as you are; your friends need this version to see it. It can be switched off
  under "Share with friends" > "Reactions".
- On a friend's profession card, the recipe book now opens from a click on the picture.
- The live feed also shows when a friend reacts to one of your events, with its own switch.
- The live feed plays a soft double click with each card, once when several come together, at the
  game's sound effects volume. "Play a sound" under "Show events on screen" switches it off.

### Aliases
- Aliases now also appear in the notices that someone came online or went offline. Clicking the
  name still whispers the character. Not in a whisper window of its own, nor in the notices for
  Battle.net friends.

### Window
- Settings are a list of entries with icons on the left and the chosen entry in full on the right:
  its switch, its default, its whole description and its options. The live feed's kinds of events
  are chips you switch on and off.
- Lines and borders are a little darker than the ground they run over and no longer look too
  bright.

## 0.1.0-alpha.4

### Chronicle
- Developer mode (`/fam dev`) now also records every step of sharing: what was sent to and
  received from friends and the guild, and why a message was ignored. This is to find out why a
  friend who switches sharing on sometimes only appears after a `/reload`. People appear as short
  tags, never by name; switching developer mode off deletes the record.

## 0.1.0-alpha.3

### Chronicle
- Every event has a weight: boss kills and level-ups get a large card, deaths and new zones a
  small one. Each card shows whose event it is at the top and time and place at the bottom.
- Your friends' stats now update right after their deaths and level-ups, not only when you log in.
- Sharing keeps to the game's limit for addon messages, so nothing gets lost when many friends or
  guild members with Famulus are online. Your own entries always reach them in order.
- Guild members are linked again after a `/reload`.
- When the chronicle is full, your friends' news makes room before your own journey does.

### Fellow travellers
- A new tab, Groups: when you played together and with whom, the zones and bosses of each group,
  and who you play with most often. It starts with this version.
- "Your story" is told by sessions of play, like the chronicle, with the zone on each card.

### Window
- Text no longer stays blank until a `/reload` while the window's font is still loading.

## 0.1.0-alpha.2

### Chronicle
- A chapter is now a session of play instead of a day: a pause of two hours begins the next one.
  It is named after the part of the day it began in ("This evening", "Last night"), older ones
  after the weekday ("Sunday night"), and shows from when to when.
- Below a chapter's heading, your route through the zones in the order you visited them.
- Friends show their class icon instead of their initial once their class is known, from their
  stats, your friends list or your guild roster.
- Behind an alias the character name stands in brackets, "Dad (Borin Ironbeard)". A new switch
  under Chronicle > Settings shows the alias alone.

### Fellow travellers
- Optionally only friends (Battle.net friends too) and guild members, like the chronicle.
- Tidy up removes everyone from the list who is neither on your friends list nor in your guild.
  It names them first, asks before it removes, and waits while your friends list or guild roster
  is still loading or Battle.net is not connected.

### Window
- The aliases come last, after the chronicle and the fellow travellers; the window now opens on
  the chronicle.
- `/fam chronicle demo` and `/fam fellows demo` write their sample data in the addon's language.

## 0.1.0-alpha.1

The first public alpha. Famulus is young: much of it has only been tested against a mock of the game
client so far, so expect rough edges, and please tell us on CurseForge what you run into.

### Aliases
- Give other players names of your own that only you see: in chat (optionally as "Alias (Name)"),
  in the player tooltip and in the Guildy addon.
- Set them from the right-click menu of players and Battle.net friends, or in the window.
- One alias for a Battle.net friend covers all of their characters.

### Chronicle
- Records your journey as a picture book: levels, deaths, bosses, challenges, newly discovered
  zones, professions, abilities and special items.
- Shares it with friends and guild members who use Famulus, even through mutual companions while
  someone is offline.
- Shows your companions' news live as a card on screen.
- A side column shows your week in numbers, your professions and your companions.

### Fellow travellers
- Remembers who you grouped with: when, where, how often, for how long, and which bosses you beat
  together. This stays on your computer and is never sent anywhere.

### Window
- `/fam` opens it: search across everything, five colour themes, English and German.

Anything that listens to the game or sends messages to other players starts switched off.
