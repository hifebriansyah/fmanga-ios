import Foundation
import Testing
@testable import Fmanga

private func read<T: Decodable>(_ type: T.Type, _ json: String) throws -> T { try JSONDecoder().decode(type, from: Data(json.utf8)) }
private func manga(_ ids: Int...) throws -> [Manga] { try ids.map { try read(Manga.self, #"{"id":\#($0),"title":"T"}"#) } }

struct FmangaTests {
    @Test func chapterNames() throws {
        let chapters = try read([Chapter].self, #"""
        [{"id":1,"title":"Chapter 128 Last Read 2026-12-02T19:30:00.366169Z","chapter_number":128.0,"isDownloaded":true,"pageCount":34},
        {"id":2,"title":null,"chapter_number":12.5},{"id":3,"title":"","chapter_number":3},{"id":4,"title":"The End","chapter_number":200}]
        """#)
        #expect(chapters.map(\.name) == ["Chapter 128", "Chapter 12.5", "Chapter 3", "Ch. 200 - The End"])
    }

    @Test func lines() throws {
        let one = try read(Manga.self, #"{"id":1,"title":"A","authors":["B","C"],"status":"Ongoing","description":""}"#)
        let two = try read(Manga.self, #"{"id":1,"title":"A","authors":[],"status":"Unknown"}"#)
        #expect(one.line == "B, C" && one.credits == "B, C • Ongoing")
        #expect(two.line == "" && two.credits == "")
    }

    @Test func resultsKeepTheOrderAndStopAtNothingNew() throws {
        var results = Results([7, 2, 3])
        results.add([3: Found(entries: try manga(5, 6), hasNextPage: true), 7: Found(entries: try manga(1, 5), hasNextPage: true)])
        #expect(results.list.map(\.id) == [1, 5, 6])
        #expect(results.open == [7, 3] && results.page == 2) // 2 failed
        results.add([7: Found(entries: try manga(8), hasNextPage: false), 3: Found(entries: try manga(5, 6), hasNextPage: true)])
        #expect(results.list.map(\.id) == [1, 5, 6, 8])
        #expect(results.open.isEmpty)
    }

    @Test func theShelfGoesFromOldToNew() throws {
        let chapters = try read([Chapter].self, #"[{"id":3,"chapter_number":3},{"id":2,"chapter_number":2},{"id":1,"chapter_number":1}]"#)
        var shelf = try #require(Shelf(chapters, at: 2))
        shelf.next()
        #expect(shelf.chapter.id == 3 && !shelf.hasNext)
        shelf.next()
        #expect(shelf.chapter.id == 3)
        shelf.previous()
        shelf.previous()
        #expect(shelf.chapter.id == 1 && !shelf.hasPrevious)
        #expect(Shelf(chapters, at: 9) == nil)
    }

    @Test func downloadsAndAddresses() throws {
        let downloads = try read(Downloads.self, #"{"queued":[],"downloaded":[{"chapterId":1,"chapterNumber":124.0,"mangaId":82,"mangaTitle":"Record of Ragnarok","pageCount":36}]}"#)
        #expect(downloads.downloaded?.first?.name == "Record of Ragnarok — Ch 124")
        #expect(serverAddress("mf-asus.local") == "http://mf-asus.local:3001")
        #expect(serverAddress("https://a.example/") == "https://a.example")
        #expect(serverAddress("not one") == nil)
        #expect(Api(base: "http://h:1").page(5, 0).absoluteString == "http://h:1/api/v1/chapter/5/page/0")
    }
}
