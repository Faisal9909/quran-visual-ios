import Foundation

enum ReaderSheet: Equatable {
    case tafsir(Int)
    case pronoun(Int, Int)
    case referent(String, Int)
}

struct ScrollRequest: Equatable {
    enum Place: Equatable { case top, ayahTop(Int), pronoun(Int, Int), word(Int, Int, String) }
    let id: Int
    let place: Place
}

struct ReadingPosition: Equatable {
    let surah: Int, ayah: Int
    static let key = "lastPosition"
    init(surah: Int, ayah: Int) { self.surah = surah; self.ayah = ayah }
    init?(_ s: String) {
        let p = s.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2, (1...114).contains(p[0]), p[1] >= 1, p[1] <= Library.index[p[0] - 1].count else { return nil }
        self.init(surah: p[0], ayah: p[1])
    }
    var text: String { "\(surah):\(ayah)" }
}

final class ReaderModel: ObservableObject {
    let surah: Surah
    @Published private(set) var section: Int?
    @Published private(set) var sheet: ReaderSheet?
    @Published private(set) var filter: String?
    @Published private(set) var scroll: ScrollRequest?
    private var counter = 0

    init(surah: Surah, section: Int? = nil, ayah: Int? = nil) {
        self.surah = surah
        self.section = surah.sections == nil ? nil : (ayah.flatMap { surah.sectionIndex(of: $0) } ?? section ?? 0)
        if let ayah { scroll = ScrollRequest(id: 0, place: .ayahTop(ayah)) }
    }

    var range: ClosedRange<Int> {
        guard let section, let s = surah.sections?[section] else { return 1...surah.ayat.count }
        return s.a...s.b
    }

    var title: String { section.flatMap { surah.sections?[$0].t } ?? surah.title }

    /// مراجع المقطع مرتبة بعدد ضمائرها.
    var referents: [(key: String, count: Int)] {
        var c: [String: Int] = [:]
        for v in range { for p in surah.pronouns(in: v) { for r in p.r { c[r, default: 0] += 1 } } }
        return c.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map { (key: $0.key, count: $0.value) }
    }

    var pronounList: [(v: Int, i: Int)] {
        range.flatMap { v in surah.pronouns(in: v).indices.map { (v: v, i: $0) } }
    }

    func focus(in v: Int) -> AyahFocus {
        if case .pronoun(let pv, let i) = sheet { return pv == v ? .pronoun(i) : .dimmed }
        return filter.map { .ref($0) } ?? .none
    }

    var currentAyah: Int? { if case .tafsir(let v) = sheet { return v } else { return nil } }

    func openTafsir(_ v: Int) {
        guard (1...surah.ayat.count).contains(v) else { return }
        show(section: surah.sectionIndex(of: v))
        filter = nil
        sheet = .tafsir(v)
        go(.ayahTop(v))
    }
    func openPronoun(_ v: Int, _ i: Int) {
        filter = nil
        sheet = .pronoun(v, i)
        go(.pronoun(v, i))
    }
    func openReferent(_ r: String, from v: Int) {
        filter = r
        sheet = .referent(r, v)
    }
    func toggle(filter r: String) {
        sheet = nil
        filter = filter == r ? nil : r
    }
    func closeSheet() {
        if case .referent = sheet { filter = nil }
        sheet = nil
    }
    func jump(to mention: [Int], ref: String) {
        closeSheet()
        show(section: surah.sectionIndex(of: mention[0]))
        go(.word(mention[0], mention[1], surah.refs[ref]?.c ?? "a"))
    }
    func open(section i: Int) {
        closeSheet()
        filter = nil
        section = i
        go(.top)
    }

    private func show(section i: Int?) { if section != i { section = i } }
    private func go(_ p: ScrollRequest.Place) { counter += 1; scroll = ScrollRequest(id: counter, place: p) }
}
