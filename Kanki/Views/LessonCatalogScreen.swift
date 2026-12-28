import SwiftUI

enum LessonCatalogRoute: Hashable {
    case catalog
    case course(String?)
    case lesson(UUID)
}

struct LessonLink: View {
    let lesson: Lesson

    var body: some View {
        let course = lesson.course ?? Lesson.noCourseTitle
        NavigationLink(value: LessonCatalogRoute.lesson(lesson.id)) {
            VStack(alignment: .leading, spacing: 3) {
                Text(lesson.title).font(.headline)
                Text(course).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel("\(lesson.title), \(course)")
    }
}

struct LessonCatalogScreen: View {
    @Binding var snapshot: LearningSnapshot
    @Binding var query: String
    let onCreate: () -> Void

    var body: some View {
        List {
            #if os(macOS)
            // Вкладки занимают место заголовка окна на Mac.
            Text("Все уроки").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            #endif
            if snapshot.lessons.isEmpty {
                createLessonButton(onCreate)
            } else if query.isEmpty {
                ForEach(snapshot.courseNames, id: \.self) { name in
                    courseLink(name)
                }
                if snapshot.lessons.contains(where: { $0.course == nil }) {
                    courseLink(nil)
                }
            } else {
                let matches = snapshot.matchingLessons(query)
                if matches.isEmpty {
                    SectionIntro(symbol: "magnifyingglass", title: "Уроки не найдены", detail: "Измените название урока или курса.")
                }
                ForEach(matches) { lesson in
                    LessonLink(lesson: lesson)
                }
            }
        }
        .navigationTitle("Все уроки")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if !snapshot.lessons.isEmpty {
                ToolbarItem(placement: .primaryAction) { createLessonButton(onCreate) }
            }
        }
        #if os(iOS)
        // Как в «Все карточки», поиск виден без дополнительного свайпа.
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Поиск урока или курса")
        #else
        .searchable(text: $query, prompt: "Поиск урока или курса")
        #endif
    }

    private func courseLink(_ name: String?) -> some View {
        NavigationLink(value: LessonCatalogRoute.course(name)) {
            Label(name ?? Lesson.noCourseTitle, systemImage: name == nil ? "tray" : "folder")
        }
    }
}

struct CourseLessonsScreen: View {
    @Binding var snapshot: LearningSnapshot
    let course: String?
    let onCreate: () -> Void

    var body: some View {
        let lessons = snapshot.lessons(inCourse: course)
        List {
            #if os(macOS)
            // Вкладки занимают место заголовка окна на Mac.
            Text(course ?? Lesson.noCourseTitle).font(.title2.bold()).accessibilityAddTraits(.isHeader)
            #endif
            if lessons.isEmpty {
                createLessonButton(onCreate)
            }
            ForEach(lessons) { lesson in
                NavigationLink(lesson.title, value: LessonCatalogRoute.lesson(lesson.id))
            }
        }
        .navigationTitle(course ?? Lesson.noCourseTitle)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if !lessons.isEmpty {
                ToolbarItem(placement: .primaryAction) { createLessonButton(onCreate) }
            }
        }
    }
}

private func createLessonButton(_ action: @escaping () -> Void) -> some View {
    Button("Создать урок", systemImage: "plus", action: action)
        .accessibilityIdentifier("lessonCreate")
}
