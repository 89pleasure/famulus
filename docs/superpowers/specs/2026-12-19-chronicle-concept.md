# Chronicle redesign

The owner approved all 20 points and completed the checkpoint review.

**Phase 0 review (2026-12-19).** The owner approved the
[Famulus design system 1.0](../../design-system.md) after reviewing the
interactive prototype. The book opens inside Famulus. The sidebar folds
to icons and restores its previous width on exit. Today opens the active
character's day in one click. The chapter timeline sits below the book.
Keep the single page, spread and continuous views, the skippable reveal
and the approved illustrations. These are design decisions for point 17.
Point 20 still governs delivery. Addon implementation and client acceptance
of this redesign are pending.

## Agreed direction

**Guiding principle for all design decisions — light roleplay.** The chronicle
tells each character's story from within Azeroth. Use the places, companions
and deeds recorded during play to create atmosphere in the writing, artwork
and presentation of the book. Leave the character's personality, backstory,
feelings and motives to the player. For example, a farewell can recall the
adventures a character shared with a guild without assuming they regret leaving.

- Each player reads a personal adventure book. Their own journey, friends and
  shared guild experiences belong in the same book. Adventures shape its
  chapters. Calendar weeks organise the daily records.
- Famulus creates guild moments automatically. Members who missed an event,
  including those who were offline, should be able to catch up. The underlying
  event is shared. The telling reflects each reader's participation.
- Joining a guild brings a look back at its history. Leaving preserves the
  memories from that membership.
- Keep the illustration style and tell short stories using localised phrases.
  Keep the live feed and reactions as features in their own right.
- Redesign the chronicle from the ground up. Plan for richer loot records now
  and implement that part later. Existing history and code remain in place
  during the design discussion.

## Delivery priorities

The owner agreed to three categories and a checkpoint after point 05.
The initial assignments below are a working plan. They preserve the agreed
design while separating the first usable book from later work. Classify
each new decision as it is made. For a decision spanning several stages,
identify the smallest useful part and record the rest separately.

- **Core** — needed for the first complete, readable version of the book.
- **Extension** — agreed work that can build on a functioning book.
- **Vision** — longer-term possibilities or capabilities awaiting evidence
  from the client, content research or a rights review.

The category describes delivery order. Narrative weight describes an event's
importance in a particular story. A rare milestone can carry exceptional
weight even if its celebration ships later.

### Core

| Decisions | First usable version |
|---|---|
| Direction, 01.1–01.2, 04.3.3 | Separate character books accessible across the account. In-world narration respects each character's perspective. Keep personal aliases out of the story and available in records and tooltips. |
| 02.1–02.4 | Seven daily pages per calendar week, concise summaries, expandable timestamped events, links from a chapter to its days and a compact day overview. |
| 03.1–03.3 | Midnight boundaries, continuity across midnight, the 30-minute character break and adventures grouped around companions with activities still identifiable. |
| 03.4.1–03.4.3, 03.5.2 | Chapters close on sufficient material and a natural ending. Use localised prose, the established illustration style, a discreet book announcement, an unread indicator and a short skippable reveal into a title page. The first opening fixes the story. |
| 04.1–04.3.2, 04.5, 04.8.2–04.8.3 | Remember first visits, clears and encounters. Group repeat runs, keep unfinished adventures and deaths, discard empty repeat visits. Name companions by familiarity and context. Connect scenes where supported, allow separate passages and occasional gentle humour. |
| 04.4, 04.6–04.7 | Preserve identifiable boss victories, participants, time and progress across visits. Cover raid evenings including setbacks. Group first wins and routine runs. Use narrative weights without automatic chapter triggers. |
| 04.8.1 | Keep live updates and reactions. Use quiet, adjustable defaults, suppress bursts and avoid duplicate reports of the same experience. |
| 05.1–05.3 | Distinguish first contact from first shared adventure. Keep evidence for lasting bonds and recent activity separately. Track reliable time, days, joint achievements and participation. Keep most milestones quiet. |

### Extensions

| Decisions | Later additions |
|---|---|
| Direction, 01.2, 03.5, 04.8.1 | Synchronised guild moments with individual perspectives, shared reactions, joining and leaving a guild, introductory history, the seven-day return recap and late news in a subsequent chapter. Investigate synchronisation at the checkpoint. |
| 03.4, 04.4, 04.6–04.7 | Broader illustration and phrase libraries, multi-chapter callbacks, continuing raid stories and recognition of recurring groups and traditions. |
| 05.2–05.3.3 | Refine relationship measures, apply the agreed milestone and anniversary thresholds, remember former companions and add rare private notices and celebrations. |
| 05.4 | Recognise reunions in context, vary callbacks and offer discreet return notices with two actions. Reserve celebrations for exceptional reunions. |
| Direction, 09 | Extend loot recording after the book works. Preserve a place for finds in the adventure that produced them. |

### Vision

| Decisions | Evidence or exploration needed |
|---|---|
| 03.2, 04.5, 04.7.2, 05.3.1 | Verify reliable character absence, exact failed-attempt attribution, full raid attendance and overlapping area and instance time. Preserve confirmed facts when finer detail is unavailable. |
| 05.3.2 E | Directed emotes, trades, gifts, assistance, personal rituals and unusual coincidences. Establish what can be observed before writing anecdotes. |
| 04.4.1, 15, 17 | Extensive region and boss lore, including a rights review, and more elaborate illustrations and animation beyond the core reveal. |
| Future idea | Optional AI storytelling and spoken narration. |

Preserve the evidence for later callbacks from the outset wherever feasible.
Keep an encounter's original participants and date distinct from the current
roster. Plan for separate character and guild records, stable references,
late reports and existing history before replacing any storage. The existing
live feed and reactions must continue to work throughout the transition.

### Checkpoint after point 05, before point 06

See the review following point 05. No replacement implementation is part
of the checkpoint.

1. **Technical feasibility.** Compare required facts with existing records,
   the Forever client and the sharing protocol. Identify confirmed observations,
   mock-only evidence, gaps and honest fallbacks. Cover timing and disconnects,
   raid membership, attempts, social events, storage limits and migration.
   Examine duplicate guild reports, offline catch-up, late arrivals and the
   notification burden at roughly 12 concurrent guild members and at larger
   scales. Record which potential blockers affect the core.
2. **Editorial trial.** Use a local, read-only, anonymised sample of actual
   chronicle history. Keep pseudonyms consistent, omit identifiers and private
   data, and keep raw records out of the repository. Prepare one complete
   German chapter with a title, an illustrated scene concept, linked daily
   records and an explanation of the stopping point. Use only observed facts.
   Mark missing evidence separately and flag any editorial decisions that
   the proposed rules cannot yet reproduce.
3. **Review together.** Judge readability, atmosphere, repetition, pacing,
   factual fidelity and whether the companions feel recognisable without
   turning the chapter into statistics. Revisit priorities and unresolved
   technical assumptions before beginning point 06.

