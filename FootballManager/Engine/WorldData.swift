import Foundation

/// Static reference data for building the fictional football world.
enum WorldData {
    struct ClubSeed { let name: String; let short: String; let city: String; let stadium: String; let tier: Int }

    // Ordered roughly from strongest to weakest; tier 0 = elite, 3 = lowest.
    static let clubs: [ClubSeed] = [
        .init(name: "Northmere United", short: "NMU", city: "Northmere", stadium: "Kingsway Arena", tier: 0),
        .init(name: "Redmoor City", short: "RMC", city: "Redmoor", stadium: "Moorfield Stadium", tier: 0),
        .init(name: "Port Calder FC", short: "PCF", city: "Port Calder", stadium: "Harbour Park", tier: 0),
        .init(name: "Valmont Athletic", short: "VAL", city: "Valmont", stadium: "Estadio Valmont", tier: 0),
        .init(name: "Kingsmere Rovers", short: "KMR", city: "Kingsmere", stadium: "The Crown Ground", tier: 0),
        .init(name: "Highcliffe Rangers", short: "HCR", city: "Highcliffe", stadium: "Cliffside Park", tier: 1),
        .init(name: "Stonehaven Town", short: "STH", city: "Stonehaven", stadium: "Quarry Lane", tier: 1),
        .init(name: "Eastvale Albion", short: "EVA", city: "Eastvale", stadium: "Albion Ground", tier: 1),
        .init(name: "Brightwater FC", short: "BWF", city: "Brightwater", stadium: "Riverside Stadium", tier: 1),
        .init(name: "Ironbridge Wanderers", short: "IBW", city: "Ironbridge", stadium: "Forge Park", tier: 1),
        .init(name: "Marlowe Park", short: "MPK", city: "Marlowe", stadium: "Parkside Arena", tier: 1),
        .init(name: "Westbury Orient", short: "WBO", city: "Westbury", stadium: "Orient Road", tier: 1),
        .init(name: "Thornfield United", short: "THU", city: "Thornfield", stadium: "Thornfield Ground", tier: 1),
        .init(name: "Silverton City", short: "SVC", city: "Silverton", stadium: "Silver Bowl", tier: 1),
        .init(name: "Lakeshire Athletic", short: "LKA", city: "Lakeshire", stadium: "Lakeview Stadium", tier: 1),
        .init(name: "Dunmere Dynamo", short: "DMD", city: "Dunmere", stadium: "Dynamo Park", tier: 2),
        .init(name: "Carrowick Town", short: "CWT", city: "Carrowick", stadium: "The Mill Ground", tier: 2),
        .init(name: "Veldgrave FC", short: "VGF", city: "Veldgrave", stadium: "Grave Hill", tier: 2),
        .init(name: "Tarnholm Athletic", short: "TMA", city: "Tarnholm", stadium: "Holm Road", tier: 2),
        .init(name: "Oakhaven Rovers", short: "OKR", city: "Oakhaven", stadium: "Acorn Park", tier: 2),
        .init(name: "Rivenport FC", short: "RVP", city: "Rivenport", stadium: "Dockside Ground", tier: 2),
        .init(name: "Solmere United", short: "SOU", city: "Solmere", stadium: "Sun Meadow", tier: 2),
        .init(name: "Halvergate Town", short: "HVT", city: "Halvergate", stadium: "Gate Lane", tier: 2),
        .init(name: "Kestrelby Athletic", short: "KBA", city: "Kestrelby", stadium: "Kestrel Field", tier: 2),
        .init(name: "Wexmoor City", short: "WXC", city: "Wexmoor", stadium: "Wex Stadium", tier: 2),
        .init(name: "Pellham Albion", short: "PHA", city: "Pellham", stadium: "Pell Street", tier: 2),
        .init(name: "Fairhollow FC", short: "FHF", city: "Fairhollow", stadium: "The Hollow", tier: 2),
        .init(name: "Grayford United", short: "GFU", city: "Grayford", stadium: "Ford Road", tier: 2),
        .init(name: "Ludmere Town", short: "LMT", city: "Ludmere", stadium: "Mere Park", tier: 2),
        .init(name: "Brackenridge Athletic", short: "BKA", city: "Brackenridge", stadium: "The Ridge", tier: 2),
        .init(name: "Coldmoor Wanderers", short: "CMW", city: "Coldmoor", stadium: "Frost Park", tier: 3),
        .init(name: "Ember Vale FC", short: "EVF", city: "Ember Vale", stadium: "Ember Ground", tier: 3),
        .init(name: "Saltmarsh Athletic", short: "SMA", city: "Saltmarsh", stadium: "Salt Flats", tier: 3),
        .init(name: "Hartwell Rangers", short: "HWR", city: "Hartwell", stadium: "Hart Lane", tier: 3),
        .init(name: "Quarrington United", short: "QUU", city: "Quarrington", stadium: "Stone Pit", tier: 3),
        .init(name: "Ravensworth City", short: "RWC", city: "Ravensworth", stadium: "Raven Road", tier: 3),
        .init(name: "Tidewater FC", short: "TWF", city: "Tidewater", stadium: "Tide Park", tier: 3),
        .init(name: "Underhill Town", short: "UHT", city: "Underhill", stadium: "The Dell", tier: 3),
        .init(name: "Whitcombe Rovers", short: "WCR", city: "Whitcombe", stadium: "Comb Lane", tier: 3),
        .init(name: "Ashgrove Albion", short: "AGA", city: "Ashgrove", stadium: "Ash Park", tier: 3),
        .init(name: "Mistral Harbour", short: "MHB", city: "Mistral Harbour", stadium: "Mistral Ground", tier: 3)
    ]

