# Blacktide — Visual Identity & Art Direction

**Owner:** Lakhae Sunblight, Lead Developer  
**Status:** Approved art direction — December 2026  
**Applies to:** Blacktide addon, companion applications, Warcrest Forge and future Houses/Clans.  
**Canonical visual reference:** [War Council — approved eight-icon set](visual-reference/war-council-approved.png).

This is a living style guide, not a request to copy existing game artwork. Use the approved Blacktide reference when commissioning art or generating new assets with AI. The reference sheet is design material, not an interface texture.

## 1. Who we are

Blacktide is a Horde-aligned roleplaying war company: the living and the dead, bound by purpose rather than by race. The Company currently comprises the Blacktide and The Tide Rises in-game guilds. In public-facing narrative, use **Company** for the shared organization and **guild** for the actual game-side institution. The Company's official website, bbgblacktide.com, uses the word company; the addon follows that language. Reserve **Clans/Houses** for the future internal roleplaying groups. Do not revive Armada or Fleet as the Company's name.

The visual language is a rugged field headquarters, not a pirate fleet, royal court, polished knightly order or generic fantasy shop. Keep the feeling of a war camp: military organization, duty, battle-worn equipment, field records, oath seals, and practical craftsmanship. The Kraken is a heraldic identity, not a reason to turn every design into a maritime object.

### Identity keywords

- Dark military fantasy; Horde-aligned tribal and warband influences.
- War-forged iron, crimson leather and fabric, aged wood, bone, parchment.
- Proud, disciplined, worn, practical, fierce; not gratuitously grotesque.
- Original Blacktide insignia: a white or bone-white Kraken on dark or crimson cloth.
- Distinguish the Company identity from each guild's own heraldry. The local guild emblem and palette may vary.

## 2. Palette and materials

These are suggested representative art swatches, not replacements for guild-specific theme settings.

| Use | Reference swatch | Direction |
|---|---|---|
| Charcoal iron | `#252425` | Dark, hammered base metal; non-flat |
| Aged gunmetal | `#514C49` | Edge planes, rivets, dents and scratches |
| Crimson | `#8E2527` | Cloth, bindings, leather wraps, seals |
| Oxblood shadow | `#481719` | Deep reds, folds and aged leather |
| Warm bronze | `#9C6C3D` | Sparse fittings and rivets; not gilded armor |
| Ivory / bone | `#D1B28A` | Horns, carved tokens, parchment highlights |
| Parchment | `#CBA575` | Worn records, maps and instructions |
| Kraken white | `#EEE5D4` | Readable insignia on dark or red material |

Use neutral dark metal and warm restrained highlights. Crimson is the signature accent, not a blanket color filter. Avoid shiny yellow-gold armor, dominant royal blue, smooth chrome, clean modern materials, neon glows, and excessive ornamentation. Gold may be prominent in a treasury icon because it conveys money, but should not dominate the rest of the set.

### Rank colors

Both guilds use the same colors for named ranks. The badge and label use the
base color. Whisper Messenger may use lighter lettering for contrast.

| Rank | Base | Second tone | Message background |
|---|---|---|---|
| Guild Master | #4CAED0 | #B4FAFF | Reflection |
| Warchief | #F7D978 | #FFF1C1 | Reflection |
| Warlord | #C389FF | #E7CCFF | Reflection |
| Blood Guard | #FF5900 | #F20C0C | Scarlet gradient |
| Stone Guard | #906A50 | #FFD0C6 | Bronze gradient |
| Iron Lord | #899BB0 | #F1F7FF | Steel gradient |
| Ravager | #397BE5 | #84BCFF | Blue gradient |
| Warsworn | #58CC78 | | Soft green fade |
| Grunt | #749471 | | None |
| Initiate | #69A948 | | None |

Reflections last 1.2 seconds every 8 seconds on large badges and visible
message backgrounds. Small inline badges stay still. Personal mentions
keep their own highlight. Keep the flat chat textures in `Media/ranks/flat`
in sync with the palette in `UI.lua`.

## 3. Icon grammar

The approved style is **painterly, three-dimensional, self-contained object illustration**: weathered hand-painted high-detail inventory art with a physically plausible silhouette. Use it consistently across all modules.

