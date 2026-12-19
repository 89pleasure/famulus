# Famulus design system 1.0

**Approved by the owner on 2026-12-19 during Phase 0.** This is the visual
standard for new and revised Famulus screens. The [Chronicle concept](superpowers/specs/2026-12-19-chronicle-concept.md)
defines the twenty product decisions. [Window](window.md) describes the existing
implementation. Changing the standard requires updating the examples and the
[design tokens](design-system/tokens.json) together and recording the version.

## What was approved

One Famulus window with a collapsible sidebar. The Chronicle sets the visual
direction for the entire addon. Keep the dark book ground, restrained bronze
ornament, ivory titles and warm focal light. Campfire puts people first.
Readiness puts shared plans first. Give the book room for its story.

The pictures below show the approved German prototype with sample data. They
are visual references. Client rendering, font availability, interactions with
other players and performance still need verification in WoW Forever.

![Chronicle with compact navigation, an illustrated spread and a chapter timeline](design-system/chronicle.png)

## Geometry and navigation

Measurements are logical UI units before the player's scale. Keep one fixed
layout and the existing uniform fit to the game screen. The content gets wider
when the sidebar folds. The entire window stays the same size.

| Element | Approved size | Behaviour |
| --- | --- | --- |
| Window | 1180 × 800 | A one-unit frame leaves 1178 × 798 inside. |
| Expanded sidebar | 210 | 968 wide content. Show flame, name, tagline, search, labels and counts. |
| Compact sidebar | 68 | 1110 wide content. Retain the flame, icon buttons, meaningful counts and tooltips. |
| Main navigation | 53 high or 46 × 46 compact | Use the same 30 × 30 game icon and the same order in both modes. Keep the active edge visible. |
| Area heading | 112, or 136 with tabs | Title and status on the left. Place artwork on the right, clear of the close button. |
| Chronicle | 54 top bar, 97 timeline | The book uses the remaining content area. Keep navigation outside the text. |
| Working area | 27 inset on each side | Leave 914 for three cards and two 12-unit gaps in the expanded layout. Distribute rounding evenly. |
| Spacing | 4, 8, 12, 16, 20, 24, 32 | Small gaps connect icon and label, medium gaps separate controls, large gaps divide sections. |
| Material | 1 outline, 2 button radius, 37 corner | Reserve elaborate corners for the window and book. Use hairlines between rows. |

Keep Chronicle, Campfire, Readiness, Exchange and Aliases in this order. Keep
search, existing shortcuts, settings, category switches and closing behaviour
reachable at both widths. An icon-only control has a localized name and a
tooltip. Keep counters and actions distinct. Do not rely on hover for status.

Entering Chronicle folds the sidebar. A manual change inside the book affects
that visit. Other areas remember their own shared width preference. Preserve
the active tab, filters, scroll position and unsaved draft when changing width
or visiting a linked profile. Escape closes the innermost transient view first.

## Colour and meaning

Use one dark palette across Famulus. It replaces the family of glow colours as
the design target. Any alternative page material stays within the book. Keep
existing saved preferences intact until a deliberate migration is agreed.

| Role in the token file | Colour | Where it belongs |
| --- | --- | --- |
| `well`, `night`, `surface` | `#0B111C`, `#111620`, `#181E29` | Recessed fields and image base, window, raised contents |
| `edge`, `bronze` | `#685334`, `#B5996C` | Quiet dividers, ornaments and secondary symbols |
| `ivory`, `text`, `muted` | `#F6E8CE`, `#D7D9DE`, `#B4BDCB` | Titles, body, class and time |
| `selection`, `focus` | `#EDC27A`, `#FFE2AE` | Persistent choice with an edge, bright focus outline |
| `amber` | `#FFB456` | A matching plan with a chain, a hovered action or a new item |
| `success`, `danger` | `#9CE3B9`, `#EDAB9B` | Positive response or check, end or discard |
| `tank`, `heal`, `damage` | `#91C9EF`, `#8AD6AA`, `#EA9E80` | Shield, cross and crossed swords with their labels |

Class colours belong to names and portraits. The class samples in the token
file cover the prototype cast. Keep the class name readable. A role, class,
match, active filter and invitation must remain distinguishable without colour.

