# Football Manager

A native macOS football management game (SwiftUI). Two divisions, a full season calendar, a minute-by-minute match engine with a **2D and 3D live match view**, transfers, sponsorship negotiation, finances, board, staff, scouting, youth, training and multi-season careers with save/load.

![Competitions](Screenshots/R_Competitions.png)
![Live match](Screenshots/R_Match2D.png)
![3D crowd view](Screenshots/R3D_crowd_endzone.png)

## Install (macOS 14 Sonoma or newer, Apple silicon or Intel)

1. Download **FootballManager-0.0.11-macOS.zip** from the [latest release](../../releases/latest) and unzip it.
2. Drag **FootballManager.app** into your **Applications** folder.
3. The app is ad-hoc signed (not notarised). The first time, **right-click the app → Open → Open**. If macOS still blocks it:
   ```bash
   xattr -dr com.apple.quarantine /Applications/FootballManager.app
   ```
4. *(Optional, recommended)* fetch player photos and club crests (about 20 MB, needs Python 3 and internet):
   ```bash
   git clone <this repo> && cd football-manager
   python3 tools/fetch_assets.py
   ```
   Photos go to `~/Library/Application Support/FootballManager/Photos`, crests to `.../Logos`. Without them the game uses drawn avatars and crests.

## Playing

1. **New Career** → choose *Real clubs & players* (Premier League + Championship, squads as of 30 Nov 2026) or turn it off for a fictional world (8–20 clubs per division, any start season, all random).
2. Pick a club, then press **Continue** (⌘↩) to advance to your next match, **1 Day** (⌘D), or **Go to…** a date. **Pause** with ⌘. ; save with ⌘S. Sidebar sections are on ⌘1–⌘9.
3. **Matchday:** review the preview, give a team talk, then *Start match* (watch), or *Quick simulate*. In the live view switch **2D / 3D**, pick a camera (Broadcast, Behind goal, Tactical, Free orbit) and use the expand button for full screen. Change mentality, pressing, tempo and make substitutions at any time; the game pauses at half-time. After the match, give a press conference.
4. **Squad / Tactics:** drag players onto the pitch, set formation, style and instructions. Right-click a slot to change the role or give an individual instruction.
5. **Transfers:** search the database, bid (fee, instalments, bonus, exchange or loan), then negotiate the player's terms. AI clubs bid for your players too.
6. **Finances, Sponsorships, Club:** budgets, income/expense charts, sponsor negotiations, ticket prices and facility upgrades.
7. Succeed and bigger clubs will send **job offers** at the end of the season.
8. Your board judges results *and* finances. Poor results or debt lower its confidence, and you can be sacked.

**Every decision has consequences that scale with how big it is**: demoting your best player upsets him far more than a fringe player, selling a star hurts squad morale and fans, big tactical changes cost team chemistry, overpriced tickets cut attendance and fan mood.

### Saves and settings
Saves live in `~/Library/Application Support/FootballManager/Saves` (multiple careers + autosave). Settings (appearance, currency, date format, difficulty, match speed, autosave) are on the Settings screen.

## Broadcast graphics & career stats
Cards, substitutions, injuries and missed penalties pop up as broadcast-style banners in the 3D view alongside the goal card. **History → Manager career** tracks your matches, W-D-L, win rate, goals, titles, promotions and sackings across clubs.

## Photographic lighting & pitch
`fetch_assets.py` also downloads a CC0 night HDRI and real grass scans (Poly Haven) used for reflections, ambient light and blade-level pitch detail.

## The 3D match scene
A floodlit stadium with a seated crowd that bobs, rolls a wave and jumps on goals, waving fan flags, camera flashes and flares; the **referee** who follows play, two **assistant referees** tracking the offside line (the flag goes up on offside), both **managers** pacing the technical areas, **dugouts** with seated substitutes and warming-up subs jogging the touchline, corner flags and markings. Cameras: Broadcast, Behind goal, Touchline (shows benches), Tactical, Free orbit.

## Realistic 3D players
`python3 tools/fetch_assets.py` also downloads `avatar.glb` (the open Ready Player Me sample human: real face, eyes, hands, skin tones) which the game skins and dresses in each club's kit (jersey with the club's pattern, shirt number and surname, shorts, socks, boots). Skin tone, hair colour and beard follow each player. Without it the game uses simpler built-in figures.

## Realistic 3D movement (motion capture)
`python3 tools/fetch_assets.py` also downloads `mocap.glb` (Mixamo X Bot idle/walk/run clips, via the three.js examples repo; Adobe/Mixamo terms, personal use). The game reads the skeleton animation itself and retargets it onto every player's legs, arms and spine, so running, walking and standing look like captured human movement. Without it the built-in procedural gait is used.

## Optional: your own motion-captured 3D characters
The built-in 3D players are procedural. For genuinely human-looking characters and mocap movement, drop files into `~/Library/Application Support/FootballManager/Models/` (restart the match):
1. On [mixamo.com](https://www.mixamo.com) (free Adobe account) pick a character and download it as **Collada (.dae), With Skin** → save as `player.dae`.
2. Download these animations as **Collada (.dae), Without Skin** and save with exactly these names: `idle`, `walk`, `jog`, `run`, `kick`, `celebrate` (and optionally `dive`) — e.g. "Soccer Idle", "Walking", "Jogging", "Running", "Soccer Kick/Pass", "Victory". 
The game scales the character to height, tints it in the club's kit colours and switches clips by speed. Without these files it uses the procedural players. *(This loader is implemented but I could not test it with real Mixamo files.)*

## What is real, and what isn't
In *Real clubs* mode, **real**: club names, stadiums and capacities, founding years, ~1,350 players' names, birth dates, nationalities, positions and photos (Wikidata / Wikimedia Commons, snapshot 30 Nov 2026). **Estimated or generated**: player ratings and attributes (no free source exists), staff, sponsors, owners, managers, and clearly-labelled academy filler players where a squad on Wikidata is incomplete. Avatars/3D faces are stylised approximations unless a photo is present. For your own roster, drop a `players.csv` into `~/Library/Application Support/FootballManager/Database/`:
`Name,Nationality,Position,BirthYear,Overall,Potential[,skin,hairStyle,hairColor,beard]`.

For private, non-commercial use. Club and player names/images belong to their owners.

## Build from source
```bash
brew install xcodegen
xcodegen generate
open FootballManager.xcodeproj          # Run, or:
xcodebuild -scheme FootballManager -destination 'platform=macOS' -configuration Release build
xcodebuild -scheme FootballManager -destination 'platform=macOS' test          # 18 tests
<built app>/Contents/MacOS/FootballManager --selftest 3                         # headless 3-season check
```
Layout: `Models/` · `Engine/` (match, finance, transfers, board, AI, decisions) · `Persistence/` · `Store/` · `UI/` · `tools/` · `Tests/`.