    static let palette: [(Int, Int)] = [
        (0xC8102E, 0xFFFFFF), (0x0A3D91, 0xFFFFFF), (0x006B3C, 0xFFD100), (0x1B1B1B, 0xE5B80B), (0x6C1D45, 0x9ED8FF),
        (0xF28C00, 0x101820), (0x00A3AD, 0x0B1F3A), (0x7A0019, 0xF2E8CF), (0x2D2A8C, 0xF4A100), (0x14532D, 0xFFFFFF),
        (0xD6001C, 0x111111), (0x1D70B8, 0xF1F1F1), (0x5B2C83, 0xFFC72C), (0x0E7C86, 0xFFFFFF), (0xB2132E, 0x1A237E),
        (0x2E8B57, 0x101010), (0xE4572E, 0x17BEBB), (0x232F66, 0xFFFFFF), (0xFFB400, 0x1B1B1B), (0x4C6B1F, 0xF5F5DC)
    ]

    static let nationalities = ["England", "Spain", "France", "Germany", "Italy", "Portugal", "Brazil", "Argentina", "Netherlands", "Nigeria", "Croatia", "Sweden"]
    static let nationalityWeights: [Double] = [34, 9, 9, 8, 7, 6, 8, 5, 5, 4, 3, 2]

    static let firstNames: [String: [String]] = [
        "England": ["Jack", "Harry", "Oliver", "George", "Charlie", "Callum", "Ryan", "Liam", "Connor", "Tom", "Josh", "Ben", "Luke", "Mason", "Declan", "Kieran"],
        "Spain": ["Alvaro", "Diego", "Sergio", "Pablo", "Javier", "Marcos", "Iker", "Adrian", "Hugo", "Raul", "Mateo", "Dani", "Ivan", "Unai", "Borja"],
        "France": ["Lucas", "Hugo", "Theo", "Antoine", "Mathis", "Kylian", "Rayan", "Julien", "Maxime", "Enzo", "Baptiste", "Yanis", "Nolan", "Axel", "Corentin"],
        "Germany": ["Lukas", "Jonas", "Felix", "Leon", "Niklas", "Moritz", "Tobias", "Jannik", "Florian", "Kai", "Matthias", "Timo", "Finn", "Julian", "Marvin"],
        "Italy": ["Marco", "Luca", "Matteo", "Andrea", "Federico", "Lorenzo", "Davide", "Simone", "Giacomo", "Riccardo", "Nicolo", "Emilio", "Stefano", "Paolo"],
        "Portugal": ["Joao", "Tiago", "Diogo", "Rui", "Goncalo", "Bruno", "Nuno", "Rafael", "Andre", "Miguel", "Pedro", "Ricardo", "Fabio", "Hugo"],
        "Brazil": ["Rodrigo", "Thiago", "Gabriel", "Vinicius", "Matheus", "Caio", "Lucas", "Felipe", "Leandro", "Rafinha", "Bruno", "Douglas", "Everton", "Willian"],
        "Argentina": ["Matias", "Santiago", "Nicolas", "Facundo", "Lautaro", "Emiliano", "Franco", "Gonzalo", "Tomas", "Ezequiel", "Julian", "Bautista"],
        "Netherlands": ["Daan", "Sven", "Bram", "Jesse", "Teun", "Niels", "Stijn", "Ruben", "Joris", "Wout", "Lars", "Mees"],
        "Nigeria": ["Chidi", "Emeka", "Tunde", "Kelechi", "Ikenna", "Femi", "Obinna", "Sunday", "Chukwu", "Ayo", "Segun", "Taiwo"],
        "Croatia": ["Luka", "Ivan", "Marko", "Josip", "Mateo", "Nikola", "Domagoj", "Dario", "Filip", "Tomislav", "Antonio"],
        "Sweden": ["Erik", "Oskar", "Viktor", "Emil", "Axel", "Johan", "Nils", "Anton", "Gustav", "Elias", "Albin"]
    ]
    static let lastNames: [String: [String]] = [
        "England": ["Walker", "Hughes", "Carter", "Bennett", "Harrison", "Fletcher", "Barnes", "Ellis", "Rowe", "Palmer", "Dawson", "Holt", "Shaw", "Marsh", "Gibson", "Hartley", "Pearce", "Knight", "Sutton", "Ward"],
        "Spain": ["Navarro", "Ortega", "Molina", "Herrera", "Vidal", "Castillo", "Romero", "Iglesias", "Cabrera", "Serrano", "Mendez", "Pascual", "Bravo", "Delgado", "Suarez"],
        "France": ["Moreau", "Laurent", "Girard", "Dupont", "Lefevre", "Fournier", "Mercier", "Roussel", "Chevalier", "Lambert", "Gauthier", "Perrin", "Colin", "Besson"],
        "Germany": ["Richter", "Vogel", "Neumann", "Schroder", "Brandt", "Lang", "Keller", "Hartmann", "Kruger", "Engel", "Bauer", "Winkler", "Lorenz", "Pohl"],
        "Italy": ["Rinaldi", "Moretti", "Conti", "Bellini", "Fabbri", "Caruso", "Greco", "Ferrara", "Gentile", "Marchetti", "Serra", "Villa", "Costa", "Orlando"],
        "Portugal": ["Carvalho", "Teixeira", "Pinto", "Faria", "Monteiro", "Barros", "Cardoso", "Nogueira", "Matos", "Tavares", "Correia", "Lopes", "Valente"],
        "Brazil": ["Silva", "Moura", "Nascimento", "Barbosa", "Cunha", "Rocha", "Araujo", "Borges", "Pacheco", "Duarte", "Vasconcelos", "Teles", "Sampaio"],
        "Argentina": ["Gimenez", "Acosta", "Sosa", "Paredes", "Ledesma", "Ibarra", "Montes", "Quiroga", "Villalba", "Rojas", "Cabral", "Benitez"],
        "Netherlands": ["de Vries", "Visser", "Bakker", "Smit", "Mulder", "Brouwer", "Kuiper", "Dekker", "Hendriks", "van Dijk", "Vermeer", "Jacobs"],
        "Nigeria": ["Okafor", "Adeyemi", "Balogun", "Eze", "Olawale", "Nwosu", "Abubakar", "Onyeka", "Danjuma", "Ogunleye", "Uche", "Bello"],
        "Croatia": ["Horvat", "Kovac", "Babic", "Juric", "Maric", "Novak", "Peric", "Tomic", "Vukovic", "Savic", "Radic"],
        "Sweden": ["Lindqvist", "Berg", "Holm", "Nystrom", "Sjoberg", "Engstrom", "Forsberg", "Lund", "Ekman", "Strand", "Wallin"]
    ]

