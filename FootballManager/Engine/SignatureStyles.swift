import Foundation

/// Well-known tactical identities of real clubs, used as the starting formation and style of AI sides.
enum SignatureStyles {
    private static let table: [(String, FormationKind, PlayStyle)] = [
        ("Manchester City", .f433, .possession), ("Liverpool", .f433, .highPress), ("Arsenal", .f433, .possession), ("Chelsea", .f433, .possession), ("Manchester United", .f4231, .counter),
        ("Tottenham", .f433, .highPress), ("Newcastle", .f433, .highPress), ("Aston Villa", .f4231, .balanced), ("Brighton", .f433, .possession), ("Brentford", .f433, .direct),
        ("Crystal Palace", .f352, .counter), ("Everton", .f442, .lowBlock), ("Burnley", .f442, .lowBlock), ("Real Madrid", .f433, .counter), ("Barcelona", .f433, .possession),
        ("tletico", .f442, .lowBlock), ("Athletic Club", .f442, .highPress), ("Sevilla", .f442, .balanced), ("Villarreal", .f433, .possession), ("Real Sociedad", .f433, .possession), ("Girona", .f433, .possession),
        ("Bayern", .f433, .highPress), ("Borussia Dortmund", .f4231, .counter), ("Leverkusen", .f352, .possession), ("RB Leipzig", .f4231, .highPress), ("Freiburg", .f442, .balanced), ("Union Berlin", .f352, .lowBlock),
        ("Inter Milan", .f352, .possession), ("AC Milan", .f4231, .counter), ("Juventus", .f352, .lowBlock), ("Atalanta", .f352, .highPress), ("Napoli", .f433, .possession), ("AS Roma", .f352, .balanced), ("Lazio", .f433, .possession),
        ("Paris Saint-Germain", .f433, .possession), ("Marseille", .f4231, .highPress), ("Lyon", .f433, .possession), ("Monaco", .f4231, .balanced), ("Lille", .f4231, .balanced), ("Lens", .f352, .highPress),
        ("Ajax", .f433, .possession), ("PSV", .f433, .possession), ("Feyenoord", .f433, .highPress), ("Benfica", .f433, .possession), ("FC Porto", .f433, .balanced), ("Sporting CP", .f433, .possession),
        ("Celtic", .f433, .possession), ("Rangers FC", .f433, .highPress), ("Galatasaray", .f4231, .balanced), ("Fenerbah", .f4231, .balanced), ("Club Brugge", .f433, .possession)
    ]
    static func lookup(_ name: String) -> (FormationKind, PlayStyle)? {
        table.first { Rivalries.matches(name, $0.0) }.map { ($0.1, $0.2) }
    }
}
