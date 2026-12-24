import SwiftUI

/// Asks what to do with songs that a playlist has already. An alert cannot appear below a sheet, so every sheet that
/// adds songs brings its own one, and only the topmost shows the question.
private struct DuplicateAlert: ViewModifier {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var localization: LocalizationManager

    @State private var host = UUID()
    /// Stays after the answer, so that the text does not change while the alert fades out.
    @State private var question: DuplicateQuestion?
    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .onAppear { if !library.duplicateHosts.contains(host) { library.duplicateHosts.append(host) } }
            .onDisappear { library.duplicateHosts.removeAll { $0 == host } }
            .onChange(of: library.duplicateQuestion) { _, new in
                guard let new, new.host == host else { return }
                question = new
                isPresented = true
            }
            .alert(title, isPresented: $isPresented) {
                Button(localization[.duplicateSkip], role: .cancel) { answer(addsAnyway: false) }
                Button(localization[.duplicateAdd]) { answer(addsAnyway: true) }
            } message: {
                Text(text)
            }
    }

    private var title: String {
        guard let question, question.tracks.count > 1 else { return localization[.duplicateOne] }
        return String(format: localization[.duplicateMany], question.found.all.count, question.tracks.count)
    }

    /// The schema holds the very same entry only once, so "add anyway" cannot double it.
    private var text: String {
        localization[question?.found.same.isEmpty == false ? .duplicateSameText : .duplicateAlikeText]
    }

    private func answer(addsAnyway: Bool) {
        guard let question else { return }
        library.duplicateQuestion = nil
        Task { await library.answer(question, addsAnyway: addsAnyway) }
    }
}

extension View {
    /// Shows the question of `LibraryStore.offer` on this screen.
    func duplicateQuestions() -> some View { modifier(DuplicateAlert()) }
}