    static let sponsorBrands: [SponsorSlot: [String]] = [
        .mainShirt: ["Aurelia Bank", "NovaTel", "Kestrel Airways", "Brightwell Energy", "Orion Insurance", "Helix Motors", "Meridian Telecom", "Quantis Tech", "Solace Holidays", "Atlas Logistics", "Pinnacle Finance", "Verde Power", "Zenith Mobile", "Crestline Homes", "BlueHarbor Group"],
        .sleeve: ["Fenwick Foods", "Lumina Lighting", "Gravity Gaming", "Marlin Marine", "Corvid Cloud", "Paragon Paints", "Tandem Travel", "Ardent Auto"],
        .kit: ["Strada Sports", "Vexa Athletics", "Apex Kinetic", "Nimbus Sportswear", "Torque Apparel", "Kinetic Pro", "Rival Wear", "Zephyr Sport"],
        .stadium: ["Halcyon Bank", "Titan Energy", "Gilded Insurance", "Praxis Telecom", "Monarch Brewing", "Ember Airlines", "Cobalt Motors", "Summit Credit"],
        .training: ["IsoFuel", "Protec Health", "Vigor Nutrition", "Peak Physio", "Trail Outdoors", "Revive Drinks"],
        .secondary: ["Darnell Dental", "Oakridge Optics", "Swift Couriers", "Bramble Beer", "Pixel Print", "Harvest Bakeries", "Redwood Realty", "Skyline Security", "Quill Media", "Tern Travel", "Nectar Juice", "Anvil Tools"]
    ]

