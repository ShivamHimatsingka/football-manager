import Foundation

enum Inbox {
    @discardableResult
    static func send(_ w: inout World, _ kind: MessageKind, _ sender: String, _ subject: String, _ body: String, action: MessageAction = .none, urgent: Bool = false) -> Int {
        let id = w.newMessageId()
        w.messages.append(Message(id: id, date: w.date, kind: kind, sender: sender, subject: subject, body: body, action: action, urgent: urgent))
        if w.messages.count > 500 {
            // drop oldest resolved/read messages first
            if let idx = w.messages.firstIndex(where: { $0.read && $0.resolved || ($0.read && $0.action == .none) }) { w.messages.remove(at: idx) }
            else { w.messages.removeFirst() }
        }
        return id
    }
    static func markRead(_ w: inout World, _ id: Int) {
        if let i = w.messages.firstIndex(where: { $0.id == id }) { w.messages[i].read = true }
    }
    static func resolve(_ w: inout World, action: MessageAction) {
        for i in w.messages.indices where w.messages[i].action == action { w.messages[i].resolved = true; w.messages[i].read = true }
    }
    static func unreadCount(_ w: World) -> Int { w.messages.filter { !$0.read }.count }
    static func needsAttention(_ w: World) -> Bool {
        w.messages.contains { !$0.read && $0.urgent && !$0.resolved }
    }
    static func needsAttention(_ w: World, newerThan id: Int) -> Bool {
        w.messages.contains { $0.id > id && !$0.read && $0.urgent && !$0.resolved }
    }
}

enum News {
    static func post(_ w: inout World, _ cat: NewsCategory, _ headline: String, _ body: String, _ clubs: [Int] = [], importance: Int = 1) {
        w.news.append(NewsItem(id: w.nextNewsId, date: w.date, category: cat, headline: headline, body: body, clubIds: clubs, importance: importance))
        w.nextNewsId += 1
        if w.news.count > 700 { w.news.removeFirst(w.news.count - 700) }
    }
}
