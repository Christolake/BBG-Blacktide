# BETA: verbiage cleanup (paused)

Status: **beta, unfinished.** Do not merge or release yet. This work will be resumed and this file removed when finished.

## Done
- English UI text rewritten per [Writing Style](WRITING-STYLE.md) (~240 keys); es, frCA and ptBR updated to match.
- Confirmations added: delete rule, clear queue (Filters menu), remove unchecked musters, void Rivals reports.
- The "message shortened" notice no longer shows players a red error (still logged for /bt bug).
- Relayed-chat tag localized; internal reason codes shown as plain text.
- Tests (fengari VM): no new failures vs release/1.3.12.

## Open review findings (to fix on resume)
1. "BST" still shows in bst_title, bst_accepted/rejected/inactive/unavailable, TrustRenewal `inactive`, Officers.lua "BST:" line, Trust.lua status lines (also hardcoded English). raid_points_import says "journal"; raid_crew_headers says "DKP".
2. community_not_member contradicts community_officer_help about who approves allied guilds.
3. hb_resign_b dropped "only with a modified addon".
4. gp_blizzard_bug overstates ("not caused by"); hedge it.
5. raid_session_bonus should say it spends the whole balance.
6. hb_bank_audit_b names only the gamepad button.
7. announce_confirm says "all linked guilds" even when the announcement stays in the guild (Alerts.lua RealOfficerSelf/HasSisterGuild).
8. Ranks.lua Filters "Clear Queue..." confirms even when the queue is empty.
9. Ranks.lua delete rule uses the index captured at menu open.
10. Wording consistency: Remove vs Delete muster; button casing in TrustSetup/TrustRenewal; "Add Pasted File" vs "Document added."
11. /bt bridge debug says "bridged by me".
12. fr hb_rivals_b: "Clique sur une guilde".

A partial fix pass was interrupted; some of the above may already be fixed in this commit. Re-check each.
