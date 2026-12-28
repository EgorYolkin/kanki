import SwiftUI

struct SessionCardScreen: View {
    /// Отображаемая копия: после правки или смены категории обновляется локально,
    /// не полагаясь на повторное создание sheet с тем же идентификатором.
    @State private var displayedCard: SessionCard
    let history: [SessionReview]
    @State private var isAnswerVisible = false
    @State private var didSubmitRating = false
    @State private var saveError = ""
    @State private var showSaveError = false
    @State private var isConfirmingDeletion = false
    @State private var showsHistory = false
    @Environment(\.dismiss) private var dismiss
    let availableDecks: [String]
    let onReview: (SessionCard, RecallRating) throws -> Void
    /// Смена категории возвращает обновлённую карточку (или `nil`, если ничего не изменилось).
    let onChangeDeck: (String?) throws -> SessionCard?
    /// Сохранение правки вопроса, ответа и категории.
    let onUpdate: (String, String, String?) throws -> SessionCard?
    let onDelete: () throws -> Void

    init(
        card: SessionCard,
        history: [SessionReview],
        availableDecks: [String],
        onReview: @escaping (SessionCard, RecallRating) throws -> Void,
        onChangeDeck: @escaping (String?) throws -> SessionCard?,
        onUpdate: @escaping (String, String, String?) throws -> SessionCard?,
        onDelete: @escaping () throws -> Void
    ) {
        _displayedCard = State(initialValue: card)
        self.history = history
        self.availableDecks = availableDecks
        self.onReview = onReview
        self.onChangeDeck = onChangeDeck
        self.onUpdate = onUpdate
        self.onDelete = onDelete
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Menu {
                        Picker("", selection: Binding(get: { displayedCard.deck }, set: { changeDeck(to: $0) })) {
                            ForEach(availableDecks, id: \.self) { deck in
                                Label(deck, systemImage: "folder").tag(String?.some(deck))
                            }
                            Label(CardCategory.noCategoryTitle, systemImage: "tray").tag(String?.none)
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Label(displayedCard.deck ?? CardCategory.noCategoryTitle, systemImage: displayedCard.deck == nil ? "tray" : "folder")
                            .font(.caption)
                    }
                    .accessibilityIdentifier("cardDeckChip")
                    NavigationLink {
                        SessionCardFormScreen(
                            availableDecks: availableDecks,
                            draft: CardDraft(card: displayedCard),
                            commitTitle: "Сохранить"
                        ) { question, answer, deck in
                            if let updated = try onUpdate(question, answer, deck) {
                                displayedCard = updated
                            }
                        }
                    } label: {
                        Label("Изменить карточку", systemImage: "pencil")
                    }
                    .accessibilityIdentifier("editSessionCard")
                }
                Section {
                    CardMarkdownView(source: displayedCard.question)
                } header: {
                    Label("Вопрос", systemImage: "questionmark.circle")
                }
                if isAnswerVisible {
                    Section {
                        CardMarkdownView(source: displayedCard.answer)
                    } header: {
                        Label("Ответ", systemImage: "text.bubble")
                    }
                } else {
                    RevealAnswerButton { isAnswerVisible = true }
                }
                if displayedCard.isArchived {
                    Text("В архиве").foregroundStyle(.secondary)
                } else if isAnswerVisible {
                    RatingButtons(onRate: submitRating)
                }
                if !history.isEmpty {
                    Section {
                        ForEach(history.indices.prefix(showsHistory ? history.count : 5), id: \.self) { index in
                            let review = history[index]
                            LabeledContent(review.rating.title,
                                           value: review.reviewedAt.formatted(.dateTime.locale(Locale.current)))
                        }
                        if history.count > 5 {
                            Button(showsHistory ? "Свернуть" : "Показать всю историю") { showsHistory.toggle() }
                        }
                    } header: {
                        Label("История повторений", systemImage: "clock.arrow.circlepath")
                    }
                }
                Section {
                    Button("Удалить карточку", systemImage: "trash", role: .destructive) {
                        isConfirmingDeletion = true
                    }
                    .accessibilityIdentifier("deleteSessionCard")
                }
            }
            .navigationTitle("Карточка")
            .toolbarTitleDisplayMode(.inline)
            .onAppear {
                isAnswerVisible = false
                didSubmitRating = false
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }
                }
            }
        }
        .cardSheetSize()
        .alert("Удалить карточку и историю повторений?", isPresented: $isConfirmingDeletion) {
            Button("Удалить карточку", role: .destructive) {
                do {
                    try onDelete()
                    dismiss()
                } catch {
                    saveError = error.localizedDescription
                    showSaveError = true
                }
            }
            Button("Отмена", role: .cancel) {}
        }
        .alert("Не удалось сохранить изменение", isPresented: $showSaveError) {
            Button("Закрыть", role: .cancel) {}
        } message: {
            Text(saveError)
        }
    }

    private func submitRating(_ rating: RecallRating) {
        guard !didSubmitRating else { return }
        didSubmitRating = true
        do {
            try onReview(displayedCard, rating)
            dismiss()
        } catch {
            didSubmitRating = false
            saveError = error.localizedDescription
            showSaveError = true
        }
    }

    private func changeDeck(to deck: String?) {
        guard deck != displayedCard.deck else { return }
        do {
            if let updated = try onChangeDeck(deck) {
                displayedCard = updated
            }
        } catch {
            saveError = error.localizedDescription
            showSaveError = true
        }
    }
}
