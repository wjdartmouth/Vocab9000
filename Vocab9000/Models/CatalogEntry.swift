import Foundation

/// Immutable catalog row loaded from bundled longman9000.json
struct CatalogEntry: Codable, Identifiable, Hashable {
    /// Stable ID: uses the original POS (`keyPos`) so existing ProgressRecord keys survive catalog cleanup.
    var id: String { "\(word.lowercased())|\(sense ?? "")|\(keyPos ?? pos ?? "")" }
    let word: String
    let pos: String?
    /// Original POS used in v1 catalog IDs. Empty string means the v1 row had no POS.
    let keyPos: String?
    let sense: String?
    /// Japanese gloss (EJDict-hand CC0 + editor)
    let ja: String?
    /// Simplified Chinese (ECDICT learner gloss + editor overrides)
    let zhHans: String?
    /// Traditional Chinese (OpenCC from zhHans)
    let zhHant: String?
    /// IPA pronunciation bundled for offline study
    let phonetic: String?
    /// Longman Communication 9000 band: high / medium / low
    let band: String?
    /// Spoken/written markers for Communication 3000 words, e.g. ["S1","W1"]
    let freq: [String]?

    var displayPOS: String {
        guard let pos, !pos.isEmpty else { return "—" }
        return pos
    }

    var letter: String {
        let first = word.first.map { String($0).uppercased() } ?? "#"
        return first.first?.isLetter == true ? first : "#"
    }

    var senseLabel: String? {
        guard let sense, !sense.isEmpty else { return nil }
        return sense
    }

    var frequencyLabel: String? {
        if let freq, !freq.isEmpty { return freq.joined(separator: " · ") }
        return band
    }

    /// Locale-aware card back: zh-* prefer Chinese, else Japanese, else POS fallback.
    func primaryBack(locale: Locale = .current) -> String {
        let id = locale.identifier.lowercased()
        let langs = locale.language.languageCode?.identifier.lowercased() ?? ""
        if id.contains("hant") || id.contains("tw") || id.contains("hk") || id.contains("mo") {
            if let zhHant, !zhHant.isEmpty { return zhHant }
            if let zhHans, !zhHans.isEmpty { return zhHans }
        }
        if langs == "zh" || id.hasPrefix("zh") {
            if let zhHans, !zhHans.isEmpty { return zhHans }
            if let zhHant, !zhHant.isEmpty { return zhHant }
        }
        if let ja, !ja.isEmpty { return ja }
        return fallbackBack
    }

    var primaryBack: String { primaryBack(locale: .current) }

    var fallbackBack: String {
        var parts: [String] = []
        if let pos, !pos.isEmpty { parts.append(pos) }
        parts.append("Longman Communication 9000")
        if let sense { parts.append("sense \(sense)") }
        return parts.joined(separator: " · ")
    }

    func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        if word.lowercased().contains(q) { return true }
        if let ja, ja.lowercased().contains(q) { return true }
        if let zhHans, zhHans.lowercased().contains(q) { return true }
        if let zhHant, zhHant.lowercased().contains(q) { return true }
        if let pos, pos.lowercased().contains(q) { return true }
        return false
    }
}
