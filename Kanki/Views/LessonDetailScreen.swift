import SwiftUI

struct LessonDetailScreen: View {
    private enum Editor: String, Identifiable {
        case metadata
        case card
        var id: Self { self }
    }

    @Environment(\.dismiss) private var dismiss
    let lessonID: UUID
    @Binding var snapshot: LearningSnapshot
    let availableDecks: [String]
    let onSave: (LessonDraft) throws -> Void
    let onAdd: (String, String, String?) throws -> Void
    let onDelete: () throws -> Void
    let onOpenLesson: (UUID) -> Void
    let onOpenCard: (SessionCard) -> Void
    let onReview: () -> Void
    @State private var editor: Editor?
    @State private var confirmingDelete = false
    @State private var deleteError: String?

    private var lesson: Lesson? {
        snapshot.lessons.first { $0.id == lessonID }
    }

    var body: some View {
        if let lesson {
            List {
                Section {
                    #if os(macOS)
                    // Вкладки занимают место заголовка окна на Mac.
                    Text(lesson.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    #endif
                    if let course = lesson.course {
                        LabeledContent("Курс", value: course)
                    }
                    if let url = lesson.sourceURL {
                        Link(destination: url) {
                            Label("Открыть видео", systemImage: "play.rectangle")
                        }
                    }
                    LessonReviewControls(activeCount: snapshot.reviewCards(forLessonID: lessonID).count, onReview: onReview)
                        .buttonStyle(.borderedProminent)
                }
                Section {
                    Button("Добавить карточку", systemImage: "plus.rectangle") { editor = .card }
                        .accessibilityIdentifier("lessonAddCard")
                    let cards = snapshot.cards(forLessonID: lessonID)
                    ForEach(cards) { card in
                        Button { onOpenCard(card) } label: {
                            HStack {
                                CardQuestionPreview(source: card.question)
                                Spacer()
                                if card.isArchived {
                                    Text("В архиве").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .contentShape(Rectangle())
                            .accessibilityElement(children: .combine)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("lessonCard-\(card.id.uuidString)")
                    }
                } header: {
                    Label("Карточки", systemImage: "rectangle.on.rectangle")
                }
                if let deleteError { Text(deleteError).foregroundStyle(.red) }
            }
            .navigationTitle(lesson.title)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Изменить урок", systemImage: "pencil") { editor = .metadata }
                            .accessibilityIdentifier("lessonEdit")
                        Button("Удалить урок", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                            .accessibilityIdentifier("lessonDelete")
                    } label: {
                        Label("Действия с уроком", systemImage: "ellipsis.circle")
                    }
                    .accessibilityIdentifier("lessonActions")
                }
            }
            .sheet(item: $editor) { editor in
                switch editor {
                case .metadata:
                    LessonFormScreen(snapshot: $snapshot, lesson: lesson, onSave: onSave, onOpen: onOpenLesson)
                case .card:
                    NavigationStack {
                        SessionCardFormScreen(availableDecks: availableDecks, lessonTitle: lesson.title, onSave: onAdd)
                    }
                    .cardSheetSize()
                }
            }
            .alert("Удалить урок?", isPresented: $confirmingDelete) {
                Button("Отмена", role: .cancel) {}
                Button("Удалить урок", role: .destructive) {
                    do { try onDelete() } catch { deleteError = error.localizedDescription }
                }
            } message: {
                Text("Карточки и оценки останутся")
            }
        } else {
            // Урок удалён локально или при загрузке другого снимка.
            Color.clear.onAppear { dismiss() }
        }
    }
}

struct LessonReviewControls: View {
    let activeCount: Int
    let onReview: () -> Void

    var body: some View {
        if activeCount > 0 {
            Button(action: onReview) {
                HStack {
                    Label("Повторить урок", systemImage: "play.fill")
                    Spacer()
                    Text(activeCount, format: .number)
                }
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Повторить урок")
            .accessibilityValue("Активных карточек: \(activeCount)")
            .accessibilityIdentifier("lessonReview")
        }
    }
}