    static let injuries: [(String, Int, Int)] = [
        ("Bruised thigh", 3, 10), ("Ankle sprain", 10, 28), ("Hamstring strain", 14, 35), ("Calf strain", 10, 30),
        ("Groin injury", 12, 32), ("Knee ligament damage", 60, 160), ("Broken metatarsal", 45, 90), ("Muscle tear", 21, 50),
        ("Concussion", 7, 14), ("Shoulder injury", 14, 40), ("Cruciate ligament rupture", 180, 280), ("Back spasm", 5, 18)
    ]

    static let streets = ["Victoria", "Station", "Church", "Mill", "Market"]
    static let owners = ["Harold Whitmore", "Elena Marchetti", "Consortium of Local Business Leaders", "Rashid Al-Farouq", "Victoria Langley", "The Dunmore Family", "Anders Holm", "Priya Nandakumar", "Gregor Vance", "Sociedad of Members", "Marcus Thorne", "Isabella Duarte"]

    static let identities: [String] = [
        "A proud industrial club with a loyal working-class following.",
        "A well-run community club that punches above its weight.",
        "Famous for its academy and a long tradition of attacking football.",
        "A wealthy club backed by ambitious investors chasing glory.",
        "A historic club living off past glories, rebuilding for the future.",
        "A resilient defensive side known for grinding out results.",
        "A coastal club with passionate, noisy supporters.",
        "A club of cup upsets and big nights under the floodlights.",
        "A stable, family-owned club with a steady-as-she-goes approach.",
        "A modern club built on data, analytics and smart recruitment."
    ]
}
