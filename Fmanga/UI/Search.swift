import SwiftUI

/// Searches several sites at the same time, or one of them.
struct Search: View {
    let api: Api
    @State private var words = ""
    @State private var asked = ""
    @State private var sources: [Source] = []
    /// nil: the usual ones
    @State private var source: Int?
    @State private var results: Results?
    @State private var running: Task<Void, Never>?
    @State private var busy = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: 0) {
            SearchBox(hint: "Search manga", text: $words) { search(words) }
            if let results, !results.list.isEmpty {
                ScrollView {
                    MangaGrid(api: api, list: results.list, onEnd: more)
                    if busy { ProgressView().tint(.brand).padding(20) }
                }
                .scrollDismissesKeyboard(.immediately)
            } else if busy {
                Loader()
            } else if results != nil {
                ScrollView { Note(text: failed ? "The server could not be reached." : "No manga found.") }
            } else {
                Spacer()
            }
        }
        .page("Search")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Source", selection: $source) {
                        Text(verbatim: "All").tag(Int?.none)
                        ForEach(sources) { Text(verbatim: $0.name).tag(Int?.some($0.id)) }
                    }
                } label: { Icon("list-filter").foregroundStyle(source == nil ? Color.ink : .brand).frame(width: 40, height: 44).contentShape(.rect) }
                    .accessibilityLabel("Source").accessibilityValue(sources.first { $0.id == source }?.name ?? "All")
            }
        }
        .task { if sources.isEmpty { sources = ((try? await api.sources()) ?? []).filter { $0.enabled != false }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } } }
        .onChange(of: source) { if !asked.isEmpty { search(asked) } }
    }

    private func search(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return }
        running?.cancel()
        asked = text
        results = nil
        load(Results(source.map { [$0] } ?? Source.usual))
    }

    private func more() {
        if let results, !busy, !results.open.isEmpty { load(results) }
    }

    private func load(_ before: Results) {
        busy = true
        let api = api, asked = asked
        running = Task {
            var answers: [Int: Found] = [:]
            await withTaskGroup(of: (Int, Found?).self) { group in
                for source in before.open { group.addTask { (source, try? await api.search(source, asked, page: before.page)) } }
                for await (source, found) in group { answers[source] = found }
            }
            if Task.isCancelled { return }
            var new = before
            new.add(answers)
            failed = answers.isEmpty
            results = new
            busy = false
        }
    }
}