## Agreed agenda for the 20 decisions

### Foundations and identity

01. **The personal journey** — Who owns the book? Cover characters, alts and
    simultaneous memberships in different guilds.
02. **What deserves a memory** — Choose between a story, a weekly mention,
    supporting detail and a live notification.
03. **Time** — Define sessions, adventures, weeks and chapter boundaries.

### Events and content

04. **Dungeons and raids** — First visits, clears, repeated runs, bosses,
    setbacks and changing parties.
05. **Friendships and time together** — First meetings, reunions, shared hours,
    regular groups and the relationship with Campfire.
06. **Personal progress** — Levels, mounts, abilities, professions and PvP.
07. **Exploration and adventure** — Zones, continents, journeys, challenges
    and exceptional encounters in the open world.
08. **Deaths and setbacks** — Repeated attempts, context and humour.
09. **Loot and special finds** — When a find belongs in a story and when it
    merits a page of its own.

### Guild life

10. **Guild moments** — Participation, group composition, outstanding personal
    achievements and guild size.
11. **Guild history** — Progress, firsts, anniversaries, arrivals and returns.
12. **Joining, leaving and changing guilds** — Introductory recap, former
    memberships, rejoining and time without a guild.
13. **Shared memories** — Common facts, individual perspectives, visibility,
    privacy, incomplete information and catching up.

### Storytelling

14. **Grouping events** — Connect related facts and decide when stories
    merge, separate or refer to one another.
15. **Narrative style** — Voice, perspective, length, titles, variety,
    humour, callbacks and uncertainty.
    Collect reusable background notes on regions, landmarks, dungeons and
    bosses, including relevant history and links between them. Keep world
    knowledge separate from witnessed events. A boss's history can set
    the scene without implying the character accepted a related quest.
    Plan a writing guide for each region covering landscape, atmosphere and
    natural localised phrasing. Use these details to evoke a place without
    assigning feelings to the character. Explore how to vary passages across
    chapters and characters, even when they visit the same places.
16. **Chapter narrative** — Structure, highlights, quiet periods, absences and
    late reports.

### Experience and interaction

17. **Book design and navigation** — Opening view, chapters, timeline,
    contents, search, filters, illustrations, details and years of history.
    Expand the illustration library in the established style. Plan coverage
    for different regions and experiences, scene selection and ways to avoid
    repeating artwork across chapters and characters.
    Review an interactive prototype before building the interface.
18. **Live feed and reactions** — Eligibility, lifetime, audience and how
    reactions carry over into memories.
19. **Settings and control** — Recording, sharing, notifications, hiding,
    deletion, privacy and defaults.

### Technical delivery

20. **Architecture and implementation** — Storage, retention, synchronisation,
    performance, localisation, migration, Forever client limits, testing and
    delivery order. Raise constraints earlier when they affect a decision.

## Decision record

### 01. The personal journey

#### 01.1 Book ownership — agreed

Each character has a separate book with their own story and individual chapters.
The chronicle opens on the active character's book. The player can switch to
any other character's book on the same account without logging out.

#### 01.2 Shared guild moments across characters — agreed

Each character has an independent perspective. Characters in the same guild
share the facts of a guild moment. A participant's book tells the story as
their own adventure and can add their personal milestones and loot. A guildmate
who was absent reads about the companions who took part. This holds even when
both characters belong to the same account. Account ownership never enters
the narrative. Personal details stay in the participating character's book.

### 02. What deserves a memory

#### 02.1 Chapters and daily memories — agreed

The character's daily accounts take shape as they play. A completed chapter
tells a continuous story across the days it covers. Daily accounts remain
available beneath it. Selecting
a memory in the chapter opens the corresponding day in detail. Readers can
revisit that day without paging through every day in the book.

#### 02.2 Choosing what goes into the chapter — agreed

The chapter focuses on the highlights and can leave quieter days out
of the narrative. A compact day overview at the end of the chapter opens
every recorded day, including those with no link in the story.

#### 02.3 Daily records and the chapter narrative — clarified

Every week has seven daily pages, Monday through Sunday. No minimum playtime,
event count or significance is required. A day without records keeps its
place in the week. The current day's illustrated page is readable as the day
unfolds. It records ordinary progress too, including individual level gains
and discoveries. Short entries can be presented as bullets in full sentences.

The chapter draws on the daily records and selects
the highlights without replacing the pages. A separate compact overview beside
the daily entries is a layout idea to explore under point 17.

#### 02.4 Expandable daily entries — agreed

The daily page groups related events into short summaries in full sentences.
Details start collapsed. Expanding one summary reveals its individual events
in chronological order, each with its own time. Readers can collapse the
details again without leaving the day.

### 03. Time

#### 03.1 Day and week boundaries — agreed

Calendar days begin at midnight. A continuous adventure belongs to the day
it began, even when it ends after midnight. Keep the actual event times in
its details. A separate activity started after midnight belongs to the new day,
even if the player has stayed online.

The same rule applies across the Sunday-to-Monday boundary. A Sunday dungeon
completed on Monday belongs in Sunday's daily record, exactly once. New Monday
activities belong to Monday. Both days can contribute to the same chapter.

#### 03.2 Play sessions — 30-minute rule

A character starts a new session on returning after at least 30 consecutive
minutes away from that character. Shorter absences keep the session together.
Time spent on another character counts as time away from the first one.
Remaining logged in, including quiet play, roleplay and AFK time, does not
break a session. A gap between chronicle events cannot establish absence.
Preserve this distinction for older records with incomplete session data.

The threshold describes the character's session. A party can disband or a
new adventure can begin within the same session.

#### 03.3 Shared adventures — agreed

The companions who share the journey are at the centre of its story.
One shared adventure can include several activities and changes in the party.
Keep each activity identifiable within the daily account. Repeated visits
to the same dungeon can share a summary with each run available in the
expanded details. Distinguish companions who stayed throughout from those
who joined or left along the way.

#### 03.4.1 Experience-based chapters — agreed

Close a chapter when the character has gathered enough meaningful material
and the story reaches a natural stopping point. This replaces the Monday
reveal. Neither a calendar boundary nor the amount of material alone closes
a chapter. Follow the minimum interval in point 14 even when a major event
provides an early ending. A chapter can span weeks. Keep the timing a surprise.

Completion and the reveal are separate. A completed chapter can be opened
during the current session without logging in again. The exact criteria for
enough material and a natural ending remain to be defined and tested.

#### 03.4.2 Announcing a new chapter — agreed

At a quiet moment, show a brief announcement with a small animated book,
an illustration and an optional sound. Keep it separate from the live feed.
Leave the chapter title and story artwork for the first opening. The player
chooses when to open the book. The announcement fades without blocking play.
A subtle indicator on the Famulus widget remains until the chapter is opened.

#### 03.4.3 Opening a chapter for the first time — agreed

