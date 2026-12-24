# Blacktide

![BBG Blacktide](.previews/BBG-Blacktide-GitHub.png)

**EN** · [ES](#español)

> **Company Security:** BST is enabled by default. Officers must provision the signed Company policy and both rosters before the shared channel is available. See the [bilingual project overview](docs/COMPANY-SECURITY-PLAN.md).

Official addon of the **Blacktide** guild (Big Billy Games community) for WoW *Forever* (RPPVP).

**Why Company?** I chose the name Company rather than Guild for Blacktide’s shared organization because it preserves our roleplay identity and follows the language of our official website, [bbgblacktide.com](https://bbgblacktide.com/), which describes Blacktide as a company of the living and the dead. A guild is an individual in-game guild; the Company is the organization that unites our linked guilds. Clans is reserved for future internal roleplay groups, not external guild alliances.


## Features
- **Crest in chat and speech bubbles** when a sentence has `Blacktide` / `Black Tide` (logo right after the word) or `Tide` + `Rise/Rises/Rising/Risen` (logo at the end of the sentence): *"The Tide is Rising"*, *"For the Blacktide"*. Size: Normal / Large / Huge.
- **Login banner** "THE TIDE IS RISING" · "Welcome back, *Name*" + guild message of the day. Same banner for milestones and officer announcements.
- **Roster** tab: role filters (Tank / Healer / DPS / Hybrid), class filters, level range, online only, whisper / invite / view gear.
- **Professions** tab: skill bars, notes, favorites, recipes and materials shared between members.
- **The Campfire** tab with the **Bounty Board**: wanted scrolls with the target's model, auto-filled race / class / guild, rewards paid by a member or the guild bank, automatic kill detection with a guild-wide "BOUNTY CLAIMED" banner, last-seen tracking and auto bounties on players who keep killing you.
- **War Council**: War Horn announcements, Rank & Roster, Rank Regulations, Guild Ledger, Warchief's Tent and The Coffers. Blacktide and The Tide Rises share the Company channel.
- **Dressed like the guild website** ([bbgblacktide.com](https://bbgblacktide.com/)): near-black windows with fine edges, bone headings and blood red kept to small marks, in Cinzel and EB Garamond (bundled, SIL Open Font License). Officers may change the red accent to the guild colour; players can choose fonts in Settings. See [skin development](docs/SKINS.md).
- **English / Spanish** and **full gamepad support**.

## Install
Copy the `Blacktide` folder into `World of Warcraft/_classic_beta_/Interface/AddOns/` (or download the zip from Releases).

## Commands
`/bt chat [new]` shared channel · `/bt members` Company Members · `/bt musters [gow]` calendar · `/bt logo` chat logo · `/bt` toggle window · `/bt bounty` Bounty Board · `/bt claims` submit or review external kills · `/bt sos` call for help after three PvP deaths in five minutes · `/bt vc` Discord voice preferences and group invitations · `/bt warband` find a group · `/bt records` Guild Records · `/bt test` test alert · `/bt emblem <text>` test logo · `/bt lang en|es` · `/bt gamepad auto|on|off` · `/bt debug` API check.

## Gamepad
D-pad: move · A: accept · B: back · X / Y: extra actions (Y = filters) · LB / RB: switch tab · right stick: page up / down.

## Release
Change `## Version` in `Blacktide.toc` and merge the reviewed pull request into `main`. The repository owner creates the matching tag at the reviewed main commit (for example, `git tag v1.2.3 <reviewed-main-commit>` and `git push origin refs/tags/v1.2.3`). A tag push triggers validation and tests; the Release workflow then waits for owner approval in the protected `release` environment before packaging and publishing to GitHub and CurseForge. To retry, run Actions > Release > Run workflow using the existing official tag, not a branch. Never move or reuse an official tag.

---

## Español

**¿Por qué Compañía?** Elegí Company en lugar de Guild para nuestra organización compartida porque mantiene nuestra identidad de roleplay y respeta el lenguaje de nuestra [web oficial](https://bbgblacktide.com/), que presenta a Blacktide como una compañía de vivos y muertos. Cada hermandad es una entidad del juego; la Compañía une a las hermandades vinculadas. Reservamos Clanes para futuras agrupaciones internas de rol, no para alianzas externas.

> **Company Security:** BST está activado por defecto. Los oficiales deben importar la política firmada y ambos rosters antes de habilitar el canal compartido. Consultá el [resumen bilingüe del proyecto](docs/COMPANY-SECURITY-PLAN.md).
Addon oficial de la hermandad **Blacktide** (comunidad Big Billy Games) para WoW *Forever* (RPPVP).

**Funciones:** logo en chat y globos al escribir `Blacktide` / `Black Tide` o `Tide` + `Rise/Rises/Rising/Risen` en la misma oración; banner de inicio "THE TIDE IS RISING" con "Welcome back, Nombre" y el mensaje del día; pestaña Lista (roles Tank/Healer/DPS/Híbrido, clases, nivel); pestaña Profesiones; pestaña La Fogata con el Tablón de recompensas (carteles de SE BUSCA, detección de muertes y banner de recompensa cobrada); Consejo de Guerra (avisos, miembros, rangos y banco; chat compartido entre Blacktide y The Tide Rises); ventanas con el aspecto de la web de la hermandad (fondo casi negro, títulos en hueso y rojo sangre como acento; fuentes Cinzel y EB Garamond, o las del juego); inglés/español y soporte completo de mando.

**Instalación:** copia la carpeta `Blacktide` en `World of Warcraft/_classic_beta_/Interface/AddOns/`.

**Comandos:** `/bt chat [new]`, `/bt members`, `/bt musters [gow]`, `/bt logo`, `/bt`, `/bt bounty`, `/bt claims`, `/bt sos`, `/bt warband`, `/bt vc`, `/bt records`, `/bt test`, `/bt emblem <texto>`, `/bt lang en|es`, `/bt gamepad auto|on|off`, `/bt debug`.

**Mando:** cruceta mover · A aceptar · B volver · X/Y acciones (Y = filtros) · LB/RB cambiar pestaña · stick derecho página.
