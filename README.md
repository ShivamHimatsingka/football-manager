# Football Manager (native macOS, SwiftUI)

A football club management sim: two divisions, fictional clubs, minute-by-minute match engine, transfers,
sponsorship negotiation, finances, board, staff, scouting, youth, multi-season careers with save/load.

## Build & run
```bash
brew install xcodegen   # once
xcodegen generate
open FootballManager.xcodeproj   # then Run (macOS 14+)
```
Tests: `xcodebuild -scheme FootballManager -destination 'platform=macOS' test`
Headless multi-season check: `<built app>/Contents/MacOS/FootballManager --selftest 3`

## Layout
- `Models/` data types · `Engine/` simulation, finance, AI, transfers, board · `Persistence/` saves (LZFSE JSON, atomic, autosave)
- `Store/GameStore.swift` app state · `UI/` SwiftUI screens (16 sidebar sections, live match flow)

## Real players & avatars (private use)
~340 real players are seeded across the fictional clubs (`Engine/RealPlayers.swift`; ratings/looks approximate). Add your own full roster at
`~/Library/Application Support/FootballManager/Database/players.csv` (`Name,Nationality,Position,BirthYear,Overall,Potential[,skin,hairStyle,hairColor,beard]`).
Drop photos named `<Player Name>.png` into `~/Library/Application Support/FootballManager/Photos/` to replace the drawn avatar.

## Real-clubs mode (data provenance)
New Career → "Real clubs & players" loads 44 real clubs (Premier League 20, Championship 24) and ~1,350 real players from **Wikidata** (snapshot 30 Nov 2026, so the career starts that day, mid-season). Photos come from Wikimedia Commons, downloaded into `~/Library/Application Support/FootballManager/Photos/`.
Real: club names, stadiums/capacities, founding years, player names/birthdates/nationalities/positions/photos. **Estimated/generated** (no free source exists): attribute values and ratings, staff, sponsors, owners, managers, and clearly-labelled academy filler players where Wikidata squads are incomplete.