On the first opening, a short book-opening animation leads into a spacious
illustrated title page. Reveal the chapter number, individual title and date
range there. The player chooses when to start reading. Keep the introduction
skippable and allow direct reading on later visits.

#### 03.5.1 Returning to the adventure — agreed

When a character returns after at least seven full days away, offer a one-time
illustrated recap only if there are meaningful guild events to tell. Offer it
once per break and keep the character's current chapter open for their return.
The recap does not create a separate chapter.

Use in-world language throughout the recap. Avoid words such as “absence”
and references to being offline. A heading such as “While your weapons rested”
can set the tone. Allow alternatives suitable for different characters without
inventing a reason for their time away.

#### 03.5.2 Late guild moments — agreed

The first opening fixes the chapter's narrative. Until then, a late guild
moment can still be woven into the story. After that, tell it in the next
chapter as news reaching the character from afar. Keep the original event
date in the details so readers can distinguish when it happened from when
they heard about it. Later reactions do not change the narrative.

### 04. Dungeons and raids

#### 04.1 First visits and first clears — agreed

For each character and instance, the first visit and the first successful
clear are distinct personal milestones, even when both occur on the same
run. Connect them in one story whenever possible. A first visit remains a
milestone even if the character never clears the instance. If the character
has already opened the chapter about that visit, the later story can refer
back to it while leaving the earlier text intact.

#### 04.2 Repeat runs — agreed

The selection rule applies only to repeat visits. A character's first visit
and first clear retain their milestone status even on an easy run with
strangers. A first clear on a return visit still falls under 04.1.

Group repeated runs on the daily page and keep each run available in the
details as agreed in 03.3. In the chapter, give particular weight to shared
time with friends, new combinations of companions, reunions and memorable
series of runs. A familiar run can matter even without a rare drop or a new
achievement. Where the records support it, recall earlier visits, how long
ago they happened and who was there.

#### 04.3 Friends, guildmates and other companions

##### 04.3.1 Remember every encounter — agreed

Remember every identifiable participant in a shared adventure, including
strangers who joined only once. Preserve the encounter and its context even
when the chapter omits the name. Where available, retain the character's
identity, name and class, when and where the group met and what they did.

For example, one chapter might mention only “a priest”. Six chapters later,
when the same character joins the group again, the story can name the priest
and recall the first recorded adventure together. Only make that connection
when the identity is reliable. Leave the earlier chapter as first read.

##### 04.3.2 Naming companions in the narrative — agreed

Let familiarity and the significance of the shared experience guide how
the narrator introduces someone. A passing acquaintance may first appear
by class or description. Later encounters can introduce their name and
recall the earlier meeting. A remarkable first adventure can warrant naming
a companion immediately. There is no fixed number of encounters to qualify.
Keep all available participant names in the daily details regardless of
how the story refers to them.

##### 04.3.3 Character names and personal aliases — agreed

Use character names exclusively in chapter titles and narrative prose.
Personal aliases may appear alongside character names in daily records,
expanded details and tooltips. Resolve aliases locally for the reader.
Changing or removing an alias leaves the story untouched. No additional
setting is needed.

#### 04.4 Individual bosses and special encounters

##### 04.4.1 First victories and narrative significance — agreed

Remember each character's first known victory over every identifiable boss,
including intermediate bosses. Retain the time and known companions for
later callbacks. Keep individual kills in the run details. Let the context
of the adventure determine which encounters to feature in a chapter.

Under point 15, explore individual descriptions for selected bosses. Related
quests and established lore are potential sources for setting and character
details. Review usage rights before incorporating material. This question
remains open.

#### 04.5 Deaths, failed attempts and unfinished runs

##### 04.5.1 Personal deaths and group defeats — agreed

Record every death of the character and keep each timestamp in the daily
details. The daily summary may group repeated deaths and state the facts
plainly. Mention setbacks in a chapter only when they matter to the story.
Use language that fits the character's world. A personal death alone cannot
establish that the whole party fell or that a particular boss defeated them.

##### 04.5.2 Unfinished runs — agreed

Keep unfinished runs in the daily records and make them available for later
callbacks. Skip a visit only when the character enters an already familiar
instance and leaves immediately without any other activity. A first visit
still counts as a milestone. Describe the progress that was observed. A
missing clear alone does not establish defeat or explain why the party left.

##### 04.5.3 Humour and the tone of setbacks — agreed

The narrator tells the story with warmth and an occasional wry observation.
Let gentle humour arise from recorded situations and keep it in the world
of Azeroth. Never blame or ridicule another player. Avoid repeating jokes
and let a chapter pass without one when the story calls for it.

#### 04.6 Progress across several evenings — agreed

Connect the character's own progress across visits with the history shared
with returning companions. Attribute each experience only to those present
at the time. A change of party does not break the character's story.
There is no age limit for callbacks. A return after months or years can be
especially meaningful. Under point 20, plan how to preserve the facts needed
for these links beyond the lifetime of the detailed event log.

#### 04.7 Raids

##### 04.7.1 A continuing raid story — agreed

A raid can form a continuing story across multiple chapters. Weave the
character's progress together with the experiences of the people who shared
it. A chapter can end while the raid story continues. Later chapters can
recall earlier evenings and the companions present at each milestone.
Routine visits can provide context without each needing its own passage.

##### 04.7.2 Familiar companions in large groups — agreed

Keep all identifiable raid participants in the daily details, including
first-time acquaintances. In the narrative, name only companions who matter
to this part of the story. Consider shared history, reunions and participation
in earlier milestones. The people highlighted can change from one encounter
to the next. Check which participant details the client reliably provides
under point 20.

##### 04.7.3 First boss victories and progression nights — agreed

Record narrative weights before evaluating which experiences carry a chapter.
Use these initial priorities for raids and revisit them with sample histories
under points 14 and 16. They guide editorial choices without fixed scores.

| Experience | Initial narrative weight |
|---|---|
| Routine repeat victory | Low, supporting detail |
| First encounter or shared progression night without a win | Medium |
| First personal boss victory or several first wins told together | High |
| First win after several unsuccessful evenings or first end-boss victory | Very high |
| First full raid clear | Exceptional |

Assess a character's first victory independently of the guild's progress.
Shared attempts can be worth telling even if a win never follows. When it
does, recall the earlier evenings where supported by the records. A major
victory can supply the last material a chapter needs and provide a natural
ending. No victory automatically creates a chapter. When several descriptions
apply to the same victory, evaluate the experience as a whole.

##### 04.7.4 Recurring raids and farm nights — agreed

Keep routine runs in the daily records. Several visits can share a short
passage in a chapter. Look across visits for recurring groups, shared
traditions, reunions and changes in who takes part. Give these patterns
room in the story when they first become meaningful or develop further.
Repetition alone should neither keep increasing a run's narrative weight
nor trigger the same observation every week.

#### 04.8 Daily records, chapter stories and the live feed

##### 04.8.1 Live feed and group reactions — agreed

