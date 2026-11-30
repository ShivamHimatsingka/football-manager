import SwiftUI
import AppKit

enum AvatarPalette {
    static let skin: [Int] = [0xF6D5BE, 0xEBBF9C, 0xD9A07A, 0xB87A52, 0x8A5A3C, 0x5C3A26]
    static let hair: [Int] = [0x1B1B1B, 0x3B2A1E, 0x6B4A2F, 0xD9B45A, 0xA8431F, 0xB8B8B8]
}

/// Drawn portrait. If a photo named "<Player Name>.png/jpg" exists in ~/Library/Application Support/FootballManager/Photos it is used instead.
struct AvatarView: View {
    let player: Player
    var kitA: Int = 0x1D70B8
    var kitB: Int = 0xFFFFFF
    var size: CGFloat = 40
    var body: some View {
        if player.isReal, let img = PhotoCache.image(player.name) {
            Image(nsImage: img).resizable().scaledToFill().frame(width: size, height: size).clipShape(Circle()).overlay(Circle().stroke(Theme.line))
        } else { drawn }
    }
    var drawn: some View {
        let l = player.look
        let skin = Theme.color(AvatarPalette.skin[clamp(l.skin, 0, 5)])
        let hair = Theme.color(AvatarPalette.hair[clamp(l.hairColor, 0, 5)])
        let s = size
        return ZStack {
            Circle().fill(LinearGradient(colors: [Theme.color(kitA).opacity(0.35), Theme.color(kitA).opacity(0.12)], startPoint: .top, endPoint: .bottom))
            // back hair
            if l.hairStyle == 4 { Circle().fill(hair).frame(width: s * 0.74, height: s * 0.74).offset(y: -s * 0.12) }
            if l.hairStyle == 5 { RoundedRectangle(cornerRadius: s * 0.1).fill(hair).frame(width: s * 0.62, height: s * 0.62).offset(y: s * 0.02) }
            if l.hairStyle == 6 { Circle().fill(hair).frame(width: s * 0.2, height: s * 0.2).offset(y: -s * 0.4) }
            // shoulders in kit colours
            Capsule().fill(Theme.color(kitA)).frame(width: s * 0.92, height: s * 0.5).offset(y: s * 0.42)
            Capsule().fill(Theme.color(kitB).opacity(0.9)).frame(width: s * 0.22, height: s * 0.1).offset(y: s * 0.22)
            // neck
            Rectangle().fill(skin.opacity(0.85)).frame(width: s * 0.2, height: s * 0.16).offset(y: s * 0.2)
            // head
            Ellipse().fill(skin).frame(width: s * 0.46, height: s * 0.56).offset(y: -s * 0.04)
            // ears
            Circle().fill(skin).frame(width: s * 0.09, height: s * 0.12).offset(x: -s * 0.235, y: -s * 0.02)
            Circle().fill(skin).frame(width: s * 0.09, height: s * 0.12).offset(x: s * 0.235, y: -s * 0.02)
            // hair cap
            hairCap(l, hair, s)
            // beard
            if l.beard > 0 {
                Ellipse().fill(hair.opacity(l.beard == 1 ? 0.35 : 0.95)).frame(width: s * 0.42, height: s * 0.26).offset(y: s * 0.1)
                    .mask(Rectangle().frame(width: s, height: s).offset(y: s * 0.18))
            }
            // face
            Circle().fill(Color.black.opacity(0.85)).frame(width: s * 0.045).offset(x: -s * 0.08, y: -s * 0.05)
            Circle().fill(Color.black.opacity(0.85)).frame(width: s * 0.045).offset(x: s * 0.08, y: -s * 0.05)
            Capsule().fill(hair.opacity(0.9)).frame(width: s * 0.1, height: s * 0.02).offset(x: -s * 0.08, y: -s * 0.1)
            Capsule().fill(hair.opacity(0.9)).frame(width: s * 0.1, height: s * 0.02).offset(x: s * 0.08, y: -s * 0.1)
            Capsule().fill(Color.black.opacity(l.beard == 2 ? 0.0 : 0.35)).frame(width: s * 0.1, height: s * 0.02).offset(y: s * 0.1)
            Capsule().fill(Color.white.opacity(l.beard == 2 ? 0.8 : 0)).frame(width: s * 0.09, height: s * 0.02).offset(y: s * 0.1)
        }.frame(width: s, height: s).clipShape(Circle()).overlay(Circle().stroke(Theme.line))
    }
    @ViewBuilder func hairCap(_ l: Look, _ hair: Color, _ s: CGFloat) -> some View {
        switch l.hairStyle {
        case 0: EmptyView()
        case 2: Ellipse().fill(hair.opacity(0.6)).frame(width: s * 0.46, height: s * 0.3).offset(y: -s * 0.19).mask(Rectangle().frame(width: s, height: s * 0.5).offset(y: -s * 0.25))
        case 3: ZStack { ForEach(0..<5, id: \.self) { i in Circle().fill(hair).frame(width: s * 0.17).offset(x: CGFloat(i - 2) * s * 0.1, y: -s * (0.27 - (i == 0 || i == 4 ? -0.04 : 0))) } }
        case 4: Ellipse().fill(hair).frame(width: s * 0.5, height: s * 0.26).offset(y: -s * 0.24).mask(Rectangle().frame(width: s, height: s * 0.5).offset(y: -s * 0.26))
        case 7: Ellipse().fill(hair).frame(width: s * 0.5, height: s * 0.34).offset(x: -s * 0.02, y: -s * 0.2).mask(Rectangle().frame(width: s, height: s * 0.5).offset(y: -s * 0.24))
        default: Ellipse().fill(hair).frame(width: s * 0.5, height: s * 0.34).offset(y: -s * 0.2).mask(Rectangle().frame(width: s, height: s * 0.52).offset(y: -s * 0.24))
        }
    }
}

enum PhotoCache {
    static var cache: [String: NSImage?] = [:]
    static func image(_ name: String) -> NSImage? {
        if let c = cache[name] { return c }
        let img = RealPlayers.photo(for: name)
        cache[name] = img
        return img
    }
}
