import SwiftUI

@main
struct FmangaApp: App {
    var body: some Scene {
        WindowGroup { Home().preferredColorScheme(.dark).tint(.brand) } // like the web page, which has one theme only
    }
}