Aim for at least 4.5 to 1 contrast for body text and 3 to 1 for essential icons
and headings of 24 units or more. Check the actual background behind every
label. Darken art behind text before changing type size. Decorative hairlines
may be quieter. Always give dialogs an opaque ground.

## Typography and language

| Text | Size | Reference |
| --- | --- | --- |
| Chapter, area, wordmark | 39, 36, 28 | Georgia |
| Section, card destination | 21, 19 | Georgia |
| Player, body, action, metadata | 17, 15, 14, 13 | Commissioner |
| Reading | 17, 19, 21, 23 | Book type by default, UI type optional |

Use 1.45 line height for UI paragraphs, 1.26 for names, 1.16 for card titles,
1.24 for section titles and 1.15 for area headings. The default book size is
19. A spread uses 18 at 1.47 line height with compact navigation or 17 at
1.425 with wide navigation. Apply the corresponding size offset to the chosen
reading size. Keep body text readable and numbers aligned.

Georgia and Commissioner describe the prototype. Browser fallbacks are Times
New Roman and Segoe UI. In the client, measure a permitted heading face and
the available UI fonts through `UI.Text`. Check glyph coverage, actual line
length and page breaks before settling on packaged fonts. A font or locale
change must reflow content without losing the reading anchor.

Address the player directly. Use a verb for an action and a result for a
state. “Show interest” becomes “Interested”. “Invite” becomes “Invited” only
when the action succeeds. An invitation alone does not mean someone joined.
Give empty views a next step. Explain a failed action briefly and preserve
the draft. Localize with the existing locale, plural and name helpers.

## Shared controls

| State | Required treatment |
| --- | --- |
| Rest | Dark steel fill, fine neutral edge, light label. Repeated actions share the same quiet treatment. |
| Hover and focus | Light only the target in amber. For keyboard focus use a two-unit light outline with two units of clearance. |
| Pressed | Inset shadow. Keep the label and hit area stationary. |
| Selected | Gold fill and an edge beneath the tab or filter. The active sidebar edge is on the left. |
| Confirmed | Green check and result label. Keep confirmation on hover. A second interest click withdraws it. |
| Disabled | Muted label and no glow. Explain prerequisites in visible text. |
| Destructive | Muted red and a clear verb. Confirm loss of unsaved work and destructive book actions. |

Disabled controls cannot activate. Focus remains visible over other states.
Use 33-high text controls, 32-high compact actions, 32 × 32 icon buttons and
16-unit line symbols. Keep icons consistent in weight and cap style. Reserve
circular shapes for portraits, badges and the player's plan emblem. Keep
secondary actions beside the primary action, with stable hit targets.

## Campfire

![Campfire with the expanded sidebar, people in rows and places on the right](design-system/campfire.png)

Use 58-high standard rows. Start with a 40-unit portrait, player name and
activity. Align level, location and relationship in stable columns. Reserve
the right edge for contact actions. Nearby and Fellows share the same person
and profile. Rows, tiles, profiles and Readiness reflect the same interest
state. Returning from a story restores the originating view.

## Readiness

![Readiness with one matching plan, an incoming response and six cards](design-system/readiness.png)

1. The heading counts distinct people. A person may qualify for several
   activity filters. Keep the player's plan above the filters. Allow at least
   101 units and use a 52-unit flame, a warm wash and a fine divider. Put a
   response beside that plan with whisper and invite actions. Keep edit and
   end at the right edge. Without a plan, offer creation and retain the board.
2. Keep three columns at both sidebar widths. For a card allow 60 for the
   person, 72 for the destination scene, 39 for details and 51 for actions.
   Two one-unit edges bring the minimum to 224. Use a 39-unit portrait.
   Let long names move time and chain below the name. Wrap long destinations.
   Expand quests inline. Fill the shortest column when cards change height.
3. Put shared goals first. A fine amber edge and a chain mean the plans match.
   A green check inside the action means the player expressed interest.
   A reply on the player's plan belongs to the other person. These three
   signals are independent.
4. Keep up to three activities legible. Put the primary destination in the
   picture. Under the dungeon filter show the dungeon and role first. Keep
   the quest area and levelling visible. Combine selected roles inclusively.
   Clear role filters when leaving the dungeon filter.
5. The editor previews the plan. A fourth choice replaces the oldest with
   visible feedback. Apply edits only on save. Confirm discarding changes.
   Retain existing sharing, category and availability checks in the client.