- Present a single readable main object or a tightly grouped small object cluster.
- Near-front or three-quarter view. Use a coherent warm upper-side light and controlled darker recesses. Depth comes from actual material and geometry.
- Strong shape before detail. Favor chunky proportions and an easily recognizable silhouette at 64 px. Details should survive the intended 96–128 px presentation without depending on tiny words.
- Use asymmetric character and practical wear where suitable. Rough hammered metal, jagged edges, stitching, rivets, distressed cloth, worn wood, bone and aged parchment.
- Where a badge is appropriate, use an approved original white Kraken asset as a guide. The icon should work even if the insignia is small; not every object requires it. Avoid other faction logos or copying a specific game's existing icons, models, or armor.
- Never bake the button, card, focus glow, notification count, labels or background into the image. These are separate runtime interface elements.
- Prefer distinct silhouettes between adjacent functions. Two books, two identical scrolls or two helmets in the same menu undermine rapid navigation.
- Do not put readable English text in icons. The actual title and description are localized runtime text.

## 4. Canonical War Council set

The approved reference sheet uses this reading order. The icon approval is an art decision; integration with the live card layout and in-game testing are separate work.

| Position | Visible English name | Internal concept | Approved silhouette and materials |
|---|---|---|---|
| Top 1 | War Horn | announce | Large curved weathered bone horn, iron bands, dangling crimson cloth |
| Top 2 | Rank & Roster | crew | Asymmetric war-chief helmet, taller upward horn on viewer's left with a forged iron cap, shorter horn on right with a ring, dark hammered steel, crimson Kraken standard |
| Top 3 | Rank Regulations | rules | Aged decree parchment and short iron dagger with red handle; wax seal |
| Top 4 | Guild Ledger | stats | Rough wooden military census board with role pictograms, tally marks and hanging carved bone tally tags; crimson Kraken cloth; **no abacus** |
| Bottom 1 | Warchief's Tent | guild | Crimson field command tent with dark wooden supports and small war standard |
| Bottom 2 | The Coffers | bank | Iron-bound treasure chest, partly open, gold coins and a red gem |
| Bottom 3 | Company Intelligence | intel | Tactical map on a weathered board, miniature tower, tactical markers, compass |
| Bottom 4 | Officer's Handbook | handbook | Original closed dark leather journal with iron fittings, crimson binding and white Kraken emblem (formerly proposed for Guild Ledger) |

The original round of helmet proposals, abacus, and duplicate handbook book/satchel experiments are not the canonical set. Refer to the final approved sheet.

## 5. UI composition and gamepad readability

The War Council uses a modular card grid. The illustrations should appear to **overlap and rise above the upper edge of their cards**: free silhouettes rather than square framed inventory slots. The icons must remain independent of the card background.

- Card backgrounds: quiet dark surfaces, restrained contrast, fine weathered metallic edge.
- Leave an icon overhang zone and enough row/header spacing so adjacent rows, notification badges and window emblems never intersect.
- Titles: warm ivory / gold-toned text with strong contrast; no rasterized titles. Allow localized labels to wrap or fit, rather than overlap.
- Secondary text: readable warm muted neutral. Keep notices and alerts separate.
- Controller focus: clearly visible selected-card border, glow or highlight; do not rely only on color. Mouse hover and keyboard/controller focus must not change icon position or scale enough to cause overlap.
- State, notification and sync animation are runtime effects, not part of the art file. Use a visible progress/indeterminate state for long operations; never imply successful verification before it is known.
- Keep existing action semantics and localization independent from the artwork.

For future Warcrest Forge families: use separate silhouette/body, border, guild tabard emblem, shading/highlight, optional rivet/details and lettering layers. Guild emblem and colors should be supplied by the relevant guild identity; no hard-coded Blacktide emblem in a generic template. Houses/Clans are a future scope, not implied to be available in the current release.

## 6. Reusable AI art prompt

Attach the canonical reference sheet. If a new icon must use the exact guild insignia, also attach the approved emblem art. Replace only the bracketed fields.

```text
Create one original standalone RPG inventory illustration for Blacktide,
a Horde-aligned dark fantasy military roleplaying Company.

Function: [ENGLISH FEATURE NAME AND PURPOSE].
Main subject: [ONE CLEAR OBJECT OR SMALL COHERENT OBJECT GROUP].
Distinct silhouette: [SHAPE AND FEATURE THAT DISTINGUISH IT FROM EXISTING ICONS].

Match the attached approved Blacktide War Council art direction:
rugged painterly dark military fantasy, weathered blackened hammered iron,
aged warm bronze fittings, crimson and oxblood cloth/leather, rough wood,
bone/ivory and aged parchment when appropriate. Near-front or three-quarter
view; coherent warm directional light; chunky legible proportions, convincing
material depth, scratches, rivets and stitching used selectively. If the
design requires a guild insignia, use the approved original white Kraken
reference on dark/crimson material; do not invent or repurpose other faction
logos.

Strong readable silhouette, instantly recognizable at 64 pixels, consistent
scale with the reference set. Fully independent illustration, centered on a
square transparent RGBA canvas with 8–12% generous clear margin, all extremities
inside the canvas. No floor, scenery, background, card, decorative square
frame, UI, lettering, watermark, or numbers. No shadows outside silhouette.
Generate original artwork; do not reproduce existing game assets.
```

