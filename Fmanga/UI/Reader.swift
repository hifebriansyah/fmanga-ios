import SwiftUI
import UIKit

/// What the reader opens with.
struct Reading: Identifiable {
    let shelf: Shelf
    var title = ""
    var id: Int { shelf.chapter.id }
}

/// Pages from left to right. A tap goes on, also into the next chapter; the page number shows the bars.
struct Reader: View {
    let api: Api
    let manga: String
    @State var shelf: Shelf
    @State private var pages: [Int]?
    /// the page on the screen; one after the last is the way to the next chapter
    @State private var spot: Int? = 0
    @State private var bars = true
    @State private var failed = false
    @State private var tries = 0
    @State private var message: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let pages, !pages.isEmpty { strip(pages) } else if failed || pages?.isEmpty == true { trouble } else { Loader() }
        }
        .overlay(alignment: .top) { if bars { top } }
        .overlay(alignment: .bottom) { if bars { bottom } }
        .overlay(alignment: .topTrailing) { if !bars, let pages, !pages.isEmpty { counter(pages.count).padding(.trailing, 10) } }
        .foregroundStyle(Color.ink)
        .animation(.easeOut(duration: 0.18), value: bars)
        .statusBarHidden(!bars)
        .persistentSystemOverlays(bars ? .automatic : .hidden)
        .toast($message)
        .preferredColorScheme(.dark)
        .task(id: [shelf.chapter.id, tries]) { await load() }
        .task(id: [shelf.chapter.id, spot ?? 0, pages?.count ?? 0]) { await ahead() }
        .onChange(of: spot) {
            guard let pages, let spot, spot > 0 else { return }
            bars = false // whoever reads on does not need them
            if spot == pages.count { next() }
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    private func strip(_ pages: [Int]) -> some View {
        GeometryReader { area in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { place, page in
                        PageView(url: api.page(shelf.chapter.id, page), near: abs(place - (spot ?? 0)) <= 2, shown: place == spot, onTap: { tap(pages.count) })
                            .frame(width: area.size.width, height: area.size.height)
                            .accessibilityElement().accessibilityLabel("Page \(place + 1) of \(pages.count)").accessibilityAddTraits(.isImage).accessibilityAction { tap(pages.count) }
                            .id(place)
                    }
                    if shelf.hasNext { Loader().frame(width: area.size.width, height: area.size.height).id(pages.count) }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $spot)
            .scrollIndicators(.hidden)
        }
        .ignoresSafeArea()
        .id(shelf.chapter.id) // a new chapter starts at its first page
    }

    private var top: some View {
        HStack(spacing: 4) {
            Button { dismiss() } label: { Icon("arrow-left").frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("Back")
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: shelf.chapter.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(verbatim: manga).font(.caption).foregroundStyle(Color.muted).lineLimit(1)
            }
            Spacer()
            if let pages, !pages.isEmpty { counter(pages.count) }
        }
        .padding(.horizontal, 10).padding(.bottom, 6)
        .background { Color.back.opacity(0.9).ignoresSafeArea() }
    }

    private var bottom: some View {
        HStack {
            Button { previous() } label: { Pill(text: "Prev Ch", back: .raised) }.buttonStyle(.plain).disabled(!shelf.hasPrevious).opacity(shelf.hasPrevious ? 1 : 0.35)
            Spacer()
            Text(verbatim: "Tap anywhere = Next").font(.caption).foregroundStyle(Color.muted)
            Spacer()
            Button { next() } label: { Pill(text: "Next Ch") }.buttonStyle(.plain).disabled(!shelf.hasNext).opacity(shelf.hasNext ? 1 : 0.35)
        }
        .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 4)
        .background { Color.back.opacity(0.9).ignoresSafeArea() }
    }

    private func counter(_ count: Int) -> some View {
        Button { bars.toggle() } label: {
            Text(verbatim: "\(min((spot ?? 0) + 1, count)) / \(count)").font(.caption.monospacedDigit()).padding(.horizontal, 10).padding(.vertical, 5).background(.black.opacity(0.55), in: .rect(cornerRadius: 6)).frame(minWidth: 60, minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Page \(min((spot ?? 0) + 1, count)) of \(count)").accessibilityHint(bars ? "Hides the bars" : "Shows the bars")
    }

    private var trouble: some View {
        VStack(spacing: 12) {
            Text(verbatim: "The pages could not be loaded.").foregroundStyle(Color.muted)
            Button { tries += 1 } label: { Pill(text: "Try again") }.buttonStyle(.plain)
        }
    }

    private func load() async {
        failed = false
        do {
            let new = try await api.pages(shelf.chapter.id)
            if Task.isCancelled { return }
            spot = 0
            pages = new
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    /// Gets the next five pages, so they are there when they are wanted.
    private func ahead() async {
        guard let pages, let spot, spot + 1 < pages.count else { return }
        for page in pages[(spot + 1)..<min(spot + 6, pages.count)] {
            if Task.isCancelled { return }
            _ = try? await Pictures.data(api.page(shelf.chapter.id, page))
        }
    }

    private func tap(_ count: Int) {
        let now = spot ?? 0
        if now + 1 < count { withAnimation(.easeOut(duration: 0.2)) { spot = now + 1 } } else { next() }
    }

    private func next() {
        if !shelf.hasNext { return message = "No more chapters" }
        pages = nil
        spot = 0
        shelf.next()
    }

    private func previous() {
        if !shelf.hasPrevious { return message = "No more chapters" }
        pages = nil
        spot = 0
        shelf.previous()
    }
}

/// One page. Only pages near the one on the screen keep their picture: a chapter can have a hundred of them.
private struct PageView: View {
    let url: URL
    let near, shown: Bool
    let onTap: () -> Void
    @State private var picture: UIImage?
    @State private var failed = false
    @State private var tries = 0

    var body: some View {
        ZStack {
            Zoomable(picture: picture, shown: shown, onTap: onTap)
            if failed {
                Button { tries += 1 } label: { Pill(text: "Try again", back: .raised) }.buttonStyle(.plain)
            } else if picture == nil {
                ProgressView().controlSize(.large).tint(.brand).allowsHitTesting(false)
            }
        }
        .task(id: [near ? 1 : 0, tries]) {
            if !near { return picture = nil }
            if picture != nil { return }
            failed = false
            let found = (try? await Pictures.data(url)).flatMap(UIImage.init)
            let ready = await found?.byPreparingForDisplay()
            if Task.isCancelled { return }
            picture = ready
            failed = ready == nil
        }
    }
}

/// A picture that fits the screen and can be made bigger with two fingers. A long strip fills the width and scrolls down instead.
private struct Zoomable: UIViewRepresentable {
    let picture: UIImage?
    let shown: Bool
    let onTap: () -> Void

    final class Page: UIScrollView, UIScrollViewDelegate {
        let image = UIImageView()
        var onTap: () -> Void = {}
        private var laid = CGSize.zero

        override init(frame: CGRect) {
            super.init(frame: frame)
            delegate = self
            maximumZoomScale = 4
            showsHorizontalScrollIndicator = false
            showsVerticalScrollIndicator = false
            contentInsetAdjustmentBehavior = .never
            addSubview(image)
            addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        }

        required init?(coder: NSCoder) { nil }

        func show(_ picture: UIImage?) {
            if picture === image.image { return }
            image.image = picture
            laid = .zero
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            if bounds.size != laid, let size = image.image?.size, size.width > 0, size.height > 0, bounds.width > 0 {
                laid = bounds.size
                zoomScale = 1
                let wide = bounds.width / size.width
                // three times as high as wide is no page any more
                let scale = size.height > size.width * 3 ? wide : min(wide, bounds.height / size.height)
                image.frame = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
                contentSize = image.frame.size
                contentOffset = .zero
            }
            image.center = CGPoint(x: max(contentSize.width, bounds.width) / 2, y: max(contentSize.height, bounds.height) / 2)
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { image }
        @objc private func tapped() { onTap() }
    }

    func makeUIView(context: Context) -> Page { Page() }

    func updateUIView(_ page: Page, context: Context) {
        page.onTap = onTap
        page.show(picture)
        if !shown, page.zoomScale != 1 { page.zoomScale = 1 }
    }
}