Use balanced, configurable defaults. Highlight first visits, notable wins,
completions and selected shared experiences. Reduce or combine repeats.
Combine reports of the same group achievement into one live event with
reactions shared by the participating Famulus users. Keep personal milestones
and their reactions individual. Feed visibility is independent of the daily
record and the event's narrative weight.

Revisit notification volume under point 18. The owner's guild already finds
some events intrusive at peak times with around 12 members online. Evaluate
the default experience at that scale and in larger guilds, including bursts
of distinct events as well as duplicate reports.

##### 04.8.2 The daily run summary — agreed

Show a short summary of the adventure with exceptional moments visible
directly beneath it. A level gained or a special item received during a run
belongs to that adventure. Do not repeat it as a separate entry on the same
daily page. Keep the full sequence and timestamps available on expansion.

##### 04.8.3 Adventures in the chapter narrative — agreed

Build thematic sections and weave them together when the records support
a natural connection through a companion, place or milestone. Tell each
event in detail once. A brief reference can connect it to another section.
Leave unrelated experiences in separate sections. Preserve the actual order
of events and avoid inferring motives or causes from proximity alone.

### 05. Friendships and time together

#### 05.1 The first encounter and the first shared adventure — agreed

Remember the first recorded group contact separately from the first
meaningful adventure together. Both can occur during the same outing.
A brief first contact has little narrative weight on its own. It may become
worth recalling months later as the characters spend more time together.
Describe only what the record supports about that first meeting.

#### 05.2 How an acquaintance develops — agreed

Keep two distinct perspectives on each pair of characters. Once earned,
their lasting bond never decays. Recent activity together can rise and fall
without changing that history. A long break does not turn a familiar
companion into a stranger.

Base both on recorded evidence. Preserve enough detail about shared time,
distinct days, adventures and milestones to support specific statements and
later callbacks. Distinguish recorded group membership from confirmed shared
activities. Treat missing observations as unknown. Do not infer feelings,
intentions or a falling-out from a gap in the records. Define the measures,
time windows and storage requirements in the relevant design steps.

#### 05.3 Shared playtime and personal milestones

##### 05.3.1 Measuring shared time — agreed

Where the client allows reliable observation, track time online in the same
group, time grouped in the same zone and time together in the same instance
separately. These intervals can overlap. Never add them together as total
shared time. Keep confirmed joint activities as a separate source of evidence.
Quiet time together counts even without combat or recorded progress.

Under point 20, investigate additional observable interactions between
characters, including directed emotes such as blowing a kiss or thanking
someone, completed trades and other social events. Check whether the client
reliably identifies the participants and the action. These are candidates
for future use. Their availability and weight are undecided.

##### 05.3.2 Shared milestones — categories agreed

Consider all five categories for each pair of characters. Give them different
narrative weights. Reaching a threshold and deciding how much space it
deserves in a chapter are separate decisions.

1. Time spent together.
2. Distinct days spent together.
3. Anniversaries of the first recorded encounter.
4. Shared adventures and achievements.
5. Personal interactions and anecdotes, where reliably observable.

Decide thresholds and weights one category at a time. Some milestones may
depend on a specific event or context rather than a count.

###### A. Shared hours — thresholds and weights agreed

Count time when both characters are online in the same group. Use time in
the same zone or instance and shared experiences to give the milestone
context without adding overlapping time twice.

| Cumulative shared hours | Narrative weight |
|---|---|
| 1, 5 | Low |
| 10, 25 | Medium |
| 50 | High |
| 100, 250 | Very high |
| 500, 1,000 and every additional 500 | Exceptional |

Record each threshold once per character pair with the time it was reached.
Breaks never reset progress. If the pair crosses several thresholds in one
chapter, tell the story around the highest one. Early thresholds are supporting
detail. Keep progress towards future milestones out of the interface.

###### B. Distinct days together — agreed

Count a day when both characters were online together in the same group,
even briefly. There is no minimum playtime. An invitation alone does not
establish shared group membership. Count each pair at most once per day.
Days need not be consecutive. Apply the day boundary from 03.1 to adventures
spanning midnight. Duration and confirmed activities inform narrative weight.
Group membership alone cannot establish what the characters did.

| Distinct days together | Narrative weight |
|---|---|
| 3, 5 | Low |
| 10, 25 | Medium |
| 50 | High |
| 100, 250 | Very high |
| 365, 500, 1,000 and every additional 500 | Exceptional |

###### C. Anniversaries — agreed

Measure calendar anniversaries from the first recorded encounter, separately
from cumulative days together. Either the shared-day threshold or the
shared-hour threshold qualifies the pair for that anniversary.

| Time since first encounter | Shared days | Shared hours | Narrative weight |
|---|---:|---:|---|
| 1 month | 5 | 10 | Low |
| 3 months | 10 | 25 | Medium |
| 6 months | 15 | 50 | High |
| 1 year and each year thereafter | 25 | 100 | Exceptional |

Once the annual threshold has been met, it remains met. Include former
companions even after a long break. Recall what the characters shared without
guessing why their paths have not crossed recently.

###### D. Shared adventures and achievements — agreed

Track all four areas for each character pair.

1. Shared firsts include the first outing, dungeon visit and clear, raid,
   raid boss victory, raid clear, outing after joining a guild and victory
   over an especially challenging foe. A pair's first is independent of
   each character's personal first.
2. Count each successful dungeon run together, including repeats. Also keep
   a separate count of distinct dungeons cleared together.
3. Count shared raid evenings even without a victory. Retain the distinct
   raids visited, first joint boss victories, clears and progression nights.
4. Remember who was present for personal milestones where reliably observed.
   Examples include level landmarks, reaching the level cap together, rare
   finds, joining a guild together and companions present across several
   stages of a character's journey.

| Narrative weight | Shared dungeon clears | Shared raid evenings |
|---|---|---|
| Low | 5 | — |
| Medium | 10, 25 | 5 |
| High | 1, 50 | 1, 10 |
| Very high | 100 | 25 |
| Exceptional | 250, 500, then every 500 | 50, 100, then every 100 |

**Editorial rule for all chapters.** Reserve explicit milestone mentions for
rare occasions that matter to the story. Even a high weight does not guarantee
a mention. A chapter can contain no milestones at all. Let the records inform
the choice of scenes and callbacks without routinely reciting counts. Apply
this rule across categories and companions when composing the whole chapter.

###### E. Personal interactions and anecdotes — agreed

Consider five kinds of material where the client provides reliable evidence.

1. Emotes and social gestures.
2. Trades and gifts.
3. Helping one another.
4. Recurring habits and shared rituals.
5. Unusual coincidences grounded in the characters' shared history.

Use ordinary interactions as occasional details within an existing scene.
A recurring ritual or an exceptional coincidence can carry a story of its
own when the context warrants it. No fixed count triggers a mention.
Repeated gestures alone do not establish a tradition or reveal intent.

##### 05.3.3 Celebrating shared milestones — agreed

