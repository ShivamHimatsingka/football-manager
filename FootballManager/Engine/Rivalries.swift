import Foundation

/// Real local and historic derbies. Names are matched loosely against club names (accents and case ignored).
enum Rivalries {
    static let pairs: [(String, String)] = [
        // England
        ("Manchester United", "Manchester City"), ("Manchester United", "Liverpool"), ("Liverpool", "Everton"), ("Arsenal", "Tottenham"), ("Arsenal", "Chelsea"), ("Chelsea", "Tottenham"),
        ("Newcastle United", "Sunderland"), ("West Ham", "Millwall"), ("West Ham", "Tottenham"), ("Aston Villa", "Birmingham City"), ("Wolverhampton", "West Bromwich"), ("Leeds United", "Manchester United"),
        ("Crystal Palace", "Brighton"), ("Southampton", "Portsmouth"), ("Cardiff City", "Swansea"), ("Burnley", "Blackburn"), ("Preston", "Blackburn"), ("Middlesbrough", "Sunderland"),
        ("Norwich City", "Ipswich"), ("Nottingham Forest", "Derby County"), ("Bristol City", "Cardiff City"), ("Stoke City", "West Bromwich"), ("Sheffield United", "Leeds United"),
        // Spain
        ("Real Madrid", "Barcelona"), ("Real Madrid", "tletico"), ("Sevilla", "Betis"), ("Athletic", "Real Sociedad"), ("Barcelona", "Espanyol"), ("Valencia", "Levante"), ("Celta", "Deportivo"),
        ("tletico", "Barcelona"), ("Villarreal", "Valencia"), ("Real Zaragoza", "Osasuna"), ("Mallorca", "Espanyol"), ("Las Palmas", "Tenerife"), ("Granada", "M\u{E1}laga"), ("Real Oviedo", "Sporting Gij"),
        // Germany
        ("Borussia Dortmund", "Schalke"), ("Bayern", "Borussia Dortmund"), ("Hamburger", "Werder"), ("Hamburger", "St. Pauli"), ("K\u{F6}ln", "nchengladbach|Gladbach"), ("Frankfurt", "Mainz"), ("Union Berlin", "Hertha"),
        ("N\u{FC}rnberg|Nuremberg", "F\u{FC}rth"), ("Stuttgart", "Karlsruher"), ("Hannover", "Braunschweig"), ("Bayern", "N\u{FC}rnberg|Nuremberg"), ("Hertha", "Cottbus"), ("Dynamo Dresden", "Magdeburg"), ("Bayer 04 Leverkusen", "K\u{F6}ln"),
        // Italy
        ("Inter", "AC Milan"), ("Juventus", "Torino"), ("AS Roma", "Lazio"), ("Genoa", "Sampdoria"), ("Juventus", "Inter"), ("AC Milan", "Juventus"), ("Napoli", "AS Roma"), ("Fiorentina", "Juventus"),
        ("Hellas Verona", "Chievo"), ("Atalanta", "Brescia"), ("Palermo", "Catania"), ("Bologna", "Fiorentina"), ("Parma", "Reggiana"), ("Padova", "Vicenza"), ("Napoli", "Juventus"),
        // France
        ("Paris Saint-Germain", "Marseille"), ("Lyon", "Saint-\u{C9}tienne"), ("Lyon", "Marseille"), ("Nice", "Marseille"), ("Lille", "Lens"), ("Nantes", "Rennais|Rennes"), ("Monaco", "Nice"),
        ("Strasbourg", "Metz"), ("Bordeaux", "Toulouse"), ("Sochaux", "Montb"), ("Nancy", "Metz"), ("Paris Saint-Germain", "Lyon"), ("Lorient", "Rennais|Rennes"),
        // Netherlands
        ("Ajax", "Feyenoord"), ("Ajax", "PSV"), ("PSV", "Feyenoord"), ("Twente", "Heracles"), ("Utrecht", "Ajax"), ("Vitesse", "NEC"),
        // Portugal
        ("Benfica", "Sporting"), ("Porto", "Benfica"), ("Porto", "Sporting"), ("Braga", "Vit\u{F3}ria"), ("Boavista", "Porto"),
        // Scotland
        ("Celtic", "Rangers"), ("Heart of Midlothian", "Hibernian"), ("Dundee United", "Dundee"), ("Aberdeen", "Celtic"), ("Aberdeen", "Rangers"), ("Motherwell", "Hamilton"),
        // Belgium
        ("Anderlecht", "Club Brugge"), ("Standard", "Anderlecht"), ("Gent", "Club Brugge"), ("Antwerp", "Beerschot"), ("Genk", "Standard"), ("Union Saint-Gilloise", "Anderlecht"),
        // Turkey
        ("Galatasaray", "Fenerbah"), ("Fenerbah", "Be\u{15F}ikta\u{15F}"), ("Galatasaray", "Be\u{15F}ikta\u{15F}"), ("Trabzonspor", "Fenerbah"), ("Gaziantep", "Kayseri")
    ]

    static func fold(_ s: String) -> String { s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current).lowercased() }
    static func matches(_ clubName: String, _ key: String) -> Bool { let n = fold(clubName); return key.split(separator: "|").contains { n.contains(fold(String($0))) } }
}
