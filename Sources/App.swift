import SwiftUI

@main
struct QuranVisualApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar"))
                .tint(Color.brand)
        }
    }
}

enum Route: Hashable {
    case surah(Int)
    case reader(surah: Int, section: Int?, ayah: Int?)
    case about
}

struct RootView: View {
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            HomeScreen(open: { path.append($0) }, resume: resume)
                .navigationDestination(for: Route.self) { r in
                    switch r {
                    case .surah(let n): surah(n).id(n)
                    case .reader(let n, let s, let a):
                        ReaderScreen(n: n, section: s, ayah: a, openSurah: openSurah).id(r)
                    case .about: AboutScreen()
                    }
                }
        }
        .onAppear(perform: openFromLaunchArguments)
    }

    @ViewBuilder private func surah(_ n: Int) -> some View {
        if Library.index[n - 1].sections {
            MapScreen(surah: Library.surah(n)) { s, a in path.append(.reader(surah: n, section: s, ayah: a)) }
        } else {
            ReaderScreen(n: n, section: nil, ayah: nil, openSurah: openSurah)
        }
    }

    private func openSurah(_ n: Int) { path = [.surah(n)] }

    private func resume(_ p: ReadingPosition) {
        let reader = Route.reader(surah: p.surah, section: nil, ayah: p.ayah)
        path = Library.index[p.surah - 1].sections ? [.surah(p.surah), reader] : [reader]
    }

    private func openFromLaunchArguments() {
        #if DEBUG
        if let s = UserDefaults.standard.string(forKey: "open"), let p = ReadingPosition(s), path.isEmpty { resume(p) }
        #endif
    }
}
