# The channel without an officer online

## The problem

The shared chat between the guilds of the Fleet travels on the private Armada
channel. A member's addon needs that channel's name and password before it can
send or read anything.

Until now those details reached a member in two ways only:

1. An officer set or changed the channel while the member was online.
2. At login the member's addon asked (`KQ`), and an officer online in the
   member's own guild answered by whisper (`CK`).

And they reached the other guild only when an officer there typed them in
(`/bt channel show` on one side, `/bt channel set` on the other).

So a member who logged in with no officer of their guild online had no shared
chat, and a guild had none at all until one of its officers copied the details
across by hand.

## The solution

Two additions, both in `Network.lua` ("Without an officer online"). Officers
keep working exactly as before.

### 1. Guildmates answer too

A member whose addon heard the channel **from an officer** answers a
guildmate's `KQ` with a new message on the guild channel:

    CKM rev name password

- Members wait a little longer than officers (3 to 15 seconds), and stay quiet
  if an officer told the guild meanwhile or three guildmates already answered.
- The asker takes the details only when **three different guildmates on the
  game's roster** sent the same name, password and revision within 15 minutes.
- A revision more than 5 minutes ahead of the clock is refused.
- Members can never clear the channel.

Details taken this way are marked `crew = true`.

### 2. The channel crosses the Fleet with the player

The addon's saved data is shared by every character of a game account. At
login, if another guild of the Fleet has newer details that this account heard
from an officer there:

- an **officer** of this guild publishes them to the guild, as
  `/bt channel set` would;
- a **member** uses them, and offers them to the guildmates as one voice
  (`CKM`).

Most members of The Tide Rises have a character in Blacktide, so three voices
are normally found quickly, and one officer logging in on an alt is enough to
settle it for the whole guild.

## Why three, and what keeps it honest

The guild channel only delivers messages from guild members, and every member
is entitled to the channel anyway, so answering there gives nothing away. The
risk is the other direction: a member with a modified addon sending invented
details to pull guildmates onto another channel.

- One or two voices set nothing.
- **Only first-hand details are passed on.** A member who got the channel from
  guildmates (`crew`) does not answer requests with it. A wrong channel
  accepted by one member therefore cannot spread by itself.
- **An officer's word always wins**: a `CK` from an officer replaces crew
  details even at the same revision.
- Each guildmate has one voice at a time and a small budget of messages.

What remains: three members acting together, with modified addons, can move a
guildmate who logs in while no officer is online. The next officer message
corrects it.

## Compatibility

- Older versions have no `CKM` handler and ignore it. Their members still get
  the channel from officers, as before.
- Officers on older versions keep answering by whisper.
- No saved data is migrated. Existing channel records have no `crew` mark and
  count as first-hand, which is true: until now only officers issued them.

## Tests

`tests/run.lua` loads `Network.lua` and covers: voices needed, repeated and
conflicting voices, non-roster and whispered voices, the revision limit, the
officer's word winning, when a member answers and when it stays quiet, and
carrying the channel between Fleet guilds as an officer and as a member.

## Not included

- Changing the channel automatically when someone leaves a guild.
- Any change to who may set the channel.
