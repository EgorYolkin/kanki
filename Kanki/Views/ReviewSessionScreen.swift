import SwiftUI

struct ReviewSessionScreen: View {
    let onReview: (SessionCard, RecallRating) throws -> Void
    /// Режим фиксируется при открытии, как и очередь: оценки не меняют его.
    @State private var isAheadReview: Bool
    private let title: String?

    @Environment(\.dismiss) private var dismiss
    @State private var session: ReviewSessionState
    @State private var saveError = ""
    @State private var showSaveError = false

    init(
        cards: [SessionCard],
        isAheadReview: Bool = false,
        title: String? = nil,
        onReview: @escaping (SessionCard, RecallRating) throws -> Void
    ) {
        self.onReview = onReview
        self.title = title
        _isAheadReview = State(initialValue: isAheadReview)
        _session = State(initialValue: ReviewSessionState(cards: cards))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let currentCard = session.currentCard {
                    reviewView(for: currentCard)
                        .id(currentCard.id)
                } else {
                    summaryView
                }
            }
            .navigationTitle(title ?? (isAheadReview ? "Досрочное повторение" : "Повторение"))
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                if session.isFinished {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Готово") { dismiss() }
                            .accessibilityIdentifier("reviewFinish")
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Закрыть") { dismiss() }
                    }
                }
            }
        }
        .cardSheetSize()
        .alert("Не удалось сохранить оценку", isPresented: $showSaveError) {
            Button("Закрыть", role: .cancel) {}
        } message: {
            Text(saveError)
        }
    }

    private func reviewView(for card: SessionCard) -> some View {
        List {
            Section {
                if isAheadReview {
                    Text("Повторяете раньше срока. Оценка изменит дату следующего показа.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("aheadReviewExplanation")
                }
                HStack {
                    Text(session.progressText)
                        .layoutPriority(1)
                        .accessibilityIdentifier("reviewProgress")
                    Spacer()
                    if let deck = card.deck {
                        Text(deck).accessibilityIdentifier("reviewDeck")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            Section {
                CardMarkdownView(source: card.question)
            } header: {
                Label("Вопрос", systemImage: "questionmark.circle")
            }
            if session.isAnswerVisible {
                Section {
                    CardMarkdownView(source: card.answer)
                } header: {
                    Label("Ответ", systemImage: "text.bubble")
                }
                RatingButtons { record($0, for: card) }
            } else {
                RevealAnswerButton { session.revealAnswer() }
            }
        }
    }

    private var summaryView: some View {
        List {
            Section {
                SectionIntro(symbol: "checkmark.circle", title: "Сеанс завершён", detail: "Оценено карточек: \(session.reviewedCount).")
                    .frame(maxWidth: .infinity)
            }
            Section {
                ForEach(session.summaryRows, id: \.rating) { row in
                    LabeledContent(row.rating.title, value: "\(row.count)")
                }
            } header: {
                Label("Оценки", systemImage: "chart.bar")
            }
        }
    }

    private func record(_ rating: RecallRating, for card: SessionCard) {
        guard session.currentCard?.id == card.id, session.isAnswerVisible else { return }
        do {
            try onReview(card, rating)
            _ = session.record(rating)
        } catch {
            saveError = error.localizedDescription
            showSaveError = true
        }
    }
}

struct RevealAnswerButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Показать ответ").frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.borderedProminent)
    }
}

struct RatingButtons: View {
    var identifierPrefix = "rating"
    let onRate: (RecallRating) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttons }
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    button(.again)
                    button(.hard)
                }
                GridRow {
                    button(.good)
                    button(.easy)
                }
            }
            VStack(spacing: 8) { buttons }
        }
        .buttonStyle(.bordered)
    }

    private var buttons: some View {
        ForEach(RecallRating.allCases, id: \.self) { rating in
            button(rating)
        }
    }

    private func button(_ rating: RecallRating) -> some View {
        Button { onRate(rating) } label: {
            Text(rating.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .tint(rating.tint)
        .accessibilityIdentifier("\(identifierPrefix)-\(rating.rawValue)")
    }
}
