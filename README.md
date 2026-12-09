# Blacktide

![BBG Blacktide](.previews/BBG-Blacktide-GitHub.png)

**EN** · [ES](#español)

Official addon of the **Blacktide** guild (Big Billy Games community) for WoW *Forever* (RPPVP).

## Features
- **Crest in chat and speech bubbles** when a sentence has `Blacktide` / `Black Tide` (logo right after the word) or `Tide` + `Rise/Rises/Rising/Risen` (logo at the end of the sentence): *"The Tide is Rising"*, *"For the Blacktide"*. Size: Normal / Large / Huge.
- **Login banner** "THE TIDE IS RISING" · "Welcome back, *Name*" + guild message of the day. Same banner for milestones and officer announcements.
- **Players** tab: role filters (Tank / Healer / DPS / Hybrid), class filters, level range, online only, whisper / invite / view gear.
- **Professions** tab: skill bars, notes, favorites, recipes and materials shared between members.
- **Roleplay** tab with the **Bounty Board**: wanted scrolls with the target's model, auto-filled race / class / guild, rewards paid by a member or the guild bank, automatic kill detection with a guild-wide "BOUNTY CLAIMED" banner, last-seen tracking and auto bounties on players who keep killing you.
- **Armada BBG** (BBG Community) tab: sister guilds linked from the game through a private channel: allied chat, shared bounties, a signed list of guilds and announcements. An officer approves a guild in the tab; no code change needed.
- **English / Spanish** and **full gamepad support**.

## Install
Copy the `Blacktide` folder into `World of Warcraft/_classic_beta_/Interface/AddOns/` (or download the zip from Releases).

## Commands
`/bt` toggle window · `/bt bounty` Bounty Board · `/bt test` test alert · `/bt emblem <text>` test logo · `/bt lang en|es` · `/bt gamepad auto|on|off` · `/bt debug` API check.

## Gamepad
D-pad: move · A: accept · B: back · X / Y: extra actions (Y = filters) · LB / RB: switch tab · right stick: page up / down.

## Release
Change `## Version` in `Blacktide.toc` and merge the reviewed pull request into `main`. The repository owner creates the matching tag at the reviewed main commit (for example, `git tag v1.2.3 <reviewed-main-commit>` and `git push origin refs/tags/v1.2.3`). A tag push triggers validation and tests; the Release workflow then waits for owner approval in the protected `release` environment before packaging and publishing to GitHub and CurseForge. To retry, run Actions > Release > Run workflow using the existing official tag, not a branch. Never move or reuse an official tag.

---

## Español
Addon oficial de la hermandad **Blacktide** (comunidad Big Billy Games) para WoW *Forever* (RPPVP).

**Funciones:** logo en chat y globos al escribir `Blacktide` / `Black Tide` o `Tide` + `Rise/Rises/Rising/Risen` en la misma oración; banner de inicio "THE TIDE IS RISING" con "Welcome back, Nombre" y el mensaje del día; pestaña Jugadores (roles Tank/Healer/DPS/Híbrido, clases, nivel); pestaña Profesiones; pestaña Roleplay con el Tablón de recompensas (carteles de SE BUSCA, detección de muertes y banner de recompensa cobrada); pestaña Armada BBG / BBG Community (hermandades hermanas enlazadas desde el juego: chat aliado, recompensas compartidas, lista firmada y avisos); inglés/español y soporte completo de mando.

**Instalación:** copia la carpeta `Blacktide` en `World of Warcraft/_classic_beta_/Interface/AddOns/`.

**Comandos:** `/bt`, `/bt bounty`, `/bt test`, `/bt emblem <texto>`, `/bt lang en|es`, `/bt gamepad auto|on|off`, `/bt debug`.

**Mando:** cruceta mover · A aceptar · B volver · X/Y acciones (Y = filtros) · LB/RB cambiar pestaña · stick derecho página.
