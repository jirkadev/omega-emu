import Foundation

/// The box art names the libretro thumbnail collection has for one console, and the matching of
/// a game's file name to one of them. Names follow No-Intro: "Aladdin (USA)".
public struct CoverCatalog: Sendable {
    private let names: Set<String>
    private let byKey: [String: [String]]

    public init(names: [String]) {
        self.names = Set(names)
        var byKey: [String: [String]] = [:]
        for name in names {
            for key in Self.keys(name) { byKey[key, default: []].append(name) }
        }
        self.byKey = byKey
    }

    /// Reads the names from the collection's directory listing page.
    public init(listing html: String) {
        let names = html.components(separatedBy: "href=\"").dropFirst().compactMap { part -> String? in
            guard let link = part.split(separator: "\"", maxSplits: 1).first, link.hasSuffix(".png") else { return nil }
            return link.dropLast(4).replacingOccurrences(of: "&amp;", with: "&").removingPercentEncoding
        }
        self.init(names: names)
    }

    public var isEmpty: Bool { names.isEmpty }

    /// The best cover name for a game: the exact release if there is one, else the same title,
    /// preferring the game's own region and avoiding betas and hacks.
    public func match(_ title: String) -> String? {
        let exact = String(title.map { "&*/:`<>?\\|\"".contains($0) ? "_" : $0 })
        if names.contains(exact) { return exact }
        guard let candidates = Self.keys(title).lazy.compactMap({ byKey[$0] }).first else { return nil }
        let wanted = Self.tags(title)
        func score(_ name: String) -> Int {
            let tags = Self.tags(name)
            var score = 10 * tags.intersection(wanted).count - tags.count
            if tags.contains(where: { tag in Self.unofficial.contains { tag.hasPrefix($0) } }) { score -= 100 }
            if wanted.isEmpty {
                if tags.contains("usa") { score += 3 } else if tags.contains("world") { score += 2 } else if tags.contains("europe") { score += 1 }
            }
            return score
        }
        return candidates.max { (score($0), $1) < (score($1), $0) }
    }

    private static let unofficial = ["beta", "proto", "demo", "sample", "hack", "pirate", "unl", "aftermarket", "program"]

    /// A readable title: "Bare Knuckle ~ Streets of Rage (World) (Rev A)" becomes "Streets of Rage".
    public static func displayTitle(_ title: String) -> String {
        // Two names mean the Japanese one, then the western one.
        let name = titles(title).last ?? title
        return name.isEmpty ? title : name
    }

    // MARK: Title parts

    /// The game's names without "(USA)" or "[!]" tags, with "Lost World, The" turned around.
    private static func titles(_ title: String) -> [String] {
        title.replacingOccurrences(of: #"\s*(\([^)]*\)|\[[^\]]*\])"#, with: "", options: .regularExpression)
            .components(separatedBy: " ~ ")
            .map {
                $0.replacingOccurrences(of: #"^(.*?), (The|An|A)\b(.*)$"#, with: "$2 $1$3", options: .regularExpression)
                    .trimmingCharacters(in: .whitespaces)
            }
    }

    /// Comparable forms of the names: lowercase letters and digits only, without "and" or "&".
    private static func keys(_ title: String) -> [String] {
        titles(title).map { name in
            name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
                .replacingOccurrences(of: #"\band\b"#, with: "", options: .regularExpression)
                .filter { $0.isLetter || $0.isNumber }
        }.filter { !$0.isEmpty }
    }

    /// The words in brackets: "(USA, Europe) (Rev A)" gives usa, europe, rev a.
    private static func tags(_ title: String) -> Set<String> {
        var tags: Set<String> = []
        for part in title.split(separator: "(").dropFirst() {
            for tag in part.prefix(while: { $0 != ")" }).split(separator: ",") {
                tags.insert(tag.trimmingCharacters(in: .whitespaces).lowercased())
            }
        }
        return tags
    }
}

public extension ConsoleSystem {
    /// The console's name in the libretro thumbnail collection.
    var libretroName: String {
        switch self {
        case .megaDrive: "Sega - Mega Drive - Genesis"
        case .masterSystem: "Sega - Master System - Mark III"
        case .gameGear: "Sega - Game Gear"
        case .sg1000: "Sega - SG-1000"
        }
    }
}