**Negative direction:** no generic glossy vector icon, flat monochrome pictogram, cartoon sticker, gold-and-blue knightly order armor, excessive shiny gilding, photorealistic studio background, text labels, maritime theme unless genuinely necessary for the function, or copied proprietary artwork.

For a concept sheet, request distinct objects in a clearly separated regular grid with generous margins, no overlaps, no headings, and explicit reading order. Prefer generating individual icons once a concept has been selected. Reuse the approved references rather than relying on the word “Horde” by itself.

## 7. Technical asset handoff

| Parameter | Standard |
|---|---|
| Source master | Transparent PNG, ideally at least 512 × 512 or higher |
| In-game card illustration | 256 × 256 TGA, 32-bit RGBA, power-of-two dimensions |
| Visible margins | Approximately 8–12% where practical; no cropped silhouette |
| Alpha | Genuine transparency, no baked black rectangle or checkerboard |
| Resampling | Maintain aspect ratio; never stretch the subject |
| Filenames | Stable descriptive English identifiers, lower camel case; no spaces |
| Runtime paths | Keep in-game assets under the existing addon Media hierarchy; preserve legacy path compatibility when replacing assets |
| Source references | Store under `docs/visual-reference/` or `Art/`; not in the production TOC |
| Review | Check at intended card size, 64 px, gamepad focus and different guild themes |

The supplied reference sheet is a consolidated PNG derived from approved art. It is intended for generation consistency; actual runtime TGA files should be exported independently with alpha and validated in the game client. No changes to authorization, document signing, or any gameplay mechanism are implied by this guide.

## 8. Dynamic guild-color art (mandatory for new themed icons)

Each themed icon is one illustration exported as two perfectly registered
transparent RGBA textures, not two independently generated illustrations.

- `featureName.tga` — **Base / no fill**: original colors for the fixed
  materials (iron, bronze, wood, ivory, parchment, gold and the white
  insignia). The replaceable accent area is reserved for the second layer.
- `featureNameFill.tga` — **Fill**: only the replaceable accent (cloth,
  leather, wax, small colored markers or a gem as appropriate), with neutral
  grayscale highlights and shadows and alpha everywhere else.
- One chosen guild RGB color is applied to the fill at runtime with
  `SetVertexColor`. Do not tint the base or the entire illustration. No
  separate images for each guild, palette choice or color combination.
- Both exports must use exactly the same 256 × 256 canvas, scale, position,
  silhouette and alpha registration. Composite coverage must match the
  approved master; avoid halos, seams, clipped contours and tinted insignia.
- Generate/approve the full-color master once; derive the registered base
  and grayscale fill from that same master. Do not ask an AI to redraw
  the second pass: even small shifts cause doubled outlines.
- Test against Sanguine (`#A65C4E`, Blacktide), Tidesage
  (`#48C7AD`, The Tide Rises), and a light palette choice such as Argentum
  (`#D5F5FF`). The artwork follows the guild's selected color or tabard
  fallback and refreshes with the existing theme. The white Kraken remains
  fixed; heraldry customization is a separate feature.

For future AI art prompts, append:

```text
Design exactly one independently tintable accent material/color family.
Reserve it for the same crimson cloth, leather, wax or colored details
throughout the illustration. Keep all metal, bone, gold, parchment,
white insignia and background transparency fixed. Use distinct borders
and material transitions so the accent can be extracted from the master
as a registered grayscale alpha layer. Preserve shading, wear, highlights
and silhouette. Do not generate a separate alternate-color drawing.
```

[War Council — original, Sanguine and Tidesage comparison](visual-reference/war-council-themes.jpg).

The eight current masks were extracted from the approved full-color TGAs in
commit `8c9a3d2`. To reproduce the exports from those masters in a separate
directory, run `python development/war_council_layers.py SOURCE OUTPUT --preview PREVIEW.png`
(Pillow and NumPy required). The generator is development-only. Future
icons should use their own approved semantic masks rather than these
eight hard-coded regions.

## 9. Registered dynamic heraldry (pilot)

