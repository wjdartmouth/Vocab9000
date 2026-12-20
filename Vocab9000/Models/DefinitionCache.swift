import Foundation
import SwiftData

@Model
final class DefinitionCache {
    var word: String = ""
    var definition: String = ""
    var phonetic: String?
    var example: String?
    var fetchedAt: Date = Date()

    init(word: String, definition: String, phonetic: String? = nil, example: String? = nil) {
        self.word = word.lowercased()
        self.definition = definition
        self.phonetic = phonetic
        self.example = example
        self.fetchedAt = Date()
    }
}
