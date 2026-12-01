<p align="center"><img src="docs/logo.png" width="128" alt="Football Manager logo"></p>

# Football Manager

A native macOS football management game (SwiftUI). Real clubs from England, Spain, Germany, Italy and France (two divisions each, squads as of June 2026), a full season calendar, a minute-by-minute match engine with a live 2D match view, transfers, sponsorship negotiation, finances, board, staff, scouting, youth, training and multi-season careers with save/load.

![Competitions](Screenshots/R_Competitions.png)
![Live match](Screenshots/R_Match2D.png)

## Install (macOS 14 Sonoma or newer)

1. Download **FootballManager-0.0.16-macOS.zip** from the [latest release](../../releases/latest) and unzip it.
2. Drag **FootballManager.app** into **Applications**.
3. The app is ad-hoc signed (not notarised). First launch: **right-click the app → Open → Open**. If macOS still blocks it:
   ```bash
   xattr -dr com.apple.quarantine /Applications/FootballManager.app
   ```
4. *(Optional)* download player photos and club crests (about 20 MB, needs Python 3 and internet):
   ```bash
   git clone <this repo> && cd football-manager
   python3 tools/fetch_assets.py
   ```
   They go to `~/Library/Application Support/FootballManager/{Photos,Logos}`. Without them the game shows drawn avatars and crests.

## Playing

1. **New Career** → *Real clubs & players*, then pick a league pair (Premier League + Championship, La Liga + Segunda, Bundesliga + 2. Bundesliga, Serie A + Serie B, Ligue 1 + Ligue 2). Your career starts on 1 June 2026 with the summer window open. Clubs in the other four countries are an active transfer market (buy from and sell abroad). Or a fictional world (8–20 clubs per division, any start season).
2. **Continue** (⌘↩) advances to your next match, **1 Day** (⌘D), or **Go to…** a date. Pause ⌘. · Save ⌘S · sidebar sections ⌘1–⌘9. **Fixtures → Key dates** shows windows, deadlines and renewals.
3. **Matchday:** preview, team talk, then watch (2D pitch with live commentary, stats, banners for cards/subs/injuries) or quick-sim. Change mentality, pressing, tempo and make substitutions any time; the game pauses at half-time. Press conference afterwards.
4. **Tactics screen**
   - Pick from 12 preset formations on a visual picker, or press **Edit shape** and drag any position to build your own (tap a position to cycle its role). Higher positions attack more and defend less in the match engine.
   - Changing formation keeps your chosen players and re-seats them; every slot shows how well its player fits (green / amber / red).
   - **Shape analysis** shows structure, XI rating, defence/midfield/attack strength and warnings (no keeper, empty slots, injured players, out-of-position players).
   - Save custom shapes under *My formations*. Choose a **captain** and **penalty taker**. The **assistant manager** suggests an approach based on your next opponent.
5. **Transfers, Finances, Sponsorships, Club:** bids with instalments/bonuses/loans, personal terms, budgets and charts, sponsor negotiation, ticket prices and facility upgrades.
6. Your board judges results *and* finances. Succeed and bigger clubs send **job offers**; **History → Manager career** tracks your record.

**Decisions have consequences that scale with their size**: demoting your best player upsets him far more than a fringe player, selling a star hurts squad morale and fans, big tactical changes cost team chemistry, overpriced tickets cut attendance and fan mood.

### Saves and settings
Saves live in `~/Library/Application Support/FootballManager/Saves` (multiple careers + autosave). Older saves from earlier versions are upgraded automatically when loaded.

## What is real, and what isn't
In *Real clubs* mode, **real** (from Transfermarkt, cross-checked against ESPN, Wikipedia/Wikidata and web searches): all 198 clubs and their 2026-27 league placement (full divisions), stadiums/capacities, players' names, birth dates, nationalities, **exact positions** (Centre-Back, Left Winger, Defensive Midfield, ...), market values, photos and crests, the **head coach** of every club, and real **backroom staff** (assistants, goalkeeping/fitness coaches, scouts, physios, academy heads) plus owners/presidents.
**Estimated**: player ratings. No free source publishes real FIFA/FM-style ratings, so each rating is derived from the player's Transfermarkt market value (shifted for age and position), with a built-in list of ~250 well-known stars rated by hand. Treat ratings as informed estimates, not official values.
**Generated placeholders**: sponsors, staff roles a club does not list, free-agent staff, in-season youth intakes, and labelled academy filler players where a squad is thin. Data is a snapshot taken in December 2026, so a few coaches/players reflect moves made after the 1 June 2026 start date. Clubs abroad only carry real players.
For your own roster, add `~/Library/Application Support/FootballManager/Database/players.csv`:
`Name,Nationality,Position,BirthYear,Overall,Potential[,skin,hairStyle,hairColor,beard]`.

**Match engine:** calibrated against top-flight averages (≈2.7 goals, 25 shots, 8.5 on target, 10 corners, 3.6 yellows per game; run `FootballManager --simstats`). The 2D view stages each minute's key action (build-up, shot, save, corner, foul, offside) so what you see matches the commentary.

For private, non-commercial use. Club and player names/images belong to their owners.

## Build from source
```bash
brew install xcodegen
xcodegen generate
open FootballManager.xcodeproj
xcodebuild -scheme FootballManager -destination 'platform=macOS' -configuration Release build
xcodebuild -scheme FootballManager -destination 'platform=macOS' test
<built app>/Contents/MacOS/FootballManager --selftest 3      # headless 3-season check
```
Layout: `Models/` · `Engine/` (match, finance, transfers, board, AI, decisions) · `Persistence/` · `Store/` · `UI/` · `tools/` · `Tests/`.
(A 3D match view existed up to v0.0.11 and was removed in v0.0.12 to focus on the game itself.)
