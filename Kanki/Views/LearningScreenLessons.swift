import SwiftUI

struct LessonCreation: Identifiable {
    let id = UUID()
    let course: String?
}

extension LearningScreen {
    @ViewBuilder
    var lessonHomeSection: some View {
        if let latest = snapshot.latestLesson {
            Section {
                LessonLink(lesson: latest)
                    .accessibilityIdentifier("lessonLatest")
                LessonReviewControls(activeCount: snapshot.reviewCards(forLessonID: latest.id).count) {
                    startLessonReview(latest.id)
                }
                NavigationLink(value: LessonCatalogRoute.catalog) {
                    Label("Все уроки", systemImage: "books.vertical")
                }
                .accessibilityIdentifier("lessonCatalog")
            } header: {
                Label("Последний урок", systemImage: "clock")
            }
        } else {
            Section {
                Button("Создать урок", systemImage: "plus") { lessonCreation = LessonCreation(course: nil) }
                    .accessibilityIdentifier("lessonCreate")
            } header: {
                Label("Уроки", systemImage: "books.vertical")
            }
        }
    }

    @ViewBuilder
    func lessonCatalogDestination(_ route: LessonCatalogRoute) -> some View {
        switch route {
        case .catalog:
            LessonCatalogScreen(snapshot: $snapshot, query: $lessonQuery) { lessonCreation = LessonCreation(course: nil) }
        case .course(let course):
            CourseLessonsScreen(snapshot: $snapshot, course: course) { lessonCreation = LessonCreation(course: course) }
        case .lesson(let id):
            lessonDestination(id)
        }
    }

    func openLesson(_ id: UUID) {
        path.append(LessonCatalogRoute.lesson(id))
    }

    func createLesson(_ draft: LessonDraft) throws {
        let id = UUID()
        var updated = snapshot
        try updated.createLesson(
            id: id,
            title: draft.normalizedTitle,
            course: draft.normalizedCourse,
            sourceURL: draft.sourceURL,
            createdAt: Date()
        )
        try apply(updated)
        openLesson(id)
    }

    func lessonDestination(_ id: UUID) -> some View {
        LessonDetailScreen(
            lessonID: id,
            snapshot: $snapshot,
            availableDecks: availableDecks,
            onSave: { draft in
                var updated = snapshot
                try updated.updateLesson(
                    id: id,
                    title: draft.normalizedTitle,
                    course: draft.normalizedCourse,
                    sourceURL: draft.sourceURL,
                    expectedMetadata: draft.originalMetadata
                )
                try apply(updated)
            },
            onAdd: { question, answer, deck in
                var updated = snapshot
                try updated.addCard(SessionCard(question: question, answer: answer, deck: deck), toLessonID: id)
                try apply(updated)
            },
            onDelete: {
                var updated = snapshot
                try updated.removeLesson(id: id)
                try apply(updated)
            },
            onOpenLesson: openLesson,
            onOpenCard: { selectedCard = $0 },
            onReview: { startLessonReview(id) }
        )
        .id(id)
    }
}
