import SwiftUI
import SwiftData

struct StudySessionView: View {
    let deck: Deck
    @EnvironmentObject private var catalog: CatalogStore
    @Environment(\.modelContext) private var context

    @State private var items: [StudyItem] = []
    @State private var index = 0
    @State private var showBack = false
    @State private var sessionGraded = 0
    @State private var dueAtStart = 0
    @State private var dragOffset: CGSize = .zero
    @State private var flyOut: CGFloat = 0
    @State private var liveBack: String = ""
    @State private var liveExample: String = ""
    @State private var livePhonetic: String = ""
    @State private var lastIntervalHint: String?
    @State private var undoSnapshot: GradeSnapshot?
    @State private var undoIndex: Int?
    @State private var undoCard: FlashCard?

    private var current: StudyItem? {
        guard items.indices.contains(index) else { return nil }
        return items[index]
    }

    var body: some View {
        VStack(spacing: 20) {
            header

            if let card = current {
                cardFace(card)
                Text("\(index + 1) / \(items.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if showBack {
                    gradeRow(for: card)
                } else {
                    HStack(spacing: 14) {
                        Button {
                            flip()
                        } label: {
                            Label(L10n.t("study.flip"), systemImage: "rectangle.on.rectangle.angled")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AppTheme.brand)

                        Button {
                            SpeechService.shared.speak(card.front, languageCode: deck.languageCode)
                        } label: {
                            Label(L10n.t("study.speak"), systemImage: "speaker.wave.2.fill")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal)
                    Text(L10n.t("study.hint_gesture"))
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                if undoSnapshot != nil {
                    Button {
                        undoLastGrade()
                    } label: {
                        Label(L10n.t("study.undo"), systemImage: "arrow.uturn.backward")
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                ContentUnavailableView(
                    items.isEmpty ? L10n.t("study.done_none") : L10n.t("study.session_done"),
                    systemImage: "checkmark.circle.fill",
                    description: Text(sessionSummary)
                )
                .transition(.scale.combined(with: .opacity))
            }

            Spacer()
        }
        .navigationTitle(deck.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { reload() }
        .task(id: current?.id) {
            await prefetchDefinition()
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            ProgressView(
                value: Double(min(index, items.count)),
                total: Double(max(items.count, 1))
            )
            .tint(AppTheme.brand)
            .animation(.easeInOut, value: index)
            .padding(.horizontal)

            HStack {
                Label(L10n.format("study.due_label", dueAtStart), systemImage: "clock.badge.exclamationmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(dueAtStart > 0 ? AppTheme.again : .secondary)
                Spacer()
                if let hint = lastIntervalHint {
                    Text(L10n.format("study.prev", hint))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal)
        }
    }

    private var sessionSummary: String {
        if items.isEmpty {
            if let next = SeedService.nextDueDate(for: deck, catalog: catalog, context: context) {
                return L10n.format("study.next_due", Self.dueFormatter.string(from: next))
            }
            return L10n.t("study.add_cards_hint")
        }
        return L10n.format("study.reviewed", sessionGraded)
    }

    private static let dueFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = .autoupdatingCurrent
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    private func cardFace(_ card: StudyItem) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.15), radius: 20, y: 10)

            VStack(spacing: 12) {
                statusChip(for: card)
                HStack(spacing: 8) {
                    if let pos = card.pos, !showBack {
                        Text(pos)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.brand)
                    }
                    if let sense = card.sense, !sense.isEmpty {
                        Text(L10n.format("catalog.sense", sense))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.brand)
                    }
                }
                if let phonetic = displayPhonetic(for: card), !showBack {
                    Text(phonetic)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if showBack {
                    Text(japaneseBack(for: card))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.4)
                        .padding(.horizontal, 8)
                    if let en = englishExtra(for: card) {
                        Text(en)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }
                    if let example = displayExample(for: card) {
                        Text(example)
                            .font(.callout.italic())
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }
                } else {
                    Text(card.front)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.4)
                        .padding(.horizontal, 8)
                }
            }
            .padding(28)
            .rotation3DEffect(
                .degrees(showBack ? 180 : 0),
                axis: (x: 0, y: 1, z: 0),
                perspective: 0.6
            )
            .scaleEffect(x: showBack ? -1 : 1)
        }
        .frame(maxWidth: .infinity, minHeight: 280)
        .padding(.horizontal)
        .offset(x: dragOffset.width + flyOut)
        .rotationEffect(.degrees(Double(dragOffset.width / 20)))
        .gesture(
            DragGesture()
                .onChanged { dragOffset = $0.translation }
                .onEnded { value in
                    if abs(value.translation.width) > 120 {
                        grade(value.translation.width > 0 ? .good : .again)
                    } else {
                        withAnimation(.spring()) { dragOffset = .zero }
                    }
                }
        )
        .onTapGesture { flip() }
        .id(card.id)
    }

