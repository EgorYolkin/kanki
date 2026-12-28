import SwiftUI

/// Строка категории на экране «Обучение»: имя, число карточек в сеансе,
/// тап — обучение категории, long-press — контекстное меню.
/// Служебная строка «Без категории» ограничена перемещением карточек.
struct CategorySummaryRow: View {
    let summary: CategorySummary
    let availableDecks: [String]
    let onStudy: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void
    /// Целевая категория; `nil` — «Без категории».
    let onMove: (String?) -> Void

    var body: some View {
        Button(action: onStudy) {
            HStack {
                Label(summary.title, systemImage: summary.deck == nil ? "tray" : "folder")
                    .foregroundStyle(.primary)
                Spacer()
                if summary.dueCount == 0 {
                    Text("Досрочно")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Text("\(summary.dueCount == 0 ? summary.totalCount : summary.dueCount)")
                    .foregroundStyle(.secondary)
                Image(systemName: "play.fill")
                    .font(.caption)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if summary.deck != nil {
                Button("Переименовать…", systemImage: "pencil", action: onRename)
                Button("Удалить", systemImage: "trash", role: .destructive, action: onDelete)
            }
            if summary.deck != nil || !availableDecks.isEmpty {
                moveMenu
            }
        }
    }

    /// Меню перемещения всех карточек категории в другую существующую категорию.
    /// Прямая переприсвойка `card.deck` без записи rename-операции.
    private var moveMenu: some View {
        Menu("Переместить все карточки…", systemImage: "folder.badge.plus") {
            ForEach(availableDecks.filter { $0 != summary.deck }, id: \.self) { deck in
                Button(deck, systemImage: "folder") {
                    onMove(deck)
                }
            }
            if summary.deck != nil {
                Button(CardCategory.noCategoryTitle, systemImage: "tray") {
                    onMove(nil)
                }
            }
        }
    }
}
