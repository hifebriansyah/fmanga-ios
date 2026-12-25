import Foundation

struct Manga: Decodable, Equatable, Identifiable, Sendable {
    let id: Int
    let title: String
    let authors: [String]?
    let description, status: String?
    let chapterCount: Int?
    let inLibrary: Bool?

    /// The authors, or else the status.
    var line: String {
        let names = (authors ?? []).joined(separator: ", ")
        return names.isEmpty ? state : names
    }

    /// "FUJI Ryosuke, KATA Rina • Ongoing"
    var credits: String { [(authors ?? []).joined(separator: ", "), state].filter { !$0.isEmpty }.joined(separator: " • ") }

    private var state: String { status == "Unknown" ? "" : status ?? "" }
}

struct Chapter: Decodable, Equatable, Identifiable, Sendable {
    let id: Int
    let title: String?
    let number: Double
    let isDownloaded: Bool?

    enum CodingKeys: String, CodingKey {
        case id, title, isDownloaded
        case number = "chapter_number"
    }

    /// "Chapter 128". Some titles come with a "Last Read" and a time behind them, which belong to the site they are from.
    var name: String {
        let own = (title ?? "").replacing(#/\s*Last Read\b.*/#, with: "").trimmingCharacters(in: .whitespaces)
        let number = numberLabel(number)
        if own.isEmpty { return "Chapter \(number)" }
        return own.firstMatch(of: #/\d+(\.\d+)?/#).map { Double($0.0) == self.number } == true ? own : "Ch. \(number) - \(own)"
    }
}

func numberLabel(_ number: Double) -> String { number == number.rounded() && abs(number) < 1e9 ? String(Int(number)) : String(number) }

/// A chapter in the server's list of downloads.
struct Saved: Decodable, Equatable, Sendable {
    let chapterId, mangaId: Int
    let mangaTitle: String
    let chapterNumber: Double
    let pageCount: Int?

    var name: String { "\(mangaTitle) — Ch \(numberLabel(chapterNumber))" }
}

struct Downloads: Decodable, Equatable, Sendable {
    let queued, downloaded: [Saved]?
}

/// A site the server can search.
struct Source: Decodable, Equatable, Identifiable, Sendable {
    let id: Int
    let name: String
    let enabled: Bool?

    /// What the web page searches, in its order: the best one first.
    static let usual = [7, 2, 3, 6, 5]
}

struct Found: Decodable, Sendable {
    let entries: [Manga]?
    let hasNextPage: Bool?
}

/// The results of a search over several sites. Each site has its own pages, and is done when a page brings nothing new.
struct Results: Equatable, Sendable {
    private(set) var list: [Manga] = []
    /// the sites that may have more
    private(set) var open: [Int]
    private(set) var page = 1

    init(_ sources: [Int]) { open = sources }

    /// `answers`: what each site found on the current page; a site that is missing failed.
    mutating func add(_ answers: [Int: Found]) {
        var known = Set(list.map(\.id))
        var more: [Int] = []
        for source in open {
            guard let answer = answers[source] else { continue }
            let new = (answer.entries ?? []).filter { known.insert($0.id).inserted }
            list += new
            if answer.hasNextPage == true, !new.isEmpty { more.append(source) }
        }
        open = more
        page += 1
    }
}

/// Where the reader is in the list of chapters. The list is in the order of the page, so `step` looks for the number.
struct Shelf: Equatable, Sendable {
    /// newest first, like the server sends them
    let chapters: [Chapter]
    private(set) var index: Int

    init?(_ chapters: [Chapter], at id: Int) {
        guard let index = chapters.firstIndex(where: { $0.id == id }) else { return nil }
        self.chapters = chapters
        self.index = index
    }

    var chapter: Chapter { chapters[index] }
    var hasNext: Bool { index > 0 }
    var hasPrevious: Bool { index + 1 < chapters.count }

    mutating func next() { if hasNext { index -= 1 } }
    mutating func previous() { if hasPrevious { index += 1 } }
}
