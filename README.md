# Blacktide

**EN** · [ES](#español)

Official addon of the **Blacktide** guild (Big Billy Games community) for WoW *Forever* (RPPVP).

## Features
- **Crest in chat and speech bubbles** when a sentence has `Blacktide` / `Black Tide` (logo right after the word) or `Tide` + `Rise/Rises/Rising/Risen` (logo at the end of the sentence): *"The Tide is Rising"*, *"For the Blacktide"*. Size: Normal / Large / Huge.
- **Login banner** "THE TIDE IS RISING" · "Welcome back, *Name*" + guild message of the day. Same banner for milestones and officer announcements.
- **Players** tab: role filters (Tank / Healer / DPS / Hybrid), class filters, level range, online only, whisper / invite / view gear.
- **Professions** tab: skill bars, notes, favorites, recipes and materials shared between members.
- **Roleplay** tab with the **Bounty Board**: wanted scrolls with the target's model, auto-filled race / class / guild, rewards paid by a member or the guild bank, automatic kill detection with a guild-wide "BOUNTY CLAIMED" banner, last-seen tracking and auto bounties on players who keep killing you.
- **BBG Community** tab: coming soon.
- **English / Spanish** and **full gamepad support**.

## Install
Copy the `Blacktide` folder into `World of Warcraft/_classic_beta_/Interface/AddOns/` (or download the zip from Releases).

## Commands
`/bt` toggle window · `/bt bounty` Bounty Board · `/bt test` test alert · `/bt emblem <text>` test logo · `/bt lang en|es` · `/bt gamepad auto|on|off` · `/bt debug` API check.

## BBG Community setup (officers)
The community channel's name and password are not in the code. Officers set them in game:

| Command | Does |
|---|---|
| `/bt channel new` | Create a new random channel and password and send them to your guild. Use it to change the password, for example after someone leaves on bad terms. |
| `/bt channel set <name> <password>` | Use a channel another guild's officer gave you. |
| `/bt channel show` | Show the name and password (only you see them). Share them with allied officers in private only. |
| `/bt channel clear` | Remove it for the guild. |

Both guilds' officers must also add each other in the BBG Community tab. Guild chat is only shared by players who turn on **Share my guild chat** in Settings. Developer notes: [AGENTS.md](AGENTS.md).

## Gamepad
D-pad: move · A: accept · B: back · X / Y: extra actions (Y = filters) · LB / RB: switch tab · right stick: page up / down.

## Release
`git tag v0.3.0 && git push --tags` — GitHub Actions builds the zip.

---

## Español
Addon oficial de la hermandad **Blacktide** (comunidad Big Billy Games) para WoW *Forever* (RPPVP).

**Funciones:** logo en chat y globos al escribir `Blacktide` / `Black Tide` o `Tide` + `Rise/Rises/Rising/Risen` en la misma oración; banner de inicio "THE TIDE IS RISING" con "Welcome back, Nombre" y el mensaje del día; pestaña Jugadores (roles Tank/Healer/DPS/Híbrido, clases, nivel); pestaña Profesiones; pestaña Roleplay con el Tablón de recompensas (carteles de SE BUSCA, detección de muertes y banner de recompensa cobrada); pestaña BBG Community (próximamente); inglés/español y soporte completo de mando.

**Instalación:** copia la carpeta `Blacktide` en `World of Warcraft/_classic_beta_/Interface/AddOns/`.

**Comandos:** `/bt`, `/bt bounty`, `/bt test`, `/bt emblem <texto>`, `/bt lang en|es`, `/bt gamepad auto|on|off`, `/bt debug`.

**Mando:** cruceta mover · A aceptar · B volver · X/Y acciones (Y = filtros) · LB/RB cambiar pestaña · stick derecho página.
