import Foundation
import AppKit

/// Real-world player roster (names, nationality, position, birth year, approximate ratings on this game's scale).
/// Ratings and appearance are approximations typed from memory for private use. Extend or replace the roster by
/// dropping a CSV at ~/Library/Application Support/FootballManager/Database/players.csv with lines:
/// Name,Nationality,Position,BirthYear,Overall,Potential[,skin,hairStyle,hairColor,beard]
enum RealPlayers {
    struct Entry { var name: String; var nat: String; var pos: Position; var born: Int; var ovr: Int; var pot: Int; var look: Look? }

    static var databaseDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("FootballManager/Database", isDirectory: true)
    }
    static var photosDir: URL { databaseDir.deletingLastPathComponent().appendingPathComponent("Photos", isDirectory: true) }

    static func parse(_ text: String, sep: Character) -> [Entry] {
        var out: [Entry] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let f = line.split(separator: sep, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard f.count >= 6, let pos = Position(rawValue: f[2].uppercased()), let born = Int(f[3]), let o = Int(f[4]), let p = Int(f[5]) else { continue }
            var look: Look? = nil
            if f.count >= 10, let a = Int(f[6]), let b = Int(f[7]), let c = Int(f[8]), let d = Int(f[9]) { look = Look(skin: a, hairStyle: b, hairColor: c, beard: d, real: true) }
            out.append(Entry(name: f[0], nat: f[1], pos: pos, born: born, ovr: o, pot: max(o, p), look: look))
        }
        return out
    }

    static func all() -> [Entry] {
        var list = parse(builtin, sep: "|")
        if let d = try? String(contentsOf: databaseDir.appendingPathComponent("players.csv"), encoding: .utf8) {
            let extra = parse(d, sep: ",")
            let names = Set(extra.map { $0.name })
            list = list.filter { !names.contains($0.name) } + extra
        }
        return list
    }

    static func photo(for name: String) -> NSImage? {
        let base = photosDir
        for ext in ["png", "jpg", "jpeg"] {
            let u = base.appendingPathComponent("\(name).\(ext)")
            if let img = NSImage(contentsOf: u) { return img }
        }
        return nil
    }

    /// Replace the closest generated players with real ones, keeping club, contract and squad slot.
    static func inject(_ w: inout World) {
        var pool = w.players.dict.values.filter { $0.clubId >= 0 && $0.level != .youth && !$0.isReal }
        for e in all().sorted(by: { $0.ovr > $1.ovr }) {
            let cands = pool.filter { $0.position == e.pos }
            guard let target = cands.min(by: { abs($0.overall - e.ovr) + w.rng.int(0...3) < abs($1.overall - e.ovr) + w.rng.int(0...3) }) else { continue }
            pool.removeAll { $0.id == target.id }
            var p = target
            let parts = e.name.split(separator: " ", maxSplits: 1).map(String.init)
            p.first = parts.count > 1 ? parts[0] : ""
            p.last = parts.count > 1 ? parts[1] : e.name
            p.nationality = e.nat
            p.dob = GameDate(e.born, w.rng.int(1...12), w.rng.int(1...28))
            p.attrs = PlayerFactory.makeAttributes(pos: e.pos, target: e.ovr, age: p.age(on: w.date), rng: &w.rng)
            p.recalc()
            p.potential = max(e.pot, p.overall)
            p.look = e.look ?? PlayerFactory.randomLook(nat: e.nat, rng: &w.rng)
            p.look.real = true
            p.isReal = true
            p.wage = Economy.wage(overall: p.overall, age: p.age(on: w.date), role: p.role, personality: p.personality, rng: &w.rng)
            p.value = Economy.marketValue(p, season: w.season, date: w.date)
            w.players[p.id] = p
            w.usedNames.insert(e.name)
        }
        // make sure no generated player shares a name with another player
        var seen = Set<String>()
        for p in w.players.all.sorted(by: { ($0.isReal ? 0 : 1, $0.id) < ($1.isReal ? 0 : 1, $1.id) }) {
            if seen.contains(p.name) && !p.isReal {
                var q = p; var tries = 0
                repeat { let n = PlayerFactory.randomName(q.nationality, &w.rng); q.first = n.0; q.last = n.1; tries += 1 } while (seen.contains(q.name) || w.usedNames.contains(q.name)) && tries < 60
                if seen.contains(q.name) { q.last += " " + String(UnicodeScalar(UInt8(65 + w.rng.int(0...25)))) + "." }
                w.players[q.id] = q; seen.insert(q.name); w.usedNames.insert(q.name)
            } else { seen.insert(p.name) }
        }
        for c in w.clubs.all { PlayerFactory.assignShirtNumbers(world: &w, clubId: c.id) }
    }

    // Name|Nationality|Pos|Born|Ovr|Pot|skin,hair,color,beard (optional 4 trailing fields as |a|b|c|d)
    static let builtin = """
Thibaut Courtois|Belgium|GK|1992|88|88
Alisson Becker|Brazil|GK|1992|88|88|2|1|0|1
Gianluigi Donnarumma|Italy|GK|1999|87|89
Emiliano Martinez|Argentina|GK|1992|85|85|1|2|0|0
Ederson|Brazil|GK|1993|85|85
Mike Maignan|France|GK|1995|86|86|5|2|0|1
Marc-Andre ter Stegen|Germany|GK|1992|86|86
Jan Oblak|Slovenia|GK|1993|87|87
Unai Simon|Spain|GK|1997|83|84
David Raya|Spain|GK|1995|85|85
Gregor Kobel|Switzerland|GK|1997|85|86
Yann Sommer|Switzerland|GK|1988|82|82
Jordan Pickford|England|GK|1994|82|82
Diogo Costa|Portugal|GK|1999|84|87
Virgil van Dijk|Netherlands|CB|1991|88|88|4|1|0|1
Ruben Dias|Portugal|CB|1997|88|89
William Saliba|France|CB|2001|87|90|3|2|0|0
Marquinhos|Brazil|CB|1994|86|86
Antonio Rudiger|Germany|CB|1993|86|86|5|2|0|2
Gabriel Magalhaes|Brazil|CB|1997|86|87
Josko Gvardiol|Croatia|CB|2002|85|89
Alessandro Bastoni|Italy|CB|1999|86|88
Pau Cubarsi|Spain|CB|2007|80|92
Ronald Araujo|Uruguay|CB|1999|84|86
Dayot Upamecano|France|CB|1998|83|84
Jonathan Tah|Germany|CB|1996|84|84
Kim Min-jae|South Korea|CB|1996|83|83
John Stones|England|CB|1994|85|85
Matthijs de Ligt|Netherlands|CB|1999|83|85
Nico Schlotterbeck|Germany|CB|1999|83|85
Eder Militao|Brazil|CB|1998|84|85
Ibrahima Konate|France|CB|1999|85|86
Levi Colwill|England|CB|2003|81|87
Micky van de Ven|Netherlands|CB|2001|84|87
Cristian Romero|Argentina|CB|1998|85|85
Jules Kounde|France|CB|1998|85|86
Leny Yoro|France|CB|2005|79|89
Dean Huijsen|Spain|CB|2005|80|88
Trent Alexander-Arnold|England|RB|1998|86|87
Achraf Hakimi|Morocco|RB|1998|87|88
Kyle Walker|England|RB|1990|80|80
Reece James|England|RB|1999|84|86
Jeremie Frimpong|Netherlands|RB|2000|83|85
Pedro Porro|Spain|RB|1999|83|84
Denzel Dumfries|Netherlands|RB|1996|82|82
Joao Cancelo|Portugal|RB|1994|82|82
Jurrien Timber|Netherlands|RB|2001|83|86
Andrew Robertson|Scotland|LB|1994|84|84
Theo Hernandez|France|LB|1997|85|85
Alphonso Davies|Canada|LB|2000|84|86
Nuno Mendes|Portugal|LB|2002|85|88
Alejandro Grimaldo|Spain|LB|1995|85|85
Ben White|England|RB|1997|82|82
Milos Kerkez|Hungary|LB|2003|82|85
Destiny Udogie|Italy|LB|2002|80|84
Rodri|Spain|CDM|1996|91|91
Declan Rice|England|CDM|1999|87|88
Joshua Kimmich|Germany|CDM|1995|87|87
Aurelien Tchouameni|France|CDM|2000|85|87
Casemiro|Brazil|CDM|1992|81|81
Martin Zubimendi|Spain|CDM|1999|85|86
Bruno Guimaraes|Brazil|CDM|1997|85|86
Joao Neves|Portugal|CDM|2004|84|90
Moises Caicedo|Ecuador|CDM|2001|85|88
Alexis Mac Allister|Argentina|CM|1998|86|86
Enzo Fernandez|Argentina|CM|2001|85|88
Federico Valverde|Uruguay|CM|1998|88|89
Pedri|Spain|CM|2002|87|91
Gavi|Spain|CM|2004|83|90
Jude Bellingham|England|CM|2003|90|93|3|3|0|0
Florian Wirtz|Germany|CAM|2003|87|92
Jamal Musiala|Germany|CAM|2003|88|92
Martin Odegaard|Norway|CAM|1998|87|88
Kevin De Bruyne|Belgium|CAM|1991|87|87
Bernardo Silva|Portugal|CM|1994|87|87
Bruno Fernandes|Portugal|CAM|1994|86|86
Luka Modric|Croatia|CM|1985|80|80
Frenkie de Jong|Netherlands|CM|1997|85|86
Nicolo Barella|Italy|CM|1997|86|86
Vitinha|Portugal|CM|2000|86|88
Fabian Ruiz|Spain|CM|1996|84|84
Warren Zaire-Emery|France|CM|2006|81|90
Jamie Gittens|England|LW|2004|79|85
Cole Palmer|England|CAM|2002|87|90
Phil Foden|England|CAM|2000|87|89
Dani Olmo|Spain|CAM|1998|85|86
Jack Grealish|England|LW|1995|82|82
Rodrygo|Brazil|RW|2001|85|88
Ousmane Dembele|France|RW|1997|88|88
Raphinha|Brazil|RW|1996|87|87
Mohamed Salah|Egypt|RW|1992|89|89|5|1|0|1
Bukayo Saka|England|RW|2001|88|90|4|1|0|0
Lamine Yamal|Spain|RW|2007|88|96|3|1|0|0
Vinicius Junior|Brazil|LW|2000|91|93|5|1|0|0
Kylian Mbappe|France|LW|1998|91|92|5|2|0|0
Rafael Leao|Portugal|LW|1999|86|88
Khvicha Kvaratskhelia|Georgia|LW|2001|87|89
Leroy Sane|Germany|RW|1996|84|84
Heung-min Son|South Korea|LW|1992|84|84
Michael Olise|France|RW|2001|86|89
Luis Diaz|Colombia|LW|1997|86|86
Kingsley Coman|France|LW|1996|83|83
Anthony Gordon|England|LW|2001|83|85
Bradley Barcola|France|LW|2002|84|88
Nico Williams|Spain|LW|2002|85|88
Jeremy Doku|Belgium|LW|2002|82|85
Rafael Silva|Portugal|RW|1993|80|80
Erling Haaland|Norway|ST|2000|91|94|0|3|3|0
Harry Kane|England|ST|1993|90|90|0|1|2|1
Robert Lewandowski|Poland|ST|1988|86|86
Lautaro Martinez|Argentina|ST|1997|88|88
Victor Osimhen|Nigeria|ST|1998|86|87
Alexander Isak|Sweden|ST|1999|87|88
Viktor Gyokeres|Sweden|ST|1998|86|86
Julian Alvarez|Argentina|ST|2000|86|88
Marcus Thuram|France|ST|1997|84|84
Ollie Watkins|England|ST|1995|83|83
Dusan Vlahovic|Serbia|ST|2000|83|84
Kai Havertz|Germany|ST|1999|83|84
Darwin Nunez|Uruguay|ST|1999|82|84
Ivan Toney|England|ST|1996|81|81
Benjamin Sesko|Slovenia|ST|2003|83|89
Hugo Ekitike|France|ST|2002|83|88
Jonathan David|Canada|ST|2000|83|84
Mateo Retegui|Italy|ST|1999|82|83
Serhou Guirassy|Guinea|ST|1996|83|83
Alexander Sorloth|Norway|ST|1995|81|81
Artem Dovbyk|Ukraine|ST|1997|80|80
Gabriel Jesus|Brazil|ST|1997|80|80
Bryan Mbeumo|Cameroon|RW|1999|84|85
Ademola Lookman|Nigeria|LW|1997|84|84
Mikel Merino|Spain|CM|1996|83|83
Jorrel Hato|Netherlands|CB|2006|80|90
Joao Pedro|Brazil|ST|2001|82|85
Rasmus Hojlund|Denmark|ST|2003|79|85
Julian Brandt|Germany|CAM|1996|82|82
Joao Felix|Portugal|CAM|1999|81|83
Christian Pulisic|United States|LW|1998|83|83
Leandro Trossard|Belgium|LW|1994|81|81
Alejandro Garnacho|Argentina|LW|2004|82|87
Kobbie Mainoo|England|CM|2005|81|88
Marcus Rashford|England|LW|1997|82|83
Ferran Torres|Spain|RW|2000|81|82
Eduardo Camavinga|France|CM|2002|83|86
Ryan Gravenberch|Netherlands|CM|2002|84|86
Alexis Sanchez|Chile|ST|1988|74|74
Sandro Tonali|Italy|CM|2000|84|85
Manuel Locatelli|Italy|CM|1998|81|81
Teun Koopmeiners|Netherlands|CM|1998|83|83
Adrien Rabiot|France|CM|1995|83|83
Sergej Milinkovic-Savic|Serbia|CM|1995|82|82
Rafa Mir|Spain|ST|1997|75|75
Dominik Szoboszlai|Hungary|CAM|2000|84|85
Pedro Neto|Portugal|LW|2000|83|84
Mohammed Kudus|Ghana|RW|2000|83|85
Eberechi Eze|England|CAM|1998|83|84
Morgan Rogers|England|CAM|2002|83|86
Savinho|Brazil|RW|2004|82|88
Gabriel Martinelli|Brazil|LW|2001|83|85
Leon Goretzka|Germany|CM|1995|81|81
Ilkay Gundogan|Germany|CM|1990|80|80
Thomas Muller|Germany|CAM|1989|78|78
Lionel Messi|Argentina|RW|1987|82|82|1|1|1|2
Cristiano Ronaldo|Portugal|ST|1985|78|78|1|7|0|0
Manuel Neuer|Germany|GK|1986|78|78
Sergio Ramos|Spain|CB|1986|76|76
Luis Suarez|Uruguay|ST|1987|74|74
Neymar|Brazil|LW|1992|80|80|2|1|0|0
Karim Benzema|France|ST|1987|78|78
Antoine Griezmann|France|CAM|1991|84|84
Alvaro Morata|Spain|ST|1992|77|77
Rafael Varane|France|CB|1993|78|78
Sofyan Amrabat|Morocco|CDM|1996|79|79
Hakim Ziyech|Morocco|RW|1993|78|78
Riyad Mahrez|Algeria|RW|1991|80|80
Sadio Mane|Senegal|LW|1992|79|79|5|2|0|0
Kalidou Koulibaly|Senegal|CB|1991|79|79
Edouard Mendy|Senegal|GK|1992|78|78
Wilfried Zaha|Ivory Coast|LW|1992|74|74
Thiago Silva|Brazil|CB|1984|74|74
Jack Wilshere|England|CM|1992|60|60
Joe Gomez|England|CB|1997|79|79
Marc Guehi|England|CB|2000|84|86
Ezri Konsa|England|CB|1997|81|81
Jarrod Bowen|England|RW|1996|82|82
James Maddison|England|CAM|1996|82|82
Conor Gallagher|England|CM|2000|80|81
Adam Wharton|England|CM|2004|80|87
Curtis Jones|England|CM|2001|80|82
Noni Madueke|England|RW|2002|80|83
Ollie Scarlett|England|CB|2004|55|68
Jacob Ramsey|England|CM|2001|78|82
Ben Chilwell|England|LB|1996|76|76
Lewis Hall|England|LB|2004|79|85
Tino Livramento|England|RB|2002|80|83
Elliot Anderson|England|CM|2002|80|85
Morgan Gibbs-White|England|CAM|2000|81|82
Callum Hudson-Odoi|England|LW|2000|78|79
Dominic Solanke|England|ST|1997|81|81
Jean-Philippe Mateta|France|ST|1997|80|80
Julian Quinones|Mexico|LW|1997|76|76
Santiago Gimenez|Mexico|ST|2001|80|83
Raul Jimenez|Mexico|ST|1991|75|75
Gabriel Barbosa|Brazil|ST|1996|77|77
Richarlison|Brazil|ST|1997|79|79
Endrick|Brazil|ST|2006|79|90
Estevao|Brazil|RW|2007|80|92
Joao Gomes|Brazil|CDM|2001|79|82
Bremer|Brazil|CB|1997|83|83
Lucas Paqueta|Brazil|CAM|1997|82|82
Mathys Tel|France|ST|2005|77|87
Rayan Cherki|France|CAM|2003|82|87
Desire Doue|France|RW|2005|83|90
Maghnes Akliouche|France|CAM|2002|79|85
Manu Kone|France|CM|2001|82|84
Lucas Chevalier|France|GK|2001|78|82
Cody Gakpo|Netherlands|LW|1999|83|84
Xavi Simons|Netherlands|CAM|2003|83|88
Tijjani Reijnders|Netherlands|CM|1998|83|84
Brian Brobbey|Netherlands|ST|2002|79|82
Donyell Malen|Netherlands|LW|1999|79|79
Jeremie Boga|Ivory Coast|LW|1997|76|76
Franck Kessie|Ivory Coast|CM|1996|78|78
Victor Boniface|Nigeria|ST|2000|80|82
Samuel Chukwueze|Nigeria|RW|1999|77|78
Alex Iwobi|Nigeria|CM|1996|77|77
Wilfred Ndidi|Nigeria|CDM|1996|79|79
Calvin Bassey|Nigeria|CB|1999|76|78
Omar Marmoush|Egypt|ST|1999|84|85
Mostafa Mohamed|Egypt|ST|1997|74|74
Ismaila Sarr|Senegal|RW|1998|79|80
Nicolas Jackson|Senegal|ST|2001|80|82
Pape Matar Sarr|Senegal|CM|2002|80|84
Takefusa Kubo|Japan|RW|2001|82|85
Kaoru Mitoma|Japan|LW|1997|80|80
Wataru Endo|Japan|CDM|1993|76|76
Takehiro Tomiyasu|Japan|RB|1998|77|77
Hwang Hee-chan|South Korea|LW|1996|77|77
Lee Kang-in|South Korea|CAM|2001|80|83
Weston McKennie|United States|CM|1998|78|79
Tyler Adams|United States|CDM|1999|78|79
Giovanni Reyna|United States|CAM|2002|75|80
Folarin Balogun|United States|ST|2001|78|80
Sergino Dest|United States|RB|2000|76|77
Dejan Kulusevski|Sweden|RW|2000|83|84
Anthony Elanga|Sweden|LW|2002|78|80
Emil Forsberg|Sweden|CAM|1992|74|74
Victor Lindelof|Sweden|CB|1994|78|78
Martin Dubravka|Slovakia|GK|1989|76|76
Milan Skriniar|Slovakia|CB|1995|80|80
Josip Stanisic|Croatia|RB|2000|78|80
Mateo Kovacic|Croatia|CM|1994|82|82
Marcelo Brozovic|Croatia|CDM|1992|78|78
Ivan Perisic|Croatia|LW|1989|76|76
Andrej Kramaric|Croatia|ST|1991|77|77
Lovro Majer|Croatia|CAM|1998|77|78
Luka Sucic|Croatia|CM|2002|78|82
Joao Palhinha|Portugal|CDM|1995|82|82
Goncalo Ramos|Portugal|ST|2001|82|85
Diogo Dalot|Portugal|RB|1999|81|82
Rafael Guerreiro|Portugal|LW|1993|78|78
Matheus Nunes|Portugal|CM|1998|80|81
Pedro Goncalves|Portugal|CAM|1998|81|82
Francisco Conceicao|Portugal|RW|2002|80|84
Antonio Silva|Portugal|CB|2003|79|84
Mikel Oyarzabal|Spain|LW|1997|84|84
Alejandro Balde|Spain|LB|2003|81|86
Robin Le Normand|Spain|CB|1996|81|81
Marc Cucurella|Spain|LB|1998|82|82
Aymeric Laporte|Spain|CB|1994|80|80
Alex Baena|Spain|CAM|2001|82|84
Federico Chiesa|Italy|RW|1997|78|79
Gianluca Scamacca|Italy|ST|1999|79|80
Giovanni Di Lorenzo|Italy|RB|1993|81|81
Federico Dimarco|Italy|LB|1997|84|84
Riccardo Calafiori|Italy|CB|2002|83|86
Nicolo Rovella|Italy|CDM|2001|78|82
Samuele Ricci|Italy|CM|2001|79|82
Lorenzo Pellegrini|Italy|CAM|1996|79|79
Moise Kean|Italy|ST|2000|80|81
Gianluca Mancini|Italy|CB|1996|80|80
Thiago Almada|Argentina|CAM|2001|78|80
Giovani Lo Celso|Argentina|CM|1996|79|79
Nicolas Otamendi|Argentina|CB|1988|76|76
Paulo Dybala|Argentina|CAM|1993|81|81
Angel Di Maria|Argentina|RW|1988|74|74
Nico Gonzalez|Argentina|CM|2002|79|82
Valentin Barco|Argentina|LB|2004|75|82
Franco Mastantuono|Argentina|RW|2007|78|90
Facundo Pellistri|Uruguay|RW|2001|75|77
Manuel Ugarte|Uruguay|CDM|2001|81|83
Rodrigo Bentancur|Uruguay|CM|1997|80|80
Jose Gimenez|Uruguay|CB|1995|81|81
Sebastian Coates|Uruguay|CB|1990|70|70
Davinson Sanchez|Colombia|CB|1996|78|78
James Rodriguez|Colombia|CAM|1991|74|74
Jhon Duran|Colombia|ST|2003|79|83
Jhon Arias|Colombia|RW|1997|77|77
Kevin Danso|Austria|CB|1998|80|80
Marcel Sabitzer|Austria|CM|1994|81|81
David Alaba|Austria|CB|1992|80|80
Christoph Baumgartner|Austria|CAM|1999|79|80
Konrad Laimer|Austria|CM|1997|80|80
Arda Guler|Turkey|CAM|2005|81|90
Hakan Calhanoglu|Turkey|CM|1994|84|84
Kenan Yildiz|Turkey|LW|2005|81|89
Ferdi Kadioglu|Turkey|LB|1999|79|80
Merih Demiral|Turkey|CB|1998|78|78
Orkun Kokcu|Turkey|CM|2000|79|80
Dominik Livakovic|Croatia|GK|1995|77|77
Kasper Schmeichel|Denmark|GK|1986|75|75
Pierre-Emile Hojbjerg|Denmark|CDM|1995|79|79
Christian Eriksen|Denmark|CAM|1992|79|79
Joachim Andersen|Denmark|CB|1996|79|79
Mikkel Damsgaard|Denmark|CAM|2000|78|79
Jonas Wind|Denmark|ST|1999|76|77
Kjell Scherpen|Netherlands|GK|2000|70|74
Wojciech Szczesny|Poland|GK|1990|79|79
Piotr Zielinski|Poland|CM|1994|80|80
Nicola Zalewski|Poland|LB|2002|75|78
Jakub Kiwior|Poland|CB|2000|77|78
Sebastian Szymanski|Poland|CAM|1999|78|79
Matty Cash|Poland|RB|1997|77|77
Jan Bednarek|Poland|CB|1996|76|76
Adam Hlozek|Czech Republic|ST|2002|77|80
Tomas Soucek|Czech Republic|CM|1995|78|78
Vladimir Coufal|Czech Republic|RB|1992|76|76
Patrik Schick|Czech Republic|ST|1996|80|80
Granit Xhaka|Switzerland|CM|1992|82|82
Manuel Akanji|Switzerland|CB|1995|83|83
Breel Embolo|Switzerland|ST|1997|77|77
Ricardo Rodriguez|Switzerland|LB|1992|76|76
Remo Freuler|Switzerland|CM|1992|77|77
Denis Zakaria|Switzerland|CDM|1996|78|78
Ruben Vargas|Switzerland|LW|1998|77|78
Hugo Larsson|Sweden|CM|2004|74|82
Joe Willock|England|CM|1999|75|75
Callum Wilson|England|ST|1992|76|76
Wout Weghorst|Netherlands|ST|1992|74|74
Memphis Depay|Netherlands|ST|1994|79|79
Georginio Wijnaldum|Netherlands|CM|1990|74|74
Steven Bergwijn|Netherlands|LW|1997|77|77
"""
}
