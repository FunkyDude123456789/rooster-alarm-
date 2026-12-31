# Rooster

An iPhone alarm that only stops when you finish an objective. What it does and why: [SPEC.md](SPEC.md).

Needs an iPhone on iOS 26. It is built on GitHub's Macs, because iPhone apps cannot be built on Windows.

## Getting it onto the phone
1. Put this folder in a GitHub repository. Every upload starts the build by itself (Actions tab).
2. When it is green, open the run and download **Rooster-iPhone-app**. Unzip it to get `Rooster.ipa`.
   The newest one that passed every test is also on the `results` branch.
3. On the PC install iTunes and iCloud **from apple.com**, not from the Microsoft Store, and then Sideloadly from sideloadly.io.
4. Connect the iPhone by cable, tap Trust, drag `Rooster.ipa` into Sideloadly and sign in with your Apple ID.
5. On the iPhone: Settings > General > VPN & Device Management > trust your Apple ID. Then
   Settings > Privacy & Security > Developer Mode > on. The phone restarts.
6. Open Rooster, allow alarms and the camera, and use **Ring in 15 seconds** with the phone locked.

A free Apple ID signs an app for 7 days. Renew it in Sideloadly before that. Alarms and streaks stay.

## Try these on the real phone before trusting it
- [ ] Rings when locked, on silent, and in a Focus
- [ ] **Locked, touch nothing for 6 minutes: is it still loud after the 5 minute mark?** (Reported iOS bug)
- [ ] Silenced with the side button: rings again within 5 minutes
- [ ] Tapping Stop opens the objective
- [ ] Tapping Stop and ignoring the app: rings again within about a minute
- [ ] Swiping the app away in the middle of an objective: rings again within about a minute
- [ ] Rings the next morning without the app having been opened
- [ ] Push-ups, squats and jumping jacks count correctly
- [ ] Toilet, sky, grass and bed photos are accepted, and a photo of a screen is refused

## Folders
- `Core/` the logic, with tests. No screens. `cd Core && swift test` on a Mac.
- `App/` the screens, the camera and Apple's alarm system.
- `tools/make_sounds.py`, `tools/make_icon.py` make the sounds and the icon.
