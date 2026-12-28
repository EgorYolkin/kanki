import SwiftUI

/// Плоский список всех карточек с поиском и чипами-фильтрами по категории.
/// Открытие карточки делегируется экрану «Обучение» через `onOpen`.
struct AllCardsScreen: View {
    @Binding var snapshot: LearningSnapshot
    @Binding var clock: Date
    let onOpen: (SessionCard) -> Void
    /// Архивирование и возврат карточки; ошибки сохранения показываются алертом.
    let onSetArchived: (SessionCard, Bool) throws -> Void
    let onDelete: (SessionCard) throws -> Void

    @State private var searchQuery = ""
    @State private var selectedDeck: String?
    /// Показывать архивные карточки вместо активных.
    @State private var showsArchive = false
    @State private var cardPendingDeletion: SessionCard?
    @State private var saveError: String?

    private func filteredCards(in scopeCards: [SessionCard]) -> [SessionCard] {
        let scoped: [SessionCard]
        if let deck = selectedDeck {
            // Архивные карточки уже отобраны `scopeCards`, повторно их не фильтруем.
            scoped = CardCategory.cards(scopeCards, inDeck: deck, includingArchived: true)
        } else {
            scoped = scopeCards
        }
        return CardSearch.filter(scoped, matching: searchQuery)
    }

    var body: some View {
        let scopeCards = CardCategory.cards(snapshot.cards, archived: showsArchive)
        let results = filteredCards(in: scopeCards)
        let names = CardCategory.deckNames(in: scopeCards)
        let hasArchivedCards = snapshot.cards.contains(where: \.isArchived)
        List {
            Section {
                ForEach(results) { card in
                    VStack(alignment: .leading, spacing: 4) {
                        Button {
                            onOpen(card)
                        } label: {
                            CardQuestionPreview(source: card.question)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Text(dueText(for: card))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            cardPendingDeletion = card
                        } label: {
                            Label("Удалить", systemImage: "trash")
                        }
                        .accessibilityIdentifier("deleteCardSwipe")
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button {
                            setArchived(card, !card.isArchived)
                        } label: {
                            if card.isArchived {
                                Label("Вернуть", systemImage: "tray.and.arrow.up")
                            } else {
                                Label("В архив", systemImage: "archivebox")
                            }
                        }
                        .tint(.orange)
                        .accessibilityIdentifier("archiveCardSwipe")
                    }
                }
                if results.isEmpty {
                    if showsArchive && !hasArchivedCards {
                        SectionIntro(symbol: "archivebox", title: "Архив пуст", detail: "Здесь будут карточки, снятые с повторения.")
                    } else if !showsArchive && scopeCards.isEmpty {
                        SectionIntro(
                            symbol: "rectangle.stack",
                            title: "Нет активных карточек",
                            detail: hasArchivedCards ? "Верните карточку из архива для повторения." : "Добавьте карточку на экране «Обучение»."
                        )
                    } else {
                        SectionIntro(symbol: "magnifyingglass", title: "Ничего не найдено", detail: "Измените запрос или фильтр.")
                    }
                }
            } header: {
                HStack {
                    if !names.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                deckChip(title: "Все", value: nil)
                                ForEach(names, id: \.self) { deck in
                                    deckChip(title: deck, value: deck)
                                }
                            }
                        }
                    }
                    if hasArchivedCards || showsArchive {
                        archiveChip
                    }
                }
                .textCase(nil)
            }
        }
        .onChange(of: names) { _, names in
            if let selectedDeck, !names.contains(selectedDeck) {
                self.selectedDeck = nil
            }
        }
        .navigationTitle("Все карточки")
        .toolbarTitleDisplayMode(.inline)
        .onChange(of: showsArchive) { _, _ in
            selectedDeck = nil
        }
        .alert("Удалить карточку и историю повторений?", isPresented: isConfirmingDeletion) {
            Button("Удалить карточку", role: .destructive) {
                guard let card = cardPendingDeletion else { return }
                cardPendingDeletion = nil
                do {
                    try onDelete(card)
                } catch {
                    saveError = error.localizedDescription
                }
            }
            Button("Отмена", role: .cancel) {
                cardPendingDeletion = nil
            }
        }
        .alert("Не удалось сохранить изменение", isPresented: isSaveErrorPresented) {
            Button("Закрыть", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
        #if os(iOS)
        // На iOS 26 поиск по умолчанию сворачивается и не находится в иерархии,
        // пока экран не прокрутят; в drawer он виден сразу.
        .searchable(
            text: $searchQuery,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Поиск по карточкам"
        )
        #else
        .searchable(text: $searchQuery, prompt: "Поиск по карточкам")
        #endif
    }

    private var archiveChip: some View {
        Button { showsArchive.toggle() } label: {
            Label("Архив", systemImage: "archivebox")
                .fixedSize()
        }
        .buttonStyle(.bordered)
        .tint(showsArchive ? Color.accentColor : .secondary)
        .accessibilityAddTraits(showsArchive ? .isSelected : [])
        .accessibilityIdentifier("archiveFilterChip")
        .accessibilityLabel("Фильтр: Архив")
    }

    private var isConfirmingDeletion: Binding<Bool> {
        Binding(
            get: { cardPendingDeletion != nil },
            set: { if !$0 { cardPendingDeletion = nil } }
        )
    }

    private var isSaveErrorPresented: Binding<Bool> {
        Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )
    }

    private func setArchived(_ card: SessionCard, _ archived: Bool) {
        do {
            try onSetArchived(card, archived)
        } catch {
            saveError = error.localizedDescription
        }
    }

    private func deckChip(title: String, value: String?) -> some View {
        let isSelected = selectedDeck == value
        return Button(title) { selectedDeck = value }
            .buttonStyle(.bordered)
            .tint(isSelected ? Color.accentColor : .secondary)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityLabel("Фильтр: \(title)")
    }

    private func dueText(for card: SessionCard) -> String {
        if card.isArchived {
            return "В архиве"
        }
        guard let schedule = snapshot.schedules[card.id] else {
            return "Новая — к повторению"
        }
        switch schedule.status(at: clock) {
        case .new:
            return "Новая — к повторению"
        case .due:
            return "Пора повторить"
        case .scheduled(let date):
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = Locale.current
            formatter.unitsStyle = .full
            formatter.dateTimeStyle = .named
            return "Следующий показ: \(formatter.localizedString(for: date, relativeTo: clock))"
        }
    }
}