For illustrations bearing a guild emblem, reserve a material surface free
of any baked insignia. The base/fill pair remains separate. The actual guild
emblem is a third logical layer, with a fine adaptive outline, offset thread
shadow and highlight, and local brightness to suggest raised stitching.

- Supply normalized or 256-canvas surface geometry: a quad for rigid
  objects, a small number of shared-edge strips for folded cloth.
- Keep the silhouette, fixed materials and fill alignment unchanged.
- Tint only the emblem with its tabard emblem color, independently of the
  officer-selected fill color. Never invent a different guild's insignia.
- Use small local contrast outlines, not a heavy luminous border. Preserve
  the badge silhouette and allow a light edge on dark embroidery.
- The renderer uses the local player's game-provided tabard style and
  color. No dispatch, permissions, signing, or saved-variable changes.
  If tabard data is missing or invalid, leave the surface blank. When
  vertex offsets are unavailable, use a smaller flat emblem in the
  reserved surface. No displacements or custom shaders are assumed.
- The first pilot is Warchief's Tent (three strips) and Officer's Handbook
  (one perspective quad). Original full-color icons stay available as
  reference; the two pilot cards use their clean `Heraldry.tga` and
  `HeraldryFill.tga` variants. The other six are unchanged pending review.
- Generate clean surfaces from the original masters with
  `python development/heraldry_icon_assets.py SOURCE OUTPUT`
  (Pillow, NumPy and SciPy). For new artwork, render the base without an
  insignia from the start and author the surface geometry explicitly.
- [Pilot visual comparison](visual-reference/war-council-heraldry-pilot.jpg)
  uses representative local pin emblems, not a captured game tabard.
  Confirm exact tabard appearance, seams, contrast, and frame performance
  in the real WoW Forever client before expanding the renderer to Houses.

## 10. The Campfire — approved eight-icon set

[Approved master sheet](visual-reference/campfire-approved.png) ·
[Original, Sanguine, Tidesage and Argentum comparison](visual-reference/campfire-themes.jpg).

The Campfire is the social and roleplay hub of the Horde-aligned Company.
Keep the same rugged field-camp art direction as War Council. The four
implemented sections use their **existing official localized names** from
`Locale.lua` and share the layered-art grid renderer; the other four icon
pairs are prepared for future features, not exposed as working cards.

| Order | English name | Art basename | Status |
|---|---|---|---|
| 1 | Bounty Board | bountyBoard | Active; Se Busca in Spanish |
| 2 | Musters | musters | Active when supported/enabled; Levas in Spanish |
| 3 | Top Donors | topDonors | Active; Mayores Donantes in Spanish |
| 4 | Deeds | companyChronicles | Active; Hazañas in Spanish, open field chronicle |
| 5 | The Game Pit | gamePit | Future; original cards, ivory d20 and d6 |
| 6 | Company Honors | companyHonors | Future; dark medal with blank heraldry surface |
| 7 | Training Grounds | trainingGrounds | Future; sparring dummy |
| 8 | Field Contracts | fieldContracts | Future; leather dispatch satchel |

Future names are proposals until those features are implemented. Preserve
the nomenclature tests and the Company/Guild/Clans distinction; do not
reintroduce Voyages as a visible label. Internal identifiers remain unchanged.

All eight pairs in `Media/campfire` follow the Base/Fill convention in §8.
The medal's blank heraldry surface is reserved but not yet bound to a
live tabard. To reproduce the approved textures and preview:

```sh
python development/campfire_layers.py docs/visual-reference/campfire-approved.png Media/campfire --preview campfire-preview.png
```

The generator requires Pillow, NumPy and SciPy. It segments the eight
independent alpha silhouettes, registers the handcrafted accent regions to
the same 256px canvas, and checks grayscale fill, alpha composition and
preservation of non-accent pixels. Smoke checks cover the three current
cards, tint refresh, activation, and disabled/coming-soon states. Real
client visual and interaction validation remains required.

## 11. Acceptance checklist

- [ ] Matches the approved materials, palette, lighting and illustrated depth.
- [ ] Can be recognized without its text at small size.
- [ ] Distinct from other icons in the same window.
- [ ] Correct standalone silhouette; clean, genuinely transparent margins.
- [ ] Uses original insignia/art and does not copy proprietary game assets.
- [ ] Base and grayscale fill are registered, with no unintended tint on fixed materials.
- [ ] Looks coherent with both guild themes and under mouse/gamepad focus.
- [ ] Verified in the actual game client before marking integration complete.

**The Tide is Rising.**


## War Council verification seal

