import Foundation
import SwiftData

@Model
final class Deck {
    var id: UUID = UUID()
    var title: String = ""
    var languageCode: String = "en"
    var createdAt: Date = Date()
    var isBuiltIn: Bool = false
    /// Optional filter for virtual built-in letter-range decks, e.g. "A-C"
    var letterRange: String?
    /// Optional filter for virtual frequency-band decks: high / medium / low
    var band: String?
    @Relationship(deleteRule: .cascade, inverse: \FlashCard.deck)
    var cards: [FlashCard]? = []

    init(
        title: String,
        languageCode: String = "en",
        isBuiltIn: Bool = false,
        letterRange: String? = nil,
        band: String? = nil
    ) {
        self.id = UUID()
        self.title = title
        self.languageCode = languageCode
        self.createdAt = Date()
        self.isBuiltIn = isBuiltIn
        self.letterRange = letterRange
        self.band = band
        self.cards = []
    }

    var cardList: [FlashCard] { cards ?? [] }

    var learnedCount: Int { cardList.filter(\.isLearned).count }

    var progress: Double {
        guard !cardList.isEmpty else { return 0 }
        return Double(learnedCount) / Double(cardList.count)
    }
}
