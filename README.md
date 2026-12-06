# Blacktide

![BBG Blacktide](.previews/BBG-Blacktide-GitHub.png)

**EN** · [ES](#español)

> **Development branch — Armada Security:** This branch plans the Blacktide Security Trust restructuring. See the [bilingual project overview](docs/ARMADA-SECURITY-PLAN.md). The security framework remains planned; this branch uses the guild’s new terminology.

Official addon of the **Blacktide** guild (Big Billy Games community) for WoW *Forever* (RPPVP).

## Features
- **Crest in chat and speech bubbles** when a sentence has `Blacktide` / `Black Tide` (logo right after the word) or `Tide` + `Rise/Rises/Rising/Risen` (logo at the end of the sentence): *"The Tide is Rising"*, *"For the Blacktide"*. Size: Normal / Large / Huge.
- **Login banner** "THE TIDE IS RISING" · "Welcome back, *Name*" + guild message of the day. Same banner for milestones and officer announcements.
- **Roster** tab: role filters (Tank / Healer / DPS / Hybrid), class filters, level range, online only, whisper / invite / view gear.
- **Professions** tab: skill bars, notes, favorites, recipes and materials shared between members.
- **The Campfire** tab with the **Bounty Board**: wanted scrolls with the target's model, auto-filled race / class / guild, rewards paid by a member or the guild bank, automatic kill detection with a guild-wide "BOUNTY CLAIMED" banner, last-seen tracking and auto bounties on players who keep killing you.
- **War Council**: War Horn announcements, Rank & Roster, Rank Regulations, Guild Ledger, Warchief's Tent and The Coffers. Blacktide and The Tide Rises share the Guild channel.
- **English / Spanish** and **full gamepad support**.

## Install
Copy the `Blacktide` folder into `World of Warcraft/_classic_beta_/Interface/AddOns/` (or download the zip from Releases).

## Commands
`/bt chat [new]` shared channel · `/bt members` Guild Members · `/bt musters [gow]` calendar · `/bt logo` chat logo · `/bt` toggle window · `/bt bounty` Bounty Board · `/bt test` test alert · `/bt emblem <text>` test logo · `/bt lang en|es` · `/bt gamepad auto|on|off` · `/bt debug` API check.

## Gamepad
D-pad: move · A: accept · B: back · X / Y: extra actions (Y = filters) · LB / RB: switch tab · right stick: page up / down.

## Release
Change `## Version` in `Blacktide.toc` (the only place the version is written) and push to `main`: GitHub Actions creates the tag `vX.Y.Z` and the release with the zip. You can also push the tag yourself (`git tag v1.2.0 && git push --tags`) or run Actions > Release > Run workflow.

---

## Español

> **Rama de desarrollo — Armada Security:** consultá el [resumen bilingüe del proyecto](docs/ARMADA-SECURITY-PLAN.md). El marco de seguridad sigue en planificación; esta rama usa la nueva terminología.
Addon oficial de la hermandad **Blacktide** (comunidad Big Billy Games) para WoW *Forever* (RPPVP).

**Funciones:** logo en chat y globos al escribir `Blacktide` / `Black Tide` o `Tide` + `Rise/Rises/Rising/Risen` en la misma oración; banner de inicio "THE TIDE IS RISING" con "Welcome back, Nombre" y el mensaje del día; pestaña Lista (roles Tank/Healer/DPS/Híbrido, clases, nivel); pestaña Profesiones; pestaña La Fogata con el Tablón de recompensas (carteles de SE BUSCA, detección de muertes y banner de recompensa cobrada); Consejo de Guerra (avisos, miembros, rangos y banco; chat compartido entre Blacktide y The Tide Rises); inglés/español y soporte completo de mando.

**Instalación:** copia la carpeta `Blacktide` en `World of Warcraft/_classic_beta_/Interface/AddOns/`.

**Comandos:** `/bt chat [new]`, `/bt members`, `/bt musters [gow]`, `/bt logo`, `/bt`, `/bt bounty`, `/bt test`, `/bt emblem <texto>`, `/bt lang en|es`, `/bt gamepad auto|on|off`, `/bt debug`.

**Mando:** cruceta mover · A aceptar · B volver · X/Y acciones (Y = filtros) · LB/RB cambiar pestaña · stick derecho página.
