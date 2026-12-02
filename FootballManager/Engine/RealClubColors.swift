import Foundation

extension RealWorld {
    /// Home-kit colours and three-letter codes by distinctive club-name fragment (first match wins, so specific names come first).
    static let colors: [(String, Int, Int, String)] = [
        // England
        ("Manchester City", 0x6CABDD, 0xFFFFFF, "MCI"), ("Manchester United", 0xDA291C, 0xFBE122, "MUN"), ("Arsenal", 0xEF0107, 0xFFFFFF, "ARS"), ("Aston Villa", 0x670E36, 0x95BFE5, "AVL"),
        ("Bournemouth", 0xDA291C, 0x000000, "BOU"), ("Brentford", 0xE30613, 0xFFFFFF, "BRE"), ("Brighton", 0x0057B8, 0xFFFFFF, "BHA"), ("Burnley", 0x6C1D45, 0x99D6EA, "BUR"),
        ("Chelsea", 0x034694, 0xFFFFFF, "CHE"), ("Crystal Palace", 0x1B458F, 0xC4122E, "CRY"), ("Everton", 0x003399, 0xFFFFFF, "EVE"), ("Fulham", 0xFFFFFF, 0x000000, "FUL"),
        ("Leeds", 0xFFFFFF, 0x1D428A, "LEE"), ("Liverpool", 0xC8102E, 0xFFFFFF, "LIV"), ("Newcastle", 0x241F20, 0xFFFFFF, "NEW"), ("Nottingham", 0xDD0000, 0xFFFFFF, "NFO"),
        ("Sunderland", 0xEB172B, 0xFFFFFF, "SUN"), ("Tottenham", 0xFFFFFF, 0x132257, "TOT"), ("West Ham", 0x7A263A, 0x1BB1E7, "WHU"), ("Wolverhampton", 0xFDB913, 0x231F20, "WOL"),
        ("Birmingham", 0x0000FF, 0xFFFFFF, "BIR"), ("Blackburn", 0x009EE0, 0xFFFFFF, "BLB"), ("Bolton", 0xFFFFFF, 0x00205B, "BOL"), ("Bristol City", 0xE21A22, 0xFFFFFF, "BRC"),
        ("Cardiff", 0x0070B5, 0xFFFFFF, "CAR"), ("Charlton", 0xD4021D, 0xFFFFFF, "CHA"), ("Coventry", 0x59CBE8, 0xFFFFFF, "COV"), ("Derby", 0xFFFFFF, 0x000000, "DER"),
        ("Hull", 0xF5A81C, 0x000000, "HUL"), ("Ipswich", 0x0044AA, 0xFFFFFF, "IPS"), ("Lincoln", 0xE2231A, 0xFFFFFF, "LIN"), ("Middlesbrough", 0xE21A22, 0xFFFFFF, "MID"),
        ("Millwall", 0x001E62, 0xFFFFFF, "MIL"), ("Norwich", 0xFFF200, 0x00A650, "NOR"), ("Portsmouth", 0x001489, 0xFFFFFF, "POR"), ("Preston", 0xFFFFFF, 0x00205B, "PNE"),
        ("Queens Park", 0x005CAB, 0xFFFFFF, "QPR"), ("Sheffield United", 0xEE2737, 0xFFFFFF, "SHU"), ("Sheffield Wednesday", 0x0E4AA6, 0xFFFFFF, "SHW"), ("Southampton", 0xD71920, 0xFFFFFF, "SOU"),
        ("Stoke", 0xE03A3E, 0xFFFFFF, "STK"), ("Swansea", 0xFFFFFF, 0x000000, "SWA"), ("Watford", 0xFBEE23, 0xED2127, "WAT"), ("West Bromwich", 0x122F67, 0xFFFFFF, "WBA"),
        ("Wrexham", 0xD71920, 0xFFFFFF, "WRE"), ("Leicester", 0x0053A0, 0xFDBE11, "LEI"), ("Oxford United", 0xFFD700, 0x0A2A5E, "OXF"), ("Plymouth", 0x00583C, 0xFFFFFF, "PLY"),
        ("Luton", 0xF78F1E, 0x002D62, "LUT"), ("Blackpool", 0xF68712, 0xFFFFFF, "BLP"), ("Huddersfield", 0x0E63AD, 0xFFFFFF, "HUD"), ("Rotherham", 0xD22030, 0xFFFFFF, "ROT"),
        // Spain
        ("Real Madrid", 0xFFFFFF, 0xFEBE10, "RMA"), ("Barcelona", 0xA50044, 0x004D98, "BAR"), ("Atlético", 0xCB3524, 0x272E61, "ATM"), ("Athletic", 0xEE2523, 0xFFFFFF, "ATH"),
        ("Real Sociedad", 0x0067B1, 0xFFFFFF, "RSO"), ("Betis", 0x0BB363, 0xFFFFFF, "BET"), ("Villarreal", 0xFBE10F, 0x005187, "VIL"), ("Sevilla", 0xFFFFFF, 0xD4021D, "SEV"),
        ("Valencia", 0xFFFFFF, 0xEE7203, "VAL"), ("Celta", 0x8AC3EE, 0xFFFFFF, "CEL"), ("Osasuna", 0xD91A21, 0x0A346F, "OSA"), ("Getafe", 0x005999, 0xFFFFFF, "GET"),
        ("Rayo", 0xFFFFFF, 0xE53027, "RAY"), ("Mallorca", 0xE20613, 0x000000, "MLL"), ("Espanyol", 0x007FC8, 0xFFFFFF, "ESP"), ("Girona", 0xEF3340, 0xFFFFFF, "GIR"),
        ("Alavés", 0x0761AF, 0xFFFFFF, "ALA"), ("Las Palmas", 0xFFE400, 0x0A5CAA, "LPA"), ("Elche", 0xFFFFFF, 0x00A650, "ELC"), ("Levante", 0x004D98, 0xA50044, "LEV"),
        ("Oviedo", 0x0A4DA2, 0xFFFFFF, "OVI"), ("Leganés", 0x1C6BB0, 0xFFFFFF, "LEG"), ("Valladolid", 0x5C2D91, 0xFFFFFF, "VLL"), ("Almería", 0xE2231A, 0xFFFFFF, "ALM"),
        ("Granada", 0xE2231A, 0xFFFFFF, "GRA"), ("Cádiz", 0xFDE100, 0x0A3A8F, "CAD"), ("Sporting de Gijón", 0xE2231A, 0xFFFFFF, "SPG"), ("Zaragoza", 0xFFFFFF, 0x0A3A8F, "ZAR"),
        ("Deportivo", 0x0A56A8, 0xFFFFFF, "DEP"), ("Málaga", 0x5BA8E0, 0xFFFFFF, "MAL"), ("Racing", 0x00A650, 0xFFFFFF, "RAC"), ("Eibar", 0x1F4E9C, 0xA50044, "EIB"),
        ("Tenerife", 0xFFFFFF, 0x0A56A8, "TEN"), ("Huesca", 0xA50044, 0x0A56A8, "HUE"), ("Mirandés", 0xE2231A, 0x000000, "MIR"), ("Burgos", 0xFFFFFF, 0x000000, "BUR"),
        // Germany
        ("Bayern", 0xDC052D, 0xFFFFFF, "FCB"), ("Dortmund", 0xFDE100, 0x000000, "BVB"), ("Leverkusen", 0xE32221, 0x000000, "B04"), ("Leipzig", 0xFFFFFF, 0xDD0741, "RBL"),
        ("Stuttgart", 0xFFFFFF, 0xE32219, "VFB"), ("Eintracht Frankfurt", 0xE1000F, 0x000000, "SGE"), ("Freiburg", 0xE2001A, 0x000000, "SCF"), ("Wolfsburg", 0x65B32E, 0xFFFFFF, "WOB"),
        ("Mönchengladbach", 0xFFFFFF, 0x00A650, "BMG"), ("Union Berlin", 0xEB1923, 0xFFFFFF, "FCU"), ("Werder", 0x1D9053, 0xFFFFFF, "SVW"), ("Hoffenheim", 0x1961B5, 0xFFFFFF, "TSG"),
        ("Mainz", 0xC3141E, 0xFFFFFF, "M05"), ("Augsburg", 0xBA3733, 0xFFFFFF, "FCA"), ("Köln", 0xFFFFFF, 0xED1C24, "KOE"), ("St. Pauli", 0x6A3A1E, 0xFFFFFF, "STP"),
        ("Hamburg", 0x005CA9, 0xFFFFFF, "HSV"), ("Heidenheim", 0xE2001A, 0x0A3A8F, "HDH"), ("Bochum", 0x005CA9, 0xFFFFFF, "BOC"), ("Holstein", 0x0A3A8F, 0xE2001A, "KIE"),
        ("Hertha", 0x005CA9, 0xFFFFFF, "BSC"), ("Schalke", 0x004D9D, 0xFFFFFF, "S04"), ("Düsseldorf", 0xE2001A, 0xFFFFFF, "F95"), ("Hannover", 0x00A650, 0x000000, "H96"),
        ("Nürnberg", 0xA50034, 0x000000, "FCN"), ("Karlsruhe", 0x0A3A8F, 0xFFFFFF, "KSC"), ("Kaiserslautern", 0xE2001A, 0xFFFFFF, "FCK"), ("Paderborn", 0x0A3A8F, 0x000000, "SCP"),
        ("Darmstadt", 0x0A3A8F, 0xFFFFFF, "D98"), ("Magdeburg", 0x0A56A8, 0xFFFFFF, "FCM"), ("Braunschweig", 0xFDE100, 0x0A3A8F, "EBS"), ("Greuther", 0x00A650, 0xFFFFFF, "SGF"),
        ("Elversberg", 0x000000, 0xFFFFFF, "ELV"), ("Münster", 0x000000, 0x00A650, "PRM"), ("Ulm", 0xFFFFFF, 0x000000, "ULM"), ("Dresden", 0xFDE100, 0x000000, "SGD"),
        ("Regensburg", 0xE2001A, 0xFFFFFF, "SSV"), ("Sandhausen", 0x000000, 0xFFFFFF, "SVS"), ("Rostock", 0x0A3A8F, 0xE2001A, "FCH"), ("Osnabrück", 0x6A2A8A, 0xFFFFFF, "VFL"),
        // Italy
        ("Juventus", 0xFFFFFF, 0x000000, "JUV"), ("Inter", 0x0068A8, 0x000000, "INT"), ("Milan", 0xFB090B, 0x000000, "MIL"), ("Napoli", 0x12A0D7, 0xFFFFFF, "NAP"),
        ("Roma", 0x8E1F2F, 0xF0BC42, "ROM"), ("Lazio", 0x87D8F7, 0xFFFFFF, "LAZ"), ("Atalanta", 0x1E71B8, 0x000000, "ATA"), ("Fiorentina", 0x482E92, 0xFFFFFF, "FIO"),
        ("Bologna", 0x1A2F48, 0xA21C26, "BOL"), ("Torino", 0x8A1E41, 0xFFFFFF, "TOR"), ("Genoa", 0xA00F26, 0x0A2A5E, "GEN"), ("Udinese", 0xFFFFFF, 0x000000, "UDI"),
        ("Cagliari", 0xA00F26, 0x0A2A5E, "CAG"), ("Parma", 0xFFFFFF, 0xFDE100, "PAR"), ("Lecce", 0xFDE100, 0xE2001A, "LEC"), ("Como", 0x0A56A8, 0xFFFFFF, "COM"),
        ("Verona", 0xFDE100, 0x0A3A8F, "VER"), ("Sassuolo", 0x00A650, 0x000000, "SAS"), ("Cremonese", 0xA00F26, 0x808080, "CRE"), ("Pisa", 0x0A3A8F, 0x000000, "PIS"),
        ("Empoli", 0x0A56A8, 0xFFFFFF, "EMP"), ("Monza", 0xE2001A, 0xFFFFFF, "MON"), ("Venezia", 0x00A650, 0xF28C00, "VEN"), ("Palermo", 0xF4A6C0, 0x000000, "PAL"),
        ("Sampdoria", 0x0A56A8, 0xFFFFFF, "SAM"), ("Spezia", 0xFFFFFF, 0x000000, "SPE"), ("Bari", 0xE2001A, 0xFFFFFF, "BAR"), ("Brescia", 0x0A56A8, 0xFFFFFF, "BRE"),
        ("Cesena", 0xFFFFFF, 0x000000, "CES"), ("Frosinone", 0xFDE100, 0x0A56A8, "FRO"), ("Modena", 0xFDE100, 0x0A56A8, "MOD"), ("Catanzaro", 0xE2001A, 0xFDE100, "CAT"),
        ("Reggiana", 0xA00F26, 0xFFFFFF, "REG"), ("Südtirol", 0xE2001A, 0xFFFFFF, "SUD"), ("Salernitana", 0x7A1F2F, 0xFFFFFF, "SAL"), ("Cosenza", 0x0A3A8F, 0xE2001A, "COS"),
        ("Mantova", 0xFFFFFF, 0xE2001A, "MAN"), ("Carrarese", 0xFDE100, 0x0A56A8, "CAR"), ("Juve Stabia", 0xFDE100, 0x0A56A8, "JST"), ("Avellino", 0x00A650, 0xFFFFFF, "AVE"),
        // France
        ("Paris Saint-Germain", 0x004170, 0xDA291C, "PSG"), ("Marseille", 0x2FAEE0, 0xFFFFFF, "OM"), ("Lyon", 0xFFFFFF, 0x0A3F91, "OL"), ("Monaco", 0xE4002B, 0xFFFFFF, "ASM"),
        ("Lille", 0xE4002B, 0x1A2C5C, "LOSC"), ("Nice", 0x000000, 0xE4002B, "OGC"), ("Lens", 0xFFD100, 0xE4002B, "RCL"), ("Rennes", 0xE2001A, 0x000000, "SRFC"),
        ("Strasbourg", 0x0A56A8, 0xFFFFFF, "RCSA"), ("Nantes", 0xFDE100, 0x00A650, "FCN"), ("Toulouse", 0x6A2A8A, 0xFFFFFF, "TFC"), ("Brest", 0xE2001A, 0xFFFFFF, "SB29"),
        ("Reims", 0xE2001A, 0xFFFFFF, "SDR"), ("Montpellier", 0x0A3A8F, 0xF28C00, "MHSC"), ("Auxerre", 0xFFFFFF, 0x0A56A8, "AJA"), ("Angers", 0x000000, 0xFFFFFF, "SCO"),
        ("Le Havre", 0x0A56A8, 0x80B8E0, "HAC"), ("Saint-Étienne", 0x00A650, 0xFFFFFF, "ASSE"), ("Metz", 0x7A1F2F, 0xFFFFFF, "FCM"), ("Lorient", 0xF28C00, 0x000000, "FCL"),
        ("Paris FC", 0x0A56A8, 0xFFFFFF, "PFC"), ("Troyes", 0x0A56A8, 0xFFFFFF, "ESTAC"), ("Clermont", 0xA00F26, 0x0A56A8, "CF63"), ("Bordeaux", 0x0A2A5E, 0xFFFFFF, "FCGB"),
        ("Guingamp", 0xE2001A, 0x000000, "EAG"), ("Caen", 0x0A56A8, 0xE2001A, "SMC"), ("Amiens", 0xFFFFFF, 0x000000, "ASC"), ("Pau", 0xFDE100, 0x0A56A8, "PAU"),
        ("Grenoble", 0x0A56A8, 0xFFFFFF, "GF38"), ("Red Star", 0x00A650, 0xFFFFFF, "RSFC"), ("Laval", 0xF28C00, 0x000000, "SMLA"), ("Dunkerque", 0x0A56A8, 0xE2001A, "USLD"),
        ("Rodez", 0xE2001A, 0xFDE100, "RAF"), ("Annecy", 0xFFFFFF, 0xE2001A, "FCA"), ("Martigues", 0xE2001A, 0xFFFFFF, "FCM"), ("Bastia", 0x0A56A8, 0xFFFFFF, "SCB"),
        ("Nancy", 0xFFFFFF, 0xE2001A, "ASNL"), ("Dijon", 0xE2001A, 0xFFFFFF, "DFCO"), ("Valenciennes", 0xE2001A, 0xFFFFFF, "VAFC"), ("Sochaux", 0xFDE100, 0x0A56A8, "FCSM")
    ]

    static func hasKnownColors(_ name: String) -> Bool { colors.contains { name.contains($0.0) } }

    static func meta(for name: String, index: Int) -> (a: Int, b: Int, code: String) {
        if let m = colors.first(where: { name.contains($0.0) }) { return (m.1, m.2, m.3) }
        let pal = WorldData.palette[index % WorldData.palette.count]
        let words = name.split(separator: " ").filter { !["FC", "CF", "AC", "AS", "SC", "SV", "VfL", "VfB", "TSG", "1.", "RC", "SS", "US", "UD", "CD", "SD", "UC", "SSC", "ACF", "Real", "Club", "Sporting", "Olympique", "Stade", "Football", "de"].contains(String($0)) && !$0.hasSuffix(".") }
        let code = String((words.first ?? Substring(name)).prefix(3)).uppercased()
        return (pal.0, pal.1, code)
    }
}