For Exchange put the item first and keep the provider and contact together.
For Aliases align the name and alias in a person row. For Settings use quiet
sections, labels on the left and controls on the right. These are rules for
future screens.

## Chronicle reading and reveal

Open the active character at the last reading position. Keep the character
selector, Contents and Today in the book header. Today reaches the current
day in one click. A linked day and its return action preserve the originating
chapter and passage. Keep contents grouped by year and month, with search
and calendar available away from the reading surface.

Allow single page, two-page spread and continuous reading. The bottom timeline
browses chapter history with the wheel when the pointer is over it. Clicking
a chapter opens it. Page turning, chapter navigation and browsing the timeline
are distinct actions. Anchor the position to content per character so that
changes in type or width do not silently select a different passage.

Follow decision 03.4 for new chapters. Announce unobtrusively at a quiet
moment. Let the player open the chapter. The skippable first opening leads
to an illustrated title page with number, title and date range. Start the
story on request. Subsequent visits return to the text. Never replay a
backlog of reveals for imported history.

## Illustration and motion

[Editable artwork and group names](design-system/illustrations.svg) include
the book scenes, Campfire, the sidebar, the departure scene, activity cards,
compass and ornaments. The SVG contains its own definitions. Keep shared
references when extracting a group. The chapter picture spans both pages.
Area panoramas place their focus on the right. Use three to five silhouette
layers, cool distance and a warm focal light. Allow the foreground to dissolve
into the page. Use grain at about 2.7% opacity on broad surfaces.

The four approved panoramas in [chronicle.svg](../tools/chronicle.svg) have
1024 × 256 exports in `Famulus/Media/`. Run `node tools/make_chronicle_art.js`
with `sharp` available to regenerate `vault.tga`, `journey.tga`, `rider.tga`
and `wilds.tga`. These files preserve approved art independently of the
reader implementation. Register and load textures on demand during UI work.

| Motion | Duration |
| --- | --- |
| Hover, sidebar, tooltip delay | 160, 220, 260 ms |
| One counter glint, skippable reveal | 1600, 2250 ms |
| Ambient lamp, logo flame, staggered embers | 3200, 5000, 4500–6500 ms |

Stop animation on hidden frames. Leave lists and cards static at rest.
Reduced motion must expose the same result immediately. Sound is optional.

## Implementation and acceptance

Keep the [agreed delivery order](superpowers/specs/2026-12-19-chronicle-concept.md#delivery-order).
Treat these steps as an implementation proposal for the approved design.

1. **Storage first.** Map the existing account history in `ChronicleService`
   to character books. Use copies for migration tests. Preserve attributable
   records, reactions and saved choices. Keep uncertain history separate.
   Verify repeat migration and privacy before replacing any store.
2. **Content.** Separate event grouping, day records, companions and chapter
   selection from layout. Resolve localized copy and freeze chapters on first
   opening. Keep the current feed usable through the transition.
3. **Window and first client view.** In phase 4 map the tokens through
   `UI/Theme.lua`, `UI.Surface`, `UI.Paint`, `UI.Tint`, `UI.Ink` and the
   existing skin boundary. In `UI/Window/Shared.lua` replace captured layout
   widths with one current geometry calculation. Apply it in `Sidebar.lua`
   and `Options.lua`, including tabs, headers, search and scrolling. Start
   with Campfire as a complete client view using existing people data.
4. **Readiness and reader.** Reuse the Readiness services and widgets.
   Use actual localized heights for cards. Build the book inside the same
   content area with shared navigation state and lazy text and artwork.
   Check the reveal, linked days, wheel ownership and exact return position.
5. **Remaining areas and release checks.** Apply the patterns to Exchange,
   Aliases and Settings. Complete feed, reactions and content work in phases
   5–7. Check disabled features, saved preferences, large guilds, multiple
   characters, five years of simulated history and the idle budget.

Before each commit run `luajit tests/run.lua`. In the Forever client check
both sidebar widths, supported locales, long names and destinations, empty
and crowded views, all reading modes, input focus, scale, texture contrast,
animation cost and real action results. Record client evidence separately
from mock results in [testing.md](testing.md). The prototype establishes
the visual target. Client acceptance is still open.
