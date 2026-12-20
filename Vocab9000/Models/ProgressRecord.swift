import Foundation
import SwiftData

/// Per-catalog-word learning + SM-2 spaced repetition state
@Model
final class ProgressRecord {
    var catalogKey: String = ""
    var word: String = ""
    var isLearned: Bool = false
    var updatedAt: Date = Date()

    /// SM-2 ease factor (min 1.3); default 2.5
    var easeFactor: Double = 2.5
    /// Current interval in days
    var intervalDays: Double = 0
    /// Successful repetitions in a row
    var repetitions: Int = 0
    /// When the card becomes due again
    var nextReviewDate: Date?
    var lastReviewed: Date?

    init(catalogKey: String, word: String, isLearned: Bool = false) {
        self.catalogKey = catalogKey
        self.word = word
        self.isLearned = isLearned
        self.updatedAt = Date()
        self.easeFactor = 2.5
        self.intervalDays = 0
        self.repetitions = 0
        self.nextReviewDate = isLearned ? Date() : nil
        self.lastReviewed = nil
    }

    var isDue: Bool {
        guard let next = nextReviewDate else { return false }
        return next <= Date()
    }

    var isNew: Bool { lastReviewed == nil && repetitions == 0 && intervalDays == 0 }

    var srsState: SRSState {
        SRSState(
            easeFactor: easeFactor == 0 ? 2.5 : easeFactor,
            intervalDays: intervalDays,
            repetitions: repetitions,
            nextReviewDate: nextReviewDate,
            lastReviewed: lastReviewed,
            isLearned: isLearned
        )
    }
}
