# Rooster: feature spec

An iPhone alarm that only stops when you finish an objective. The features follow
"Rush: Wake Up Alarm" 1.4.1 as its App Store page describes them (read 2026-12-30).
Name, logo, sounds, pictures, wording and code are our own. Nothing is copied from Rush.

Needs iOS 26 (Apple's AlarmKit), same as Rush.

| Rush | Rooster | How |
|---|---|---|
| Rings when locked, silent, app closed | Yes | AlarmKit |
| Stops only when the objective is done | Yes, by ringing again | iOS always shows its own Stop button. After Stop the app opens, and backup alarms keep firing until the objective is done |
| Force quit does not help | Yes | Backup alarms are held by iOS, not by the app |
| Math problems: easy, medium, hard | Yes | |
| Type a phrase, exactly | Yes | Pasting is refused |
| Whack a mole | Yes | |
| Make your bed (photo) | Yes, simpler | Compared with your own photo of the made bed |
| See the sky (photo) | Yes | Apple's on-device picture recognition |
| Feel the grass (photo) | Yes | same |
| Scavenger hunt (photo) | Yes | same, random household object |
| Toilet scan (photo) | Yes | same |
| Push-ups, jumping jacks, squats | Yes | 15 seconds on camera, body tracking counts real reps |
| Dance to a track | Yes | Own tracks, camera checks you keep moving |
| "14+ objectives" (12 are named) | 14 | Ours: Walk it off (steps), Scan a barcode |
| Photo of a screen is refused | Partly | Refused when a screen is recognised in the picture |
| Stack objectives | Yes | |
| Preview an objective | Yes | |
| Follow-up ring after 10 minutes | Yes | |
| Block apps after waking | **No** | Apple only allows it on paid developer accounts |
| 55+ sounds | 56 | All generated for this app |
| Calendar, streaks, awards, analytics | Yes | |
| My Pledge | Yes | Signed with a finger |
| Subscription | None | |

## Added on purpose
- **Can't do this one:** swaps a camera, motion or typing objective for ten hard math problems, so a
  broken camera or an injury can never leave you with an alarm you cannot stop.
- **Test ring:** rings in 15 seconds, to try it before trusting it.
- Everything stays on the phone. No photo is saved, except the one reference photo of the made bed.

## How the re-ringing works
1. Each alarm is one repeating (or one-time) system alarm.
2. The next ring also gets backups 5, 10, 20 and 30 minutes later. Not sooner: developers report that iOS mutes
   an alarm that is still ringing when the same app's next one comes due.
3. Tapping Stop opens the app and sets new backups 1, 6, 12, 20 and 30 minutes from that moment.
4. While the objective is open the app plays the sound itself and keeps moving the chain ahead of
   itself. If the app is killed, the chain simply rings.
5. Only finishing every objective removes the chain. After two hours the morning counts as missed.
