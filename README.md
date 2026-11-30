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