Use three levels of recognition with a strong preference for silence. Most
milestones remain in the records. Particularly meaningful moments may prompt
a discreet personal notification. Reserve a small atmospheric celebration
for rare, exceptional occasions. Reaching a threshold alone never requires a
notification or celebration. Keep these moments private to the participants,
combine overlapping notices and reserve the book reveal for new chapters.

#### 05.4 Reunions after time apart

##### 05.4.1 Significance of a reunion — agreed

Weigh the time since the pair's last recorded outing alongside how regularly
they used to play together and how much history they share. Use the following
intervals as reference points, not automatic triggers.

| Days since the last shared outing | Initial weight |
|---|---|
| Fewer than 7 | None |
| 7 | Low |
| 14 | Medium |
| 30 | High |
| 90 | Very high |
| 180 | Exceptional |
| 365 or more | Exceptional |

Seeing someone online and adventuring together again are distinct events.
A gap in shared records does not establish that either character stopped
playing. Account for the player's own breaks so the first evening back does
not turn every familiar face into an exceptional reunion.

##### 05.4.2 Choosing a memory for a reunion — agreed

Choose a memory that fits the circumstances of the reunion. Prefer a natural
connection to the present place, companions or activity. Avoid repeating
callbacks already used for this pair when another fitting memory is available.
For an exceptional reunion, weave several related memories together to show
how the shared journey has developed.

##### 05.4.3 Presenting a reunion — agreed, extension

Record ordinary reunions quietly. Seeing a familiar companion online again
after a long interval can warrant a discreet private notice if there is
meaningful shared history. Always offer both actions on that notice.
“Greet” opens a whisper to the companion without sending anything.
“Your story” opens the pair's shared history in Campfire.

An exceptional reunion during a shared adventure can use the existing
milestone celebration design. Show at most one active notice per return.
If the online notice already appeared, record the adventure quietly. Group
simultaneous returns and favour the personal recap after the reader's own
long break. Save the fuller account for the chronicle.

#### 05.5 Regular groups and shared traditions — extension

##### 05.5.1 Recognising a regular group — agreed, extension

Identify a recurring core when at least three characters, including the
player's character, have been in the same group at the same time on at least
five distinct play days within a rolling 30-day window. Several runs on one
day count once. Separate pairwise meetings do not qualify. The other members
may change. Recognise frequent companions alongside the core without requiring
friendship or shared guild membership. Keep these distinctions internal.
Preserve the history of the group even if it later meets less often.

##### 05.5.2 Recognising shared traditions — agreed, extension

Distinguish repetition, an emerging habit and an established tradition.
Several runs during a single outing demonstrate repetition only. Use these
internal reference points and evaluate them against actual play histories.

| Pattern | Habit | Tradition |
|---|---|---|
| Same weekday | 3 of 4 weeks | 6 of 8 weeks |
| Same activity | 4 distinct days within 30 days | 8 distinct days spanning at least 6 weeks |
| Same meeting place | At least 60% of the last 5 outings | At least 75% of the last 12 outings across several weeks |

Start with weekdays and activities. Meeting places depend on reliable
observations. Personal rituals remain context-dependent without fixed
thresholds. Defer recurring routes. Describe observed patterns without
assuming an arrangement or a preference. Give traditions moderate narrative
weight and avoid repeated announcements. Changes or revivals can warrant a
fresh mention. No dedicated notification, progress display or management UI.

##### 05.5.3 How a regular group evolves — agreed, extension

Preserve historical group line-ups and the periods when they played together
without an expiry date. Overlapping groups can coexist. A new line-up never
overwrites earlier ones. This lets the narrator recognise a reunion years
later. Infer membership only in the background. Do not assign official group
names or membership labels, announce departures or declare a group disbanded.

#### 05.6 Shared adventures outside instances — open

##### 05.6.1 Evidence of a shared adventure — agreed, core

Require a shared group in the first version. Limit the story to what the
evidence supports at each level.

1. Presence. Being grouped in the same zone establishes presence in that
   area. It does not establish a shared quest or fight.
2. Shared undertaking. Linked events such as travelling through several
   areas together can establish a shared outing without proving its purpose.
3. Confirmed activity. Describe a specific joint accomplishment only when
   reliable evidence connects the participants to it. A personal event
   alone cannot establish what the others did.

Keep encounters outside formal groups as a long-term possibility if they
can be identified reliably.

##### 05.6.2 Questing and levelling together — agreed

Combine a continuing journey with individual highlights, regardless of level
differences. As outings become routine, give more narrative space to how the
journey develops. Keep individual events accessible in daily records.

- Core. Group related activities into outings. Record companions present at
  personal level gains, shared areas and timing. Keep short encounters for
  later callbacks. Apply the evidence rules in 05.6.1.
- Extension. Recognise recurring journeys across days, connect earlier
  progress and highlight confirmed shared quests and notable quest chains.
- Vision. Tell the evolving story of several characters travelling together
  over months or years.

Initial narrative weights guide selection. No event guarantees a passage.

| Event | Weight |
|---|---|
| Ordinary individual quest | Very low |
| Several quests completed together | Low |
| Evening of questing together | Low to medium |
| First shared outing | Medium |
| Reaching a new area together | Medium |
| Completing a notable quest chain together | High |
| Repeatedly levelling together as a pattern | High |
| Reaching a significant level milestone together | High |
| Reaching the level cap together | Exceptional |

##### 05.6.3 Travelling and exploring together — agreed

Let context determine how much space a journey receives. Keep routine travel
in daily records. Use the road to another adventure as a transition. A first
visit with companions can be a short memory. Several discoveries or a first
shared crossing to another continent may deserve a passage of their own.

- Core. Bundle related travel in daily records. Use the sequence and timing
  of shared zone changes and link personal discoveries to companions present.
  Keep the character's first visit distinct from a companion's first visit.
  Avoid continuous coordinate tracking.
- Extension. Recognise notable journeys and confirmed joint discoveries.
  Preserve links between places, companions and meaningful events without
  expiry. Occasionally recall a first meeting or an earlier adventure when
  returning together to a significant place.
- Vision. Explore an illustrated travel map linking past routes to memories
  and personally significant places across chapters.

##### 05.6.4 Spontaneous help, chance encounters and unusual outings — agreed

- Core. Reuse short group encounters for later callbacks.
- Extension. Weave verified, unusual interactions into brief anecdotes.
- Vision. Recognise encounters outside groups reliably.

Use existing records and weights. Add no dedicated thresholds or scoring.

#### Scope for the remaining discussion — agreed

Reuse existing data and mechanisms. Avoid extra subdivisions, statistics
and special-case detection unless essential. Keep visions brief. At the
checkpoint after point 05, explicitly review what to simplify or remove.

#### 05.7–05.9 Character boundaries, Campfire and storytelling — agreed

