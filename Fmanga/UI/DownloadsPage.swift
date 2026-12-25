import SwiftUI

/// The chapters the server is getting, and the ones it has.
struct DownloadsPage: View {
    let api: Api
    @State private var downloads: Downloads?
    @State private var failed: String?
    @State private var opening = false
    @State private var reading: Reading?
    @State private var message: String?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                if let downloads {
                    let queued = downloads.queued ?? [], done = downloads.downloaded ?? []
                    head("Queued Downloads (\(queued.count))")
                    if queued.isEmpty { empty("No queued chapters.") }
                    ForEach(queued, id: \.chapterId) { chapter in
                        NavigationLink(value: Route.manga(chapter.mangaId, chapter.mangaTitle)) { row(chapter, "Queued", .waiting) }.buttonStyle(.plain)
                    }
                    head("Downloaded Chapters (\(done.count))").padding(.top, 14)
                    if done.isEmpty { empty("No downloaded chapters yet.") }
                    ForEach(done, id: \.chapterId) { chapter in
                        Button { open(chapter) } label: { row(chapter, "\(chapter.pageCount ?? 0) pages", .good) }.buttonStyle(.plain)
                    }
                } else if let failed {
                    Note(text: failed)
                } else {
                    Loader().padding(40)
                }
            }
            .padding(12)
            .frame(maxWidth: 820).frame(maxWidth: .infinity)
        }
        .page("Downloads")
        .toast($message)
        .task(id: phase == .active && reading == nil) {
            while !Task.isCancelled, phase == .active, reading == nil {
                await load()
                try? await Task.sleep(for: .seconds(3))
            }
        }
        .fullScreenCover(item: $reading) { Reader(api: api, manga: $0.title, shelf: $0.shelf) }
    }

    private func load() async {
        do {
            let new = try await api.downloads()
            if new != downloads { downloads = new }
            failed = nil
        } catch {
            if !Task.isCancelled { failed = "Error: \(error.localizedDescription)" }
        }
    }

    private func open(_ chapter: Saved) {
        if opening { return }
        opening = true
        Task {
            // the other chapters too, for the way to the next one
            if let shelf = Shelf((try? await api.chapters(chapter.mangaId)) ?? [], at: chapter.chapterId) { reading = Reading(shelf: shelf, title: chapter.mangaTitle) } else { message = "This chapter could not be opened." }
            opening = false
        }
    }

    private func head(_ text: String) -> some View { Text(verbatim: text).font(.subheadline.weight(.semibold)).accessibilityAddTraits(.isHeader) }
    private func empty(_ text: String) -> some View { Text(verbatim: text).font(.footnote).foregroundStyle(Color.muted) }

    private func row(_ chapter: Saved, _ note: String, _ tint: Color) -> some View {
        HStack(spacing: 10) {
            Text(verbatim: chapter.name).font(.footnote.weight(.semibold)).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: note).font(.caption).foregroundStyle(tint)
        }
        .padding(12).background(Color.surface, in: .rect(cornerRadius: 10)).overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.line) }.contentShape(.rect)
    }
}
