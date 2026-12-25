import SwiftUI

enum Route: Hashable {
    case search, downloads
    case manga(Int, String)
}

/// The library, the popular titles, and the way to everything else.
struct Home: View {
    @State private var api = Api()
    @State private var library: [Manga]?
    @State private var hot: [Manga]?
    @State private var disk: Disk?
    @State private var failed: String?
    @State private var tab = 0
    @State private var path: [Route] = []
    @State private var changing = false
    @State private var message: String?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                TabRow(tab: $tab)
                content
            }
            .background(Color.back)
            .foregroundStyle(Color.ink)
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("fmanga")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .search: Search(api: api)
                case .downloads: DownloadsPage(api: api)
                case let .manga(id, title): MangaPage(api: api, id: id, title: title)
                }
            }
            // also when coming back from another page, which may have changed the library
            .task(id: [phase == .active, path.isEmpty]) { if phase == .active, path.isEmpty { await load() } }
            .task(id: api) { await loadHot() }
        }
        .toast($message)
        .sheet(isPresented: $changing) { AddressSheet(api: api) { new in
            if new == api { return }
            (library, hot, disk, failed) = (nil, nil, nil, nil)
            api = new
            Task { await load() }
        } }
    }

    private var header: some View {
        HStack(spacing: 2) {
            Image("logo").resizable().frame(width: 48, height: 48).accessibilityLabel("fmanga")
            Spacer()
            DiskBadge(disk: disk) { message = $0 }.padding(.trailing, 4)
            IconButton(icon: "download", label: "Downloads") { path.append(.downloads) }
            IconButton(icon: "settings", label: "Settings") { changing = true }
            IconButton(icon: "search", label: "Search") { path.append(.search) }
        }
        .padding(.leading, 12).padding(.trailing, 8)
    }

    @ViewBuilder
    private var content: some View {
        if let library {
            TabView(selection: $tab) {
                // like the Android app: the first ten popular titles are Today, the ten after them Week
                shelf(library, 0)
                shelf(hot.map { Array($0.prefix(10)) }, 1)
                shelf(hot.map { Array($0.dropFirst(10).prefix(10)) }, 2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea(edges: .bottom)
        } else if failed != nil {
            Lost { changing = true }
        } else {
            Loader()
        }
    }

    private func shelf(_ list: [Manga]?, _ index: Int) -> some View {
        ScrollView {
            if let failed { Text(verbatim: failed).font(.footnote).foregroundStyle(Color.bad).padding(.horizontal, 14).padding(.top, 6) }
            if let list {
                if list.isEmpty { Note(text: "No manga found.") }
                MangaGrid(api: api, list: list)
            } else {
                Loader().padding(60)
            }
        }
        .contentMargins(.bottom, 30, for: .scrollContent)
        .refreshable { if index == 0 { await load() } else { await loadHot() } }
        .tag(index)
    }

    private func load() async {
        let api = api
        async let space = try? api.disk()
        do {
            let new = try await api.library()
            if api != self.api { return }
            if new != library { library = new }
            failed = nil
        } catch {
            if api != self.api || Task.isCancelled { return }
            failed = "Error: \(error.localizedDescription)"
        }
        if let space = await space, api == self.api { disk = space }
    }

    private func loadHot() async {
        let api = api
        let new = try? await api.hot()
        if api != self.api || Task.isCancelled { return }
        if let new, new != hot { hot = new }
        if hot == nil { hot = [] }
    }
}

struct MangaGrid: View {
    let api: Api
    let list: [Manga]
    /// the last cards are on the screen
    var onEnd: () -> Void = {}

    var body: some View {
        CardGrid {
            ForEach(list) { manga in
                NavigationLink(value: Route.manga(manga.id, manga.title)) {
                    Card(title: manga.title, line: manga.line, badge: (manga.chapterCount ?? 0) > 0 ? "\(manga.chapterCount!) ch" : nil, cover: api.cover(manga.id))
                }
                .buttonStyle(.plain)
                .onAppear { if manga.id == list.last?.id { onEnd() } }
            }
        }
    }
}

private struct AddressSheet: View {
    let api: Api
    let onDone: (Api) -> Void
    @State private var address: String
    @State private var wrong = false
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(api: Api, onDone: @escaping (Api) -> Void) {
        self.api = api
        self.onDone = onDone
        _address = State(initialValue: api.base.hasPrefix("http://") ? String(api.base.dropFirst(7)) : api.base)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Server address", text: $address).keyboardType(.URL).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.done).focused($focused).onSubmit(save)
                        .onChange(of: address) { wrong = false }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        if wrong { Text(verbatim: "This is not an address. Example: mf-asus.local:3001").foregroundStyle(Color.bad) }
                        Text(verbatim: "The computer that runs fmanga, on your own network. If its name does not work on this phone, use its IP address.")
                    }
                }
            }
            .navigationTitle("Server address")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
        }
        .tint(.brand)
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .onAppear { focused = true }
    }

    private func save() {
        guard let new = serverAddress(address) else { return wrong = true }
        Server.address = new
        onDone(Api(base: new))
        dismiss()
    }
}