Core. Keep relationships specific to each pair of characters, even when
aliases or accounts link them. Chronicle tells their past. Campfire uses
the same evidence for personal overviews, statistics and interactions.
Weave companions into the action. Reserve a passage of their own for
meaningful changes, reunions or exceptional shared experiences.

Extension. Consider a cross-character overview in Campfire only.

## Checkpoint review — complete

### Evidence and limits

Read-only review of the working tree, existing test notes, a local save and
the bundled Forever 1.60.1.71037 ledger at Gethe/wow-ui-source commit
734f065329cff4992835b01a84f210a297db91b6. No new in-game or mock run.
Declarations alone do not prove delivery or access. Some local catalogs
were unavailable, including for logout and unit position queries.

- **Observed in the save.** 309 personal records across characters and
  1,000 reports about others. Personal records include levels, areas, deaths,
  encounters and party names. There are 123 boss records and only eight
  instance entries. OwnJourney records discovery separately from victories.
  Never count visits from discovery rows or assume every repeated boss
  proves a new clear. The delayed first-clear check needs client validation.
- **Storage is the core dependency.** ChronicleService trims at 2,000 total
  and 1,000 external records. FellowService retains up to 500 people and
  400 groups with a 30-day group window. Neither provides a permanent book.
  Preserve each character's dated facts, participant references and frozen
  chapters separately from transient feed retention. Link days and chapters
  to the same facts. Measure save size and load time before picking a format.
  Migrate by data version, preserve existing feed and reaction references,
  import only attributable facts and leave missing history unknown. Test
  repeat migration, pruning and an older book after a language change.
- **Presence.** RememberFellows already observes group changes and logout,
  with optional friend and raid filters. Do not rely on an optional feature
  for core history or silently expand its settings. Reuse shared observations.
  GROUP_ROSTER_UPDATE and ZONE_CHANGED_NEW_AREA signal changes only.
  A local zone change cannot prove a companion travelled with the player.
  QUEST_TURNED_IN supplies quest ID and rewards without participants.
  Apply the 30-minute rule to known absence. Test reload, character switch,
  disconnect and midnight before claiming exact continuity. Silence never
  proves absence. Defer closure when the adventure may still be open.
- **Raids and social activity.** OwnJourney.WithGroup stores a count for
  raids. ENCOUNTER_END declares success and group size, BOSS_KILL identifies
  a boss. BossService currently reports victories. Test defeat coverage and
  readable rosters in the client. Keep known progress without attributing
  every attempt or inferring wipes from deaths. CHAT_MSG_TEXT_EMOTE can be
  secret during chat lockdown. Skip unavailable details and do not infer
  help, gifts or motives.
- **Sharing.** Existing catch-up sends rounds of 20 plus same-second tails.
  A timestamp cursor can miss ties. Relay requires a reachable peer with
  retained evidence. Separate personal reports from a shared event identity
  before merging, including retries, simultaneous independent groups and
  repeated kills. When identity is uncertain, avoid announcing a guild first.
  Late reports stay out of frozen chapters. The older mock simulation in
  docs/sharing.md predates the byte budget. It is not a live benchmark.
  With 12 or 40 online, one report per other member already gives a reader
  11 or 39 potential alerts. Coalesce before display and keep catch-up
  silent. Test traffic separately from alert volume at both sizes.

### Editorial trial — reviewed

One character, two adjacent days, 33 records (12 and 21). The same two
companions appear in both parties. All 15 Dalaran victories show the same
four companions. The marked final boss precedes further victories. End the
sample on the return to Stormwind evidenced by a level there, without
claiming a logout, a particular route, two clears or a cause of death.
The German reading sample and linked days stay outside the repository.
The choice of opening, recurring companions, understated joke and closing
image were editorial. The sample demonstrates source material, not automatic
generation. The owner liked the direction and wants richer atmosphere and
more narrative depth. Give places and recurring companions more room and
let fewer boss names carry the scene. Work from available evidence. During
implementation, consider new observations where they would improve a story
without inventing actions, feelings or motives.

### Agreed simplifications

For the first version, use shared days, time and adventures as the basis
for relationships. Prefer recurring companions, recorded zone changes and
occasional relevant callbacks. Use a few weight classes and one common
way to group outings. Leave detailed relationship analysis and tradition
recognition for later. Keep the live feed and reactions available.

Start with one shared record of observations, daily summaries and a small
number of scene patterns. Select a leading event, relevant companions and
a supported ending. Try this before implementing fine-grained scoring,
tradition recognition or separate detectors for every type of outing.
Keep thresholds as guidance. Defer exact storage, template variants,
cutoffs and edge cases to implementation tests. Shared guild history needs
a separate reliability test and need not block the personal book.

## 06 Personal progress — agreed

Core. Record personal progress and select scenes in context.

- Record all level gains. Summarise ordinary gains and highlight meaningful
  levels. Reaching the level cap can be a narrative climax.
- Give changes that shape the character's life room for a memory of their
  own, such as a first mount, learning a profession or a defining ability.
- Cover personal PvP milestones, notable victories and shared outings.
  Keep routine fights and individual player kills in the background.

Extension. Trace development over time, such as a smith mastering the craft.

Vision. Tailor narration to class, race, profession and recorded history.

## 07 Exploration and adventure — agreed

Core. Record every first area discovery. Introduce new regions through
atmosphere and give extra weight to the first visit to a continent and
confirmed completion of a region's exploration. Group related travel.
Solo journeys through unfamiliar places can earn a passage of their own
under the same principles as shared journeys in 05.6.3.

Extension. Include reliably observed rare enemies, world bosses, unusual
challenges and selected quest completions. Omit routine fights. Occasionally
recall earlier journeys when a place becomes relevant again.

Vision. Use the illustrated travel map already described in 05.6.3.

## 08 Deaths and setbacks — agreed

Core. Apply 04.5 throughout the world. Keep every death in daily details,
group repetitions and usually describe relevant deaths as defeats or
setbacks in the story. Use gentle humour sparingly. Avoid invented causes.

Extension. When the character finally overcomes a challenge, recall earlier
defeats reliably linked to that challenge, even across chapters.

Vision. Explore unusual circumstances and group mishaps where the client
can establish what happened.

## 09 Loot and special finds — agreed

Core. Keep existing special item records. Attach finds to the adventure
where supported. Reserve expandable details for equipment, including minor
pieces, with icons, quality colours and item tooltips. Possession alone
does not identify the source. Only exceptional finds merit a passage of
their own.

Extension. Expand recording after the book works. Ignore routine common
loot and consumables. Keep uncommon equipment in details. Rare items may
enter the story, epics carry high weight and legendary finds are exceptional.
Context can outweigh quality, especially in a first dungeon. Assess special
recipes, quest items and unique finds individually. Mention a companion's
notable find only when reliably confirmed on an adventure the character
shared. Do not infer that someone wanted an item.

Vision. Trace individual items back to shared adventures and draw on
selected item histories where supported.

## 10 Guild moments — agreed

Core. Recognise guildmates in personal adventures and tell the participant's
story once, including relevant guild context.

