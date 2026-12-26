import Foundation

/// One compact bundled place: a city or capital with its country and alternate names.
struct Place: Hashable, Sendable {
    let name: String
    let country: String
    let countryCode: String
    let latitude: Double
    let longitude: Double
    let aliases: [String]
    let region: String
    let area: String
}

/// A small offline gazetteer. No CLGeocoder, no network: nearest-city matching from bundled data.
enum Gazetteer {
    static let places: [Place] = parse(GazetteerData.table)

    /// Terms that are common English words and would cause false trip matches.
    private static let ignoredMentionTerms: Set<String> = ["male", "safari", "reading", "split", "mobile", "orange"]

    static func canonical(_ text: String) -> String {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        let cleaned = folded.replacingOccurrences(of: "[^a-z0-9'\\s-]", with: " ", options: .regularExpression)
        return cleaned.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parse(_ table: String) -> [Place] {
        var result: [Place] = []
        for line in table.split(separator: "\n", omittingEmptySubsequences: true) {
            let row = line.trimmingCharacters(in: .whitespaces)
            if row.isEmpty || row.hasPrefix("#") { continue }
            let parts = row.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count >= 5, let lat = Double(parts[3]), let lon = Double(parts[4]) else { continue }
            let aliases = parts.count > 5 ? parts[5].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } : []
            let region = parts.count > 6 ? parts[6] : ""
            let area = parts.count > 7 ? parts[7] : ""
            result.append(Place(name: parts[0], country: parts[1], countryCode: parts[2], latitude: lat, longitude: lon, aliases: aliases, region: region, area: area))
        }
        return result
    }

    // MARK: - Distance

    static func distanceKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let earthRadius = 6371.0
        let dLat = (lat2 - lat1) * .pi / 180
        let dLon = (lon2 - lon1) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(lat1 * .pi / 180) * cos(lat2 * .pi / 180) * sin(dLon / 2) * sin(dLon / 2)
        return earthRadius * 2 * atan2(sqrt(a), sqrt(1 - a))
    }

    static func nearest(latitude: Double, longitude: Double, maxDistanceKm: Double = 600) -> Place? {
        var best: (Place, Double)? = nil
        for place in places {
            let dist = distanceKm(lat1: latitude, lon1: longitude, lat2: place.latitude, lon2: place.longitude)
            if let current = best {
                if dist < current.1 { best = (place, dist) }
            } else {
                best = (place, dist)
            }
        }
        guard let best, best.1 <= maxDistanceKm else { return nil }
        return best.0
    }

    // MARK: - Search terms

    static func searchTerms(for place: Place) -> [(term: String, display: String)] {
        var result: [(term: String, display: String)] = []
        func add(_ value: String, display: String? = nil) {
            let term = canonical(value)
            guard term.count >= 3, !ignoredMentionTerms.contains(term), !result.contains(where: { $0.term == term }) else { return }
            result.append((term, display ?? value))
        }
        add(place.name)
        add(place.country)
        add(place.countryCode)
        add(place.region)
        add(place.area)
        for alias in place.aliases { add(alias) }
        return result
    }

    private static let mentionIndex: [(term: String, display: String)] = {
        var map: [String: String] = [:]
        for place in places {
            for entry in searchTerms(for: place) {
                if entry.term.count < 4 { continue }
                if map[entry.term] == nil { map[entry.term] = entry.display }
            }
        }
        return map.map { (term: $0.key, display: $0.value) }
            .sorted { $0.term.count == $1.term.count ? $0.term < $1.term : $0.term.count > $1.term.count }
    }()

    /// Finds a known place or alias in already-normalized text. Returns the place display name.
    static func findMention(in normalizedText: String) -> String? {
        let padded = " \(normalizedText) "
        for entry in mentionIndex where padded.contains(" \(entry.term) ") {
            return entry.display
        }
        return nil
    }

    /// The gazetteer place that matches a query, if there is one. Used to rank the closest trips.
    static func place(matching query: String) -> Place? {
        let q = canonical(query)
        guard !q.isEmpty else { return nil }
        for place in places {
            for entry in searchTerms(for: place) where entry.term == q { return place }
        }
        for place in places {
            for entry in searchTerms(for: place) where entry.term.count >= 4 && (entry.term.contains(q) || q.contains(entry.term)) { return place }
        }
        return nil
    }

    static func placesWithin(latitude: Double, longitude: Double, radiusKm: Double) -> [Place] {
        places.filter { distanceKm(lat1: latitude, lon1: longitude, lat2: $0.latitude, lon2: $0.longitude) <= radiusKm }
    }
}
