import SwiftUI

/// One manga and its chapters.
struct MangaPage: View {
    let api: Api
    let id: Int
    let title: String
    @State private var manga: Manga?
    @State private var chapters: [Chapter]?
    @State private var failed: String?
    @State private var newestFirst = true
    @State private var inLibrary: Bool?
    @State private var saving = false
    @State private var refreshing = false
    @State private var asking = false
    @State private var whole = false
    /// asked for on this page, and not there yet
    @State private var queued: Set<Int> = []
    @State private var reading: Reading?
    @State private var message: String?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                hero.padding(12)
                if let chapters {
                    if chapters.isEmpty { Note(text: "No chapters found.") }
                    ForEach(newestFirst ? chapters : chapters.reversed()) { chapter in
                        row(chapter)
                        Divider().overlay(Color.line).padding(.leading, 16)
                    }
                } else if let failed {
                    Note(text: failed)
                } else {
                    Loader().padding(40)
                }
            }
            .frame(maxWidth: 820).frame(maxWidth: .infinity)
        }
        .refreshable { await load(refresh: true) }
        .page("")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                IconButton(icon: "download", label: "Download chapters") { asking = true }.disabled(chapters == nil)
                IconButton(icon: "arrow-up-down", label: newestFirst ? "Oldest first" : "Newest first") { newestFirst.toggle() }
                Button(action: keep) { Icon(inLibrary == true ? "bookmark-filled" : "bookmark").foregroundStyle(inLibrary == true ? Color.brand : .ink).frame(width: 40, height: 44).contentShape(.rect) }
                    .buttonStyle(.plain).disabled(inLibrary == nil || saving).accessibilityLabel(inLibrary == true ? "Remove from List" : "Add to List")
            }
        }
        .confirmationDialog("Download Chapters", isPresented: $asking, titleVisibility: .visible) {
            Button("All Missing Chapters") { download(missing) }
            Button("Latest Chapter Only") { download(Array((chapters ?? []).prefix(1).map(\.id).filter(missing.contains))) }
        }
        .toast($message)
        .task(id: phase == .active && reading == nil) {
            guard phase == .active, reading == nil else { return }
            await load()
            while !Task.isCancelled { // as long as something is on its way
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled, !queued.isEmpty { await load() }
            }
        }
        .fullScreenCover(item: $reading) { Reader(api: api, manga: manga?.title ?? title, shelf: $0.shelf) }
    }

    private var missing: [Int] { (chapters ?? []).filter { $0.isDownloaded != true && !queued.contains($0.id) }.map(\.id) }

    private var hero: some View {
        HStack(alignment: .top, spacing: 12) {
            Cover(url: api.cover(id)).frame(width: 96, height: 144).clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: manga?.title ?? title).font(.headline).accessibilityAddTraits(.isHeader)
                Text(verbatim: manga.map { [$0.credits, chapters.map { "\($0.count) chapters" } ?? ""].filter { !$0.isEmpty }.joined(separator: " • ") } ?? "Loading...").font(.caption).foregroundStyle(Color.muted)
                if let words = manga?.description, !words.isEmpty {
                    Text(verbatim: words).font(.caption).foregroundStyle(Color(hex: 0xCBD5E1)).lineLimit(whole ? nil : 5)
                        .contentShape(.rect).onTapGesture { withAnimation { whole.toggle() } }.accessibilityHint(whole ? "Shows less" : "Shows all of it")
                }
                Button { Task { await load(refresh: true) } } label: {
                    HStack(spacing: 6) {
                        if refreshing { ProgressView().controlSize(.mini) } else { Icon("refresh-cw", size: 13) }
                        Text(verbatim: "Refresh Chapters").font(.caption.weight(.semibold))
                    }
                    .padding(.horizontal, 12).frame(minHeight: 32).background(Color.raised, in: .capsule).frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).disabled(refreshing)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.brand) }
    }

    private func row(_ chapter: Chapter) -> some View {
        HStack(spacing: 0) {
            Button { if let shelf = Shelf(chapters ?? [], at: chapter.id) { reading = Reading(shelf: shelf) } } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: chapter.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                    if chapter.isDownloaded == true { Text(verbatim: "Downloaded").font(.caption).foregroundStyle(Color.good) } else if queued.contains(chapter.id) { Text(verbatim: "Queued").font(.caption).foregroundStyle(Color.waiting) }
                }
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).padding(.leading, 16).contentShape(.rect)
            }
            .buttonStyle(.plain)
            if missing.contains(chapter.id) {
                Button { download([chapter.id]) } label: { Icon("download", size: 17).foregroundStyle(Color.muted).frame(width: 52, height: 52).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel("Download \(chapter.name)")
            }
        }
    }

    private func load(refresh: Bool = false) async {
        if refresh { refreshing = true }
        defer { if refresh { refreshing = false } }
        async let detail = try? api.manga(id)
        do {
            let new = try await api.chapters(id, refresh: refresh)
            if Task.isCancelled { return }
            if new != chapters { chapters = new }
            queued.subtract(new.filter { $0.isDownloaded == true }.map(\.id))
            failed = nil
        } catch {
            if Task.isCancelled { return }
            failed = "Error: \(error.localizedDescription)"
            if chapters != nil, refresh { message = failed }
        }
        if let new = await detail, !Task.isCancelled {
            if new != manga { manga = new }
            if !saving, inLibrary != new.inLibrary { inLibrary = new.inLibrary }
        }
    }

    private func download(_ wanted: [Int]) {
        if wanted.isEmpty { return message = "Nothing new to download" }
        Task {
            do {
                try await api.download(wanted)
                queued.formUnion(wanted)
                message = "Queued \(wanted.count) chapter(s) on server"
            } catch {
                message = "Download failed: \(error.localizedDescription)"
            }
        }
    }

    private func keep() {
        guard let now = inLibrary else { return }
        saving = true
        Task {
            do {
                try await api.keep(id, inLibrary: !now)
                inLibrary = !now
                message = now ? "Removed from List" : "Added to List"
            } catch {
                message = "List update failed: \(error.localizedDescription)"
            }
            saving = false
        }
    }
}