Extension. Automatically select and synchronise shared moments. Require
both a significant event and meaningful guild participation. Use these
guidelines across guild sizes.

| Activity | Guild participation |
|---|---|
| Open world | At least three guild members and a special event |
| Dungeon | At least three of five participants |
| Raid | At least half the participants |
| World boss | Substantial guild involvement |
| Exceptional challenge | Assess in context |

Include reaching the level cap, legendary items, exceptional PvP success
and particularly rare accomplishments. Leave ordinary level gains, first
mounts, routine epic loot and profession progress to personal records and
the live feed. Group similar news in the telling as volume grows. Keep the
same underlying guild moments for everyone.

Prioritise the reader's own journey. Exceptional news from adventures they
missed may get a passage. Summarise other guild news briefly. Guild activity
alone should generally not trigger a personal chapter.

Vision. Connect memories across generations of guild members.

## 11 Guild history — agreed

Core. Keep personally experienced guild progress and historic events in
each character's book. Preserve significant memories without expiry.

Extension. Remember shared dungeon and raid clears, major boss victories,
progress across raid nights, significant anniversaries and exceptional
individual accomplishments. Claim a guild first only when established.
Use historical callbacks sparingly and when relevant.

Summarise arrivals together. Highlight a familiar companion joining.
A returning member may deserve a mention and a long-standing companion's
return may warrant a passage. Keep other members' departures in the
background solely for later callbacks. Never announce or narrate their
departure as an event or infer reasons.

Vision. A separately readable guild history could span character lifetimes.
For now, weave guild history into personal books.

## 12 Joining, leaving and changing guilds — agreed

Core. Record changes in the character's own membership. Preserve past
memories and relationships across guild changes. Give guildless characters
the full personal book without assuming loneliness or a wish to join.
A significant departure can close a chapter even if it runs short.

Extension. When enough history is available, introduce a new guild with
a one-time illustrated retrospective that can highlight familiar faces.
Scale farewells to time and experiences shared, from a daily note for a
brief uneventful stay to a passage for a formative membership. Never infer
motives. Connect a departure and a new beginning when appropriate. On
rejoining, recall earlier adventures and focus the recap on the time away.

Vision. Look back across the communities that shaped a character's life.

## 13 Shared memories — agreed

Core. The personal book is private. Never transmit chapters, daily records,
aliases, personal anecdotes or interactions, relationship measures, shared
playtime, or which memories and companions the narrator selected. Preserve
existing friend feed sharing as a separate choice. Each book tells the
story locally in the reader's language.

Extension. Share only necessary facts about eligible events, including time,
place, participants, shared achievements, bosses and explicitly shared
notable loot. Group members receive relevant facts about shared adventures,
guild members selected guild moments and new members historical highlights.
Former members keep memories already received. Outsiders receive nothing.

Prefer reliable firsthand evidence for personal experiences. Merge duplicate
reports, fill gaps when possible and omit or qualify conflicting details.
Respect frozen chapters and the late-news rule in 03.5.2. Catch up quietly
from available guild peers without replaying alerts or showing routine sync
messages. History may be incomplete.

Vision. Preserve a shared guild history as fully as available evidence allows.

## 14 Grouping events — agreed

Core. Apply 03.3 and 04.8.2–3. Give shared companions and common challenges
the strongest weight, followed by personal development and a continuous
journey. A shared place is a weaker link and timing alone carries little
weight. Let companions frequently carry the story.

Choose a leading event for a passage or chapter, supporting events that
add depth and background events that remain in daily records. Context can
change an event's role. Tune weights against real records during implementation.

Leave at least three calendar days between chapters becoming available
in the same character's book. Aim for five to seven days with regular play.
This is a guide, not a deadline. Quiet periods can span much longer.
Keep the reveal unpredictable and wait for a natural ending as in 03.4.1.
Give distinct stories from an unusually busy day separate passages in
one chapter. Never release several chapters for that day.

Extension. Connect related experiences across chapters with selective
callbacks.

Vision. Follow storylines throughout a character's life.

## 15 Narrative style — agreed

Core. Address the reader directly in a warm, lightly roleplayed voice that
blends atmospheric fantasy with a personal adventure book. Use varied
localised phrasing, sentence rhythms, openings and endings. Give each chapter
a literary title that invites curiosity without giving away the highlights.

Use 150–250 words for short chapters, 250–450 for typical chapters and
450–700 for longer ones as reading trial guidelines. Let the material
determine length. Leave room for quiet passages and occasional gentle humour.

Use established world details to evoke a place, especially on a first visit.
Never invent weather, conversations, motives, emotions, thoughts, decisions
or actions. Keep the character's inner life in the player's hands.

Extension. Expand the curated world notes outlined in the agenda after
checking sources and usage rights. Vary passages by character and prior
visits, develop richer callbacks and limit repeated phrasing across books.

Vision. Optional AI storytelling and spoken chapters with different voices.

## 16 Chapter narrative — agreed

Core. Let a chapter set the scene, develop connected experiences, give
important moments room and end naturally. It may open in the action or
contain several highlights. Quiet chapters need no climax when there is
enough to tell. Otherwise wait. Close with a compact linked day overview.

Each chapter stands on its own. Connect chapters through recorded events
without artificial cliffhangers or predictions. Retain the rules for returns
and late reports in 03.5.

Extension. Give exceptional passages their own illustration or layout within
the chapter. Vary narrative structure and develop threads across chapters.

Vision. Shape a cohesive book around the character's long-term development.

## 17 Book design and navigation — agreed

Core. Open the active character's book at its saved reading position.
Offer a discreet character switch and let readers open unread chapters
deliberately. Keep the reading view spacious with generous illustrations,
legible type, subtle links, chapter navigation and a linked day overview.
Keep search and browsing tools out of the way while reading.

Group the contents by year and month. Offer search across companions,
places, instances, bosses and items. Use a collapsible calendar for daily
records and date navigation. Keep timestamps and details expandable.

Preserve the established illustration style. Match scenes to the story,
vary motifs across chapters and characters and avoid imposing character
traits through artwork. Include places, journeys, companionship, quiet
scenes and personal milestones in the initial selection.

Extension. Enlarged reading mode, advanced filters, more artwork and
distinct layouts for exceptional moments.

Vision. A visual library of character books, individual covers, the
illustrated travel map and narrated chapters.

Finish points 18–20 before reviewing an interactive visual prototype
together. Compare single pages, spreads and continuous reading there
before implementing the interface.

## 18 Live feed and reactions — agreed

Core. Keep the feed and reactions. For enabled sources, show significant
level gains, reaching the cap, first mounts, first dungeon visits, dungeon
clears, major raid successes, first notable finds, special achievements and
guild moments by default. Make ordinary level gains and deaths opt-in.
Bundle repeated deaths when enabled. Hide routine boss wins, area discoveries
and ordinary profession progress by default.

