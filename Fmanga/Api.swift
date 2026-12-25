import Foundation

/// The fmanga server (../fmanga-web/src/main.rs). `base` is e.g. http://mf-asus.local:3001.
struct Api: Equatable, Sendable {
    var base = Server.address

    func library() async throws -> [Manga] { (try await get("/api/v1/library") as Found).entries ?? [] }
    /// Weeb Central's popular titles. The server asks the site, so this takes a while.
    func hot() async throws -> [Manga] { (try await get("/api/v1/sources/7/listings/hot?page=1", timeout: 60) as Found).entries ?? [] }
    func disk() async throws -> Disk { try await get("/api/disk") }
    func sources() async throws -> [Source] { try await get("/api/v1/sources") }
    func manga(_ id: Int) async throws -> Manga { try await get("/api/v1/manga/\(id)", timeout: 40) }
    func chapters(_ id: Int, refresh: Bool = false) async throws -> [Chapter] { try await get("/api/v1/manga/\(id)/chapters" + (refresh ? "?refresh=true" : ""), timeout: 60) }
    func downloads() async throws -> Downloads { try await get("/api/v1/downloads") }

    func pages(_ chapter: Int) async throws -> [Int] {
        struct Page: Decodable { let index: Int }
        return (try await get("/api/v1/chapter/\(chapter)/pages", timeout: 40) as [Page]).map(\.index)
    }

    func search(_ source: Int, _ words: String, page: Int) async throws -> Found {
        struct Question: Encodable { let query: String, page: Int }
        let data = try await send(request("POST", "/api/v1/sources/\(source)/search", Question(query: words, page: page), timeout: 40))
        return try JSONDecoder().decode(Found.self, from: data)
    }

    func keep(_ id: Int, inLibrary: Bool) async throws {
        _ = try await send(inLibrary ? request("POST", "/api/v1/library", ["mangaId": id]) : request("DELETE", "/api/v1/library/\(id)"))
    }

    func download(_ chapters: [Int]) async throws {
        _ = try await send(request("POST", "/api/v1/downloads", ["chapterIds": chapters]))
    }

    func cover(_ id: Int) -> URL { url("/api/v1/manga/\(id)/cover") }
    func page(_ chapter: Int, _ index: Int) -> URL { url("/api/v1/chapter/\(chapter)/page/\(index)") }

    private func url(_ path: String) -> URL { URL(string: base + path)! }

    private func get<Answer: Decodable>(_ path: String, timeout: TimeInterval = 10) async throws -> Answer {
        try JSONDecoder().decode(Answer.self, from: try await send(request("GET", path, timeout: timeout)))
    }

    private func request(_ method: String, _ path: String, timeout: TimeInterval = 15) -> URLRequest {
        var request = URLRequest(url: url(path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = method
        return request
    }

    private func request(_ method: String, _ path: String, _ body: some Encodable, timeout: TimeInterval = 15) throws -> URLRequest {
        var request = request(method, path, timeout: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status != 200 { throw Refused(status, data) }
        return data
    }
}
