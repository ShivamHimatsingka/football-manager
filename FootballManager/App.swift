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
        .overlay(alignment: .top) {
            // Short confirmations show as a toast that fades by itself instead of a modal alert.
            if let n = store.notice {
                Text(n).font(.callout.weight(.medium)).multilineTextAlignment(.center)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule()).overlay(Capsule().stroke(Color.primary.opacity(0.1)))
                    .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
                    .padding(.top, 58).frame(maxWidth: 560)
                    .onTapGesture { store.notice = nil }
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: n) { try? await Task.sleep(for: .seconds(3.5)); if store.notice == n { store.notice = nil } }
            }
        }
        .animation(.spring(duration: 0.3), value: store.notice)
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