Start with at most three visible cards. Bundle related events and repeats
from one character, summarise bursts and play at most one discreet sound
per burst. Keep four, seven and twelve seconds with seven as the default.
Never replay catch-up as live notifications. Offer a rolling 24-hour view
of recent messages with late reactions and no obligation to clear unread
items. Expiry from this view does not erase book entries.

Extension. Combine a shared clear into one card with reactions reaching
all participating Famulus users. Keep personal reactions individual.
Consider closer relationships when selecting alerts. Preserve received
reactions in expandable event details beyond the feed window. Keep them
out of chapter prose.

Vision. Defer interruptions during demanding encounters and quietly
summarise them afterwards.

## 19 Settings and control — agreed

Core. Use opt-out across Famulus. Start with recording, shared adventures,
relationships, chapters, reveal, friend and guild sharing, guild moments,
feed, reactions, animations and discreet sounds enabled as available.
Explain sharing and controls briefly on first use. Protect private books
under point 13 and keep the quiet notification selection in point 18.

Keep controls to essentials. Allow disabling the Chronicle, announcements,
friend and guild sharing separately, the feed and sounds. Keep duration
available and put finer event filters under advanced settings. Keep weights,
relationship thresholds and narrative rules internal. Respect saved choices.
Allow hiding or deleting memories and chapters and resetting a character's
book with confirmation for destructive actions. Keep generated prose read-only.
Personal notes can wait.

## 20 Architecture and implementation — agreed

Rebuild the Chronicle while migrating reliably attributable history.
Preserve existing reactions, relationships and saved choices where possible.
Allow retrospective chapters without a burst of reveals. Never fill gaps
with invented facts. Verify migration on copies before replacing storage.

Keep completed chapters, personal day records, adventures, historical
companions, relationships, significant guild moments and reactions to saved
memories without age-based expiry. Respect deliberate deletion. Keep the
recent feed view for 24 hours and bound temporary sync data as needed.

Reuse facts by reference, freeze chapters on first opening, defer costly
work outside critical play and load pages and art on demand. Avoid per-frame
processing. Test throughout delivery, including migration, privacy, language
changes, Forever client limits, large guilds, multiple characters and five
years of simulated play. Measure save size, loading and reading performance.
Keep the existing feed and reactions working throughout the transition.

### Observation archive and on-demand analysis — agreed for Phase 2

1. **Record observations.** Keep the private Phase 1 library, stable local
   references, verified character ownership and existing history. Store each
   observation once with its original time, kind and available evidence.
   Distinguish later receipt and enrichment from the event itself. Record
   changes in presence, membership and place where observable. Missing data
   stays unknown. Keep the feed, sharing and reactions working independently.
2. **Interpret on demand.** Derive sessions, adventures, activities, shared
   time, relationships and daily summaries when needed. Start with the
   relevant days and enough context across boundaries. Batch historical
   questions about companions and progress in one pass. Keep the original
   calendar index for lookup and late reactions. Assign a continuous
   adventure to its starting day when reading. Preserve the underlying
   evidence without expiry so corrected rules can reinterpret it.
3. **Keep the book.** Phase 3 selects and tells the story. Freeze it on first
   opening and retain links to the facts. Recalculation must never silently
   rewrite a read chapter. An explicit retelling and volumes are possible
   extensions. There is no fixed history cutoff. Volumes alone would not
   reduce the cost of loading SavedVariables.

Start without persistent derived summaries, extra indices or caches. Measure
before adding them. If needed, make them disposable and rebuildable from
the evidence. Test both a typical chapter and years of callbacks. A local
LuaJIT experiment with JIT disabled grouped seven days and looked up ten
companions and prior boss victories in about 3 ms for 36,540 synthetic facts
and 26–31 ms for 182,700. This measured selected queries only. Verify actual
grouping and frame cost in the client before choosing a processing budget.

### Compact event storage — agreed for 2.1

Library schema 2 stores each personal fact as one text row under its existing
local ID. Share a private dictionary of repeated strings and ordered
participant lists. A list records the people observed at that moment and
implies no lasting group or relationship. Keep the calendar index, books,
people and reactions by reference. Decode requested observations into
ordinary Lua tables on demand. Never expand the entire archive at login
for routine use or send the archive format to another player.

The five-year prototype reduced simulated library size by 68–72% with
slower full-history scans. The implemented format uses explicit field tags
to preserve optional values and their types. It saved 66.4% on the same
36,540 observations stored in both formats. Keep timestamp lookups cheap
and remeasure full scans before relying on them for chapters.

Account migration 14 verifies every decoded fact against the source before
switching formats. Preserve absent values, original times, historical flags
and same-second events. If validation fails, keep the old library and
version for retry. Deletion must release unreferenced dictionary contents.

### Phase 2 work packages

Replace the old logic incrementally. Reuse proven client observations,
data tables and privacy checks. Compare both paths in tests without writing
or broadcasting an event twice. Test each step against the mock.

| Step | Scope | Acceptance |
|---|---|---|
| 2.1 | Event format and recording path | Store compact text rows with a dictionary and verify lossless upgrades. Preserve time, source, context and stable identity independently of feed display. Distinguish simultaneous events, echoes and delayed details. |
| 2.2 | Personal events and progress | Cover observed progress, discoveries, own guild changes, login, logout and return signals. Never infer absence from silence. |
| 2.3 | Groups, companions and presence | Capture historical line-up changes and reliable online and location evidence. Verify delivery, secret values and raid coverage in Forever. Keep Campfire controls effective. |
| 2.4 | Dungeons, raids, victories and setbacks | Observe repeat entries, individual encounters, deaths and supported outcomes. Keep uncertain run boundaries and missing results explicit. |
| 2.5 | Sessions, journeys and adventures | Apply the 30-minute rule to known absence. Group related activities across midnight and weeks while preserving each activity. |
| 2.6 | Historical relationships and context | Derive time, distinct days, encounters, firsts and joint progress per verified character pair. Keep recent activity separate. |
| 2.7 | Daily records | Produce language-independent groups with timestamped details and stable links for Phase 3 and Phase 4. Show each fact once. |
| 2.8 | Performance, retention and acceptance | Verify upgrades, deletion, privacy, settings, multiple characters, large raids, five-year histories, language changes and client behaviour. |

### Delivery order

0. Review the book, reveal, navigation, contents and daily pages in a
   separate prototype. The approved in-game design embeds the book in
   Famulus. See the Phase 0 review above.
1. Establish storage, character books, migration and retention.
2. Record and group events, adventures and companions.
3. Build narrative selection, localised phrases, world notes and chapters.
4. Implement the approved interface, illustrations, navigation and reveal.
5. Refine the feed, reactions and shared guild moments.
6. Expand loot, callbacks, traditions and story coverage.
7. Complete long-term testing, performance checks, localisation and polish.

## Future idea

Explore optional AI storytelling and spoken narration based on the recorded
adventures. This is a long-term idea outside the current design scope.