    private func statusChip(for card: StudyItem) -> some View {
        Group {
            if card.isNew {
                Text(L10n.t("study.new"))
            } else if card.isDue {
                Text(L10n.t("study.review"))
            } else {
                Text(L10n.t("study.learning"))
            }
        }
        .font(.caption2.weight(.bold))
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(AppTheme.brand.opacity(0.15)))
        .foregroundStyle(AppTheme.brand)
    }

    private func gradeRow(for card: StudyItem) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                gradeButton(.again, previewDays: 0)
                gradeButton(.hard, previewDays: max(1, card.intervalDays * 1.2))
                gradeButton(.good, previewDays: card.repetitions == 0 ? 1 : max(1, card.intervalDays * max(card.easeFactor, 2.5)))
                gradeButton(.easy, previewDays: card.repetitions == 0 ? 4 : max(1, card.intervalDays * max(card.easeFactor, 2.5) * 1.3))
            }
            .padding(.horizontal, 12)

            Button {
                SpeechService.shared.speak(card.front, languageCode: deck.languageCode)
            } label: {
                Label(L10n.t("study.speak"), systemImage: "speaker.wave.2.fill")
            }
            .buttonStyle(.bordered)
        }
    }

    private func gradeButton(_ grade: SRSGrade, previewDays: Double) -> some View {
        let hint = SRSService.formatIntervalHint(days: previewDays, grade: grade)
        return Button {
            self.grade(grade)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: grade.systemImage)
                Text(grade.label)
                    .font(.caption2.weight(.semibold))
                Text(hint)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint(for: grade))
    }

    private func tint(for grade: SRSGrade) -> Color {
        switch grade {
        case .again: return AppTheme.again
        case .hard: return .yellow
        case .good: return AppTheme.learned
        case .easy: return .blue
        }
    }

    private func reload() {
        let queue = SeedService.studyQueue(for: deck, catalog: catalog, context: context, capped: true)
        dueAtStart = queue.filter(\.isDue).count
        items = queue
        index = 0
        showBack = false
        liveBack = ""
        liveExample = ""
        livePhonetic = ""
        sessionGraded = 0
        lastIntervalHint = nil
        undoSnapshot = nil
        undoIndex = nil
        undoCard = nil
    }

    private func japaneseBack(for card: StudyItem) -> String {
        if let fc = card.flashCard, !fc.back.isEmpty { return fc.back }
        if !card.back.isEmpty { return card.back }
        if let ja = card.ja, !ja.isEmpty { return ja }
        return card.back
    }

    private func englishExtra(for card: StudyItem) -> String? {
        let text = liveBack.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text == japaneseBack(for: card) { return nil }
        return text
    }

    private func displayPhonetic(for card: StudyItem) -> String? {
        if !livePhonetic.isEmpty { return livePhonetic }
        return card.phonetic
    }

    private func displayExample(for card: StudyItem) -> String? {
        if let example = card.example, !example.isEmpty { return example }
        let text = liveExample.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private func flip() {
        withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) {
            showBack.toggle()
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func grade(_ grade: SRSGrade) {
        guard let card = current else { return }
        let snapshot = SeedService.snapshot(for: card, context: context)
        let dir: CGFloat = (grade == .again || grade == .hard) ? -1 : 1
        withAnimation(.easeIn(duration: 0.25)) {
            flyOut = dir * 500
            dragOffset = .zero
        }
        let preview = SRSService.schedule(
            state: SRSState(
                easeFactor: card.easeFactor,
                intervalDays: card.intervalDays,
                repetitions: card.repetitions,
                nextReviewDate: card.nextReviewDate,
                lastReviewed: nil,
                isLearned: card.isLearned
            ),
            grade: grade
        )
        lastIntervalHint = grade == .again
            ? L10n.t("srs.hint_lt10m")
            : L10n.format("srs.hint_nd", max(1, Int(preview.intervalDays.rounded())))

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            SeedService.applyGrade(
                catalogKey: card.catalogKey,
                word: card.front,
                grade: grade,
                flashCard: card.flashCard,
                context: context
            )
            undoSnapshot = snapshot
            undoIndex = index
            undoCard = card.flashCard
            WidgetDataStore.publish(catalog: catalog, context: context)
            let due = StatsService.snapshot(catalog: catalog, context: context).dueToday
            NotificationService.syncFromSettings(dueToday: due)
            sessionGraded += 1
            showBack = false
            liveBack = ""
            liveExample = ""
            livePhonetic = ""
            flyOut = 0
            if index < items.count - 1 {
                index += 1
            } else {
                index = items.count
            }
            UINotificationFeedbackGenerator()
                .notificationOccurred(grade == .again ? .warning : .success)
        }
    }

    private func undoLastGrade() {
        guard let snapshot = undoSnapshot, let previous = undoIndex else { return }
        SeedService.restore(snapshot, flashCard: undoCard, context: context)
        index = previous
        showBack = true
        sessionGraded = max(0, sessionGraded - 1)
        lastIntervalHint = nil
        undoSnapshot = nil
        undoIndex = nil
        undoCard = nil
        WidgetDataStore.publish(catalog: catalog, context: context)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func prefetchDefinition() async {
        guard let card = current else { return }
        liveBack = ""
        liveExample = card.example ?? ""
        livePhonetic = card.phonetic ?? ""
        if let hit = DefinitionService.shared.cached(word: card.front, context: context) {
            liveBack = hit.definition
            if liveExample.isEmpty { liveExample = hit.example ?? "" }
            if livePhonetic.isEmpty { livePhonetic = hit.phonetic ?? "" }
            return
        }
        let result = await DefinitionService.shared.definition(for: card.front, context: context)
        if !result.text.isEmpty {
            liveBack = result.text
        }
        if liveExample.isEmpty { liveExample = result.example ?? "" }
        if livePhonetic.isEmpty { livePhonetic = result.phonetic ?? "" }
    }
}

/// Study tab hub: due counts + continue into a deck session
struct ContinueStudyView: View {
    @Environment(\.modelContext) private var context
    @EnvironmentObject private var catalog: CatalogStore
    @Query(sort: \Deck.createdAt, order: .reverse) private var decks: [Deck]
    @Query private var reviewDays: [ReviewDay]

    private static let dueFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = .autoupdatingCurrent
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summaryCard
                    ForEach(studyTargets) { target in
                        NavigationLink {
                            StudySessionView(deck: target.deck)
                        } label: {
                            DeckRowCard(
                                title: displayDeckTitle(target.deck),
                                subtitle: subtitle(for: target),
                                progress: target.total == 0 ? 0 : Double(target.learned) / Double(target.total),
                                learned: target.learned,
                                total: target.total,
                                badge: target.due > 0 ? L10n.format("study.due_badge_short", target.due) : (target.deck.isBuiltIn ? "L9000" : "MY")
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding()
            }
            .background(AppTheme.pageBg)
            .navigationTitle(L10n.t("tab.study"))
            .overlay {
                if studyTargets.isEmpty {
                    ContentUnavailableView(
                        L10n.t("study.no_decks"),
                        systemImage: "book",
                        description: Text(L10n.t("study.no_decks_hint"))
                    )
                }
            }
        }
    }

    private var reviewedToday: Int {
        let key = ReviewDay.key(for: Date())
        if let row = reviewDays.first(where: { $0.dayKey == key }) {
            return row.reviewCount
        }
        return StatsService.snapshot(catalog: catalog, context: context).reviewedToday
    }

    private var summaryCard: some View {
        let due = studyTargets.reduce(0) { $0 + $1.due }
        let nextDates = studyTargets.compactMap(\.nextDue)
        let next = nextDates.min()
        let goal = SettingsStore.dailyGoal
        return VStack(alignment: .leading, spacing: 8) {
            Text(L10n.t("study.today"))
                .font(.headline)
            Text(L10n.format("study.due_count", due))
                .font(.title2.bold())
                .foregroundStyle(due > 0 ? AppTheme.again : AppTheme.learned)
            Text(L10n.format("study.goal_progress", reviewedToday, goal))
                .font(.subheadline.weight(.semibold))
            ProgressView(value: Double(min(reviewedToday, goal)), total: Double(max(goal, 1)))
                .tint(AppTheme.brand)
            if let next {
                Text(L10n.format("study.next_scheduled", Self.dueFormatter.string(from: next)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if due == 0 {
                Text(L10n.t("study.all_caught_up"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(L10n.t("study.srs_blurb"))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppTheme.cardFill)
        )
    }

    private struct StudyTarget: Identifiable {
        var id: UUID { deck.id }
        let deck: Deck
        let due: Int
        let learned: Int
        let total: Int
        let nextDue: Date?
    }

    private var studyTargets: [StudyTarget] {
        decks.map { deck in
            let due = SeedService.dueCount(for: deck, catalog: catalog, context: context)
            let stats: (Int, Int)
            if deck.isBuiltIn {
                let s = SeedService.builtInStats(for: deck, catalog: catalog, context: context)
                stats = (s.learned, s.total)
            } else {
                stats = (deck.learnedCount, deck.cardList.count)
            }
            let next = SeedService.nextDueDate(for: deck, catalog: catalog, context: context)
            return StudyTarget(deck: deck, due: due, learned: stats.0, total: stats.1, nextDue: next)
        }
        .sorted { a, b in
            if a.due != b.due { return a.due > b.due }
            return a.deck.title < b.deck.title
        }
    }

    private func subtitle(for target: StudyTarget) -> String {
        if target.due > 0 {
            return L10n.format("study.review_subtitle", target.due)
        }
        if let next = target.nextDue {
            return L10n.format("study.next_review", Self.dueFormatter.string(from: next))
        }
        return target.deck.isBuiltIn ? L10n.t("study.virtual_no_due") : AppTheme.languageLabel(target.deck.languageCode)
    }

    private func displayDeckTitle(_ deck: Deck) -> String {
        AppTheme.localizedDeckTitle(deck.title)
    }
}
