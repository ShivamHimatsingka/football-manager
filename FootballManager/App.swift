import SwiftUI
import AppKit

@main
struct Entry {
    static func main() {
        if CommandLine.arguments.contains("--perf") { SelfTest.perf(); exit(0) }
        if CommandLine.arguments.contains("--simstats") { SelfTest.simStats(); exit(0) }
        if CommandLine.arguments.contains("--selftest") {
            let n = CommandLine.arguments.last.flatMap { Int($0) } ?? 3
            exit(SelfTest.run(seasons: n) ? 0 : 1)
        }
        FootballManagerApp.main()
    }
}

struct FootballManagerApp: App {
    @StateObject private var store = GameStore()
    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store).frame(minWidth: 1100, minHeight: 700)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Save Game") { store.save(auto: false) }.keyboardShortcut("s", modifiers: .command).disabled(!store.hasWorld)
            }
            CommandMenu("Game") {
                Button("Continue to Next Match") { store.continueToNextMatch() }.keyboardShortcut(.return, modifiers: .command).disabled(!store.hasWorld)
                Button("Advance One Day") { store.advanceOneDay() }.keyboardShortcut("d", modifiers: .command).disabled(!store.hasWorld)
                Button("Pause") { store.pause() }.keyboardShortcut(".", modifiers: .command)
                Divider()
                ForEach(Array(SidebarItem.allCases.prefix(9).enumerated()), id: \.offset) { i, item in
                    Button(item.rawValue) { store.selection = item }.keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command).disabled(!store.hasWorld)
                }
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: GameStore
    var body: some View {
        Group {
            if store.hasWorld { GameShell() } else { MainMenuView() }
        }
        .onAppear { AppIcon.apply() }
        .alert("Football Manager", isPresented: Binding(get: { store.notice != nil }, set: { if !$0 { store.notice = nil } })) {
            Button("OK") { store.notice = nil }
        } message: { Text(store.notice ?? "") }
        .alert("Save problem", isPresented: Binding(get: { store.saveError != nil }, set: { if !$0 { store.saveError = nil } })) {
            Button("OK") { store.saveError = nil }
        } message: { Text(store.saveError ?? "") }
    }
}


/// Sets the Dock icon from the bundled logo at launch, so it is right even when macOS has a stale cached icon.
enum AppIcon {
    static func apply() {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"), let img = NSImage(contentsOf: url) { NSApp.applicationIconImage = img }
        else if let img = NSImage(named: "AppIcon") { NSApp.applicationIconImage = img }
    }
}
