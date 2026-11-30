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
