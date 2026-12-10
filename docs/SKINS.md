# Blacktide appearance / skins

## Player settings

Blacktide is the default skin. Use `/bt skin horde` to select the original
immersive interface and `/bt skin blacktide` to switch back, independently of
guild membership. Blacktide
uses a small guild-crest header with horizontal text tabs and a colored active
underline; Horde keeps the external illustrated icon tabs. Both expose all five
sections, notification counts, officer locks and LB/RB navigation. **Fonts**
can follow the selected skin or use the game fonts. Blacktide uses Cinzel
and EB Garamond, with the alternate faces as fallbacks when a file cannot be
loaded. Other addon skins use Goodmountain for large titles, Marcellus SC
for headings, and Marcellus for body text.
Run `/reload` after either selection. This avoids rebuilding secure controls during
combat; there is no automatic reload. SavedVariables store only the local choice,
never transmit it. Missing/invalid IDs and Horde selections from the former
Settings picker fall back to Blacktide. Selecting Horde with the command
persists across reloads.

The website contribution is preserved in its original commit
[`7b40615`](https://github.com/Christolake/BBG-Blacktide/commit/7b4061575a2291e55c77cca6703456043b86a7b9).
The Horde profile is based on the original RC1 UI. Cinzel and EB Garamond
are distributed with their OFL notices.

## Extending the registry

A trusted local skin definition, loaded after Skins.lua and before ADDON_LOADED,
can register a new ID. Built-in package additions must be in the TOC and pass CI.

```lua
local _, BT = ...
BT.Skins.Register("forsaken", {
  base = "horde",
  name = "Forsaken",
  palette = { accent = { .75, .88, .52 }, text = { .86, .91, .80 } },
  cardLift = 3,
})
```

A profile inherits its base (Blacktide if unspecified). It can define palette
roles; flat/classic chrome; horizontal/vertical navigation; classic window, border, header and widget texture
paths; accent-only/full-tabard color policy; default font pack; raw art fallback;
guild-banner title style; heatmap colors and localized legend; and safe card
motion parameters. The shared UI consumes those values and preserves shared
artwork, guild emblems, dimensions, navigation, click handlers and security.
The selected guild color remains independent of the skin. The Horde profile
restores full tabard/guild tint and the web profile tints only accents.
Chat status/link/class colors are shared with all skins, not user-defined.

This registry is the foundation for curated future skins, not a downloadable
skin marketplace or an API for running network-delivered scripts. Only trusted
local addon code registers definitions. New layout types, font packs and
illustration variants may need additional UI hooks, assets and tests.

## Acceptance checks

- Same functions and permissions under both skins, with mouse and gamepad.
- Both retain Bounty Board parchment, War Council/Campfire art, verified officer
  seals, guild emblem and dynamic selective icon tint.
- Invalid skin fallback, inheritance, font overrides and theme migration.
- Check the actual game at different UI scales, in combat and after /reload.