The approved seal is a jagged forged-metal medallion bearing the gold lettering
**WAR COUNCIL / VERIFIED OFFICER** and an angular gold check. Unlike navigation
icons, this fixed inscription is a deliberate, approved exception to the
no-lettering convention. The source master is `Art/VerifiedSeal.png`; its
registered runtime pair is `Media/VerifiedSeal.tga` and
`Media/VerifiedSealFill.tga`. Only the metal substrate receives the sender
guild's banner color; the gold lettering and check remain fixed. Its existing
stamp animation and authentication gate are retained. It never appears on an
unverified announcement.

## Bounty Board — open warrant

The list's right-hand preview and expanded order share the original blank
open parchment (`Art/bountyOpenScroll.png`, runtime
`Media/bountyOpenScroll.tga`, 512 × 512 RGBA). The nine-slice layout in
`Roleplay.lua` preserves roller ends and the crimson bookmark, rather than
stretching them with the central sheet. Parchment and ribbon stay fixed;
target class colors, portraits, bounty text and rewards remain live data.
Long reasons and payment details scroll within the sheet, independently of
the action buttons. The older pinned cards remain in grid mode.

### Writing a Kill Order

The create/edit window uses the same nine-slice parchment as the Bounty Board.
Its fields are grouped into target identity (including last sighting), the
order itself and its reward. A local-only draft displays the roleplay or
character name in class color, the available likeness, identity and reward.
User-entered markup is escaped in the draft. The multiline reason has a
bounded scrolling viewport; submit/cancel and validation feedback remain
outside the artwork. The shared window chrome retains the guild theme, while
the parchment and crimson ribbon remain fixed. Posting rules and network
messages are unchanged.

## Role indicators

Tank, DPS, Healer and Hybrid use the approved compact four-icon set in
`Art/roles/role-icons-compact-proposal.png`. The detailed originals in
`Art/roles/role-icons-detailed.png` are preserved for larger illustrations;
they are not used at roster size. The runtime textures are 64 × 64 RGBA TGA
in `Media/roles`, with independent transparent margins. Blue shield, scarlet
sword, green cross and gold winged shield/vertical sword are fixed semantic
colors, not a guild-tinted fill. The compact variants use broad color areas,
simplified silhouettes and brighter bevels, with no baked ambient glow.
Rebuild or check the exports with `python development/role_icon_assets.py`
or its `--check` option (Pillow, NumPy and SciPy); it checks the presence of
each semantic hue at 16px. The role API and file names are unchanged.

## Deeds — campaign journal

The left-hand page holds the chronicle index. The right-hand page pairs
ink on aged parchment with native maps and creature cards. Two regions
can alternate sides alongside their respective passages. Titles use the
website's Cinzel and the journal text uses EB Garamond Italic (with native
Skurri as the fallback; retain the localized client font for non-Latin scripts
or when Skurri cannot load). The right stick scrolls the index without selecting a different
entry. D-pad Left selects the index, Right or A reads, LB/RB turn pages.
The page transition is a short reversible paper sweep, not a 3D mesh; data
changes and trust failures remain immediate. Native map tiles sit on a separate
paper clipping with two translucent adhesive strips and a small shadow.
Original deterministic textures are generated by `development/deeds_art.py`
and bundled under `Media/deeds`. No outside images, font downloads or
document-controlled paths are used at runtime. Native model rendering,
readability and actual animation appearance still need in-client review.

## Legacy nautical artwork retirement

The active top-level Horde icons are unchanged visually; their file names
now match the current UI (`warCouncil`, `roster`, `campfire`, `workshop`,
`settings`). Retired nautical tab assets, old Quarterdeck cards and unused
backgrounds are no longer packaged. Musters uses the approved calendar
Base/Fill pair in both the hub and the detail view. Bounty notifications use
the approved Campfire warrant with fixed posted/claimed badges, generated
by `development/notification_art.py`. These badges indicate notification
type only, not verification. Keep the guild Kraken emblems and map pins:
they are heraldry, not legacy nautical navigation.

## Spoils of War — approved artwork

The illustrated raid-points entry uses a captured axe, battle-worn steel
cuirass, bronze fittings, a small tally slip and a single rough crimson
cloth knot. No gold or chest silhouette: distinguish raid loot from The
Coffers and Top Donors. The original transparent master is
`Art/spoilsOfWar.png`; `python development/spoils_art.py` exports the
registered 256px Base/Fill pair in `Media/spoils` and the
[theme comparison](visual-reference/spoils-of-war-themes.jpg).
The fabric follows the chosen guild accent; the steel, leather, bronze
and tally slip retain their original colors. The artwork sits on the existing
Settings action and in the ledger header; no new access path or authority.
