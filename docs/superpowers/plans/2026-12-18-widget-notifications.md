# Readiness and Exchange notifications in the Famulus widget

## Scope and order

Proposal for after the next release. Ship the widget and Exchange improvements
already on main first. This plan adds no runtime behavior or release dependency.
Keep Readiness and Exchange activity out of the Chronicle and its feed cards.

## What deserves attention

Keep the existing counters. The flame counts other players with plans. The
backpack counts guildmates the player can help. A new match can matter even
when neither number changes.

| Event | Priority | Proposed default |
| --- | --- | --- |
| Another player posts a plan | Normal | Dot and tooltip |
| A plan matches my activity | High | Dot and tooltip |
| Someone signals interest in my plan | Very high | Also reveal the strip |
| A guildmate requests an item in my bags or personal bank | Normal | Dot and tooltip |
| A guildmate requests something I offer | High | Dot and tooltip |
| A guildmate offers something I requested | Very high | Also reveal the strip |

Use the highest applicable priority once per match. Ignore unrelated guild
posts. Treat a plan matching my activity as one notification, even if it is
also a new plan. Confirm how to match custom activities before implementing.

## Interaction

1. Reuse the toolbar accent flash and gently pulse the affected icon once.
   Animate changed numbers. Avoid a second flash from the existing count update.
2. Keep a small accent dot by the icon until the player views the relevant
   entries. Hover shows the existing count explanation followed by a short
   list of new names, activities or items and quantities. Hover alone keeps
   the dot. Clear resolved or expired matches.
3. For selected events, slide a one or two line strip out of the bottom
   edge of the toolbar for about five seconds. Use the same width, trim,
   typography and theme tokens. Move the feed stack down and restore it
   afterwards. Hold the strip while hovered. Show one strip at a time and
   combine bursts from the same player.
4. Clicking the strip opens the matching plan or trade. The toolbar shortcut
   should lead to unseen entries when present and otherwise keep its current
   destination. An offer for my request must be reachable even if the
   existing “I can help” filter excludes it. Fall back to the overview if
   the target disappears.
5. Add Notifications as a fifth entry under Settings > Widget. Reuse the
   existing left navigation, right panel and silent hover previews. Let the
   player choose strip triggers and an optional quiet sound. Respect the
   widget sound switch. Translate the controls and messages in all locales.

## Implementation sequence

- [ ] Inspect existing Readiness feedback and avoid duplicate messages.
  Use READINESS_NEW and READINESS_INTEREST for new activity. Reconcile
  changes and expired plans against current data.
- [ ] Compare Exchange matches on EXCHANGE_CHANGED and relevant inventory
  or roster changes using existing matching helpers. Coalesce refreshes.
  Identify changes by player, item and direction. A bag move, repeated
  sync or unchanged post must not trigger another alert.
- [ ] Establish a silent baseline at login, reload and re-enable, including
  delayed initial sync. Keep state per character. Do not send new network
  messages or poll while idle.
- [ ] Add dots, tooltip summaries and navigation before building the strip.
  Reuse UI/Widget.lua and the stack layout in UI/Feed.lua. Keep milestone
  celebrations exclusive. Cancel timers and clear stale targets on disable.
- [ ] Respect manual and instance pauses. Suppress flashes, strips and audio
  while paused. Do not replay a backlog on resume. Decide whether dots
  should reflect still-active changes after resume and whether bar-only
  mode should show the strip. Prefer dots only in bar-only mode.
- [ ] Add settings, translations, documentation and tests in the feature PR.

## Acceptance checks

- Mock two plans swapping at the same count, duplicate interest, withdrawal,
  trade matches in both directions, repeated sync and character changes.
- Verify that disabling a category, pausing, reloading or receiving a burst
  produces no duplicate sounds, stale links or extra Chronicle entries.
- In game, test with two players. Check hover, click destinations, long
  localized names, stack movement near the screen edge and a celebration
  arriving mid-strip. Check both skins and silent settings previews.
- Run `luajit tests/run.lua` before committing.
