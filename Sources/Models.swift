import Foundation

struct Pronoun: Decodable {
    let w: Int, s: Int, e: Int      // رقم الكلمة، ثم بداية الضمير ونهايته داخلها (UTF-16)
    let t: String
    let r: [String]
    let n: String
    let src: [Int]
    let ops: [Opinion]
}

struct Opinion: Decodable {
    let t: String
    let r: String?
    let src: [Int]
}

struct Referent: Decodable {
    let n: String
    let c: String
    let m: [[Int]]                  // [آية، أول كلمة، آخر كلمة]
}

struct TafsirParagraph: Decodable, Equatable {
    let t: String
    let s: Int
    let v: [Int]
}

struct TafsirPassage: Decodable {
    let a: Int, b: Int
    let x: [TafsirParagraph]
}

struct SubSection: Decodable {
    let t: String
    let a: Int, b: Int
    let src: [Int]
}

struct SurahSection: Decodable {
    let t: String
    let a: Int, b: Int
    let tag: String
    let n: String
    let nsrc: [Int]
    let src: [Int]
    let subs: [SubSection]
}

struct Theme: Decodable {
    let t: String
    let n: String
    let src: [Int]
}

struct Source: Decodable {
    let b: String
    let u: String
    let p: String
}

struct Surah: Decodable {
    let notice: String
    let n: Int
    let name: String
    let basmala: String?
    let ayat: [[String]]
    let pronouns: [[Pronoun]]?
    let noPronouns: Bool
    let refs: [String: Referent]
    let tafsir: [TafsirPassage]?
    let theme: Theme?
    let sections: [SurahSection]?
    let sources: [Source]

    var title: String { "سورة " + name }
    func words(_ v: Int) -> [String] { ayat[v - 1] }
    func pronouns(in v: Int) -> [Pronoun] { pronouns?[v - 1] ?? [] }

    func sectionIndex(of v: Int) -> Int? {
        sections?.firstIndex { v >= $0.a && v <= $0.b }
    }

    /// أقرب ذكر صريح للمرجع قبل الموضع، وإلا فأول ذكر له.
    func nearestMention(_ ref: String, verse: Int, word: Int = .max) -> [Int]? {
        guard let m = refs[ref]?.m else { return nil }
        return m.last { $0[0] < verse || ($0[0] == verse && $0[1] < word) } ?? m.first
    }

    /// شرح الآية: فقراتها الخاصة، ومعها المقطع كاملًا إن كان أطول منها.
    func explanation(for v: Int) -> [Explanation] {
        let passages = (tafsir ?? []).filter { v >= $0.a && v <= $0.b }
        // إن لم تنفرد الآية بفقرة في أي مقطع عُرض ما قيل فيها مع أخواتها
        let shared = !passages.contains { $0.x.contains { $0.v.contains(v) } }
        return passages.map { p in
            var own = p.x.filter { $0.v.contains(v) }
            if shared {
                if let f = p.x.firstIndex(where: { ($0.v.first ?? 0) > v }) {
                    own = f > 0 ? p.x[..<f].filter { $0.v.isEmpty } : Array(p.x.prefix(1))
                } else {
                    own = p.x
                }
                if own.isEmpty { own = p.x }
            }
            return Explanation(a: p.a, b: p.b, shared: shared && p.a != p.b, own: own,
                               full: own.count < p.x.count ? p.x : nil)
        }
    }
}

struct Explanation {
    let a: Int, b: Int
    let shared: Bool
    let own: [TafsirParagraph]
    let full: [TafsirParagraph]?
}

struct SurahInfo: Decodable, Identifiable {
    let n: Int
    let name: String
    let count: Int
    let tafsir: Bool
    let pronouns: Bool
    let noPronouns: Bool
    let sections: Bool
    var id: Int { n }
    var complete: Bool { tafsir && (pronouns || noPronouns) }
}

struct SurahIndex: Decodable { let surahs: [SurahInfo] }

enum Library {
    static let index: [SurahInfo] = {
        let i: SurahIndex = load("index")
        return i.surahs
    }()

    private static var cache: [Int: Surah] = [:]

    static func surah(_ n: Int) -> Surah {
        if let s = cache[n] { return s }
        let s: Surah = load(String(format: "%03d", n))
        if cache.count > 6 { cache.removeAll() }
        cache[n] = s
        return s
    }

    private static func load<T: Decodable>(_ name: String) -> T {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Quran"),
              let data = try? Data(contentsOf: url) else { fatalError("missing resource \(name)") }
        do { return try JSONDecoder().decode(T.self, from: data) } catch { fatalError("\(name): \(error)") }
    }
}

// MARK: - النص العربي

private let arabicDigits = Array("٠١٢٣٤٥٦٧٨٩")

func ar(_ n: Int) -> String { ar(String(n)) }
func ar(_ s: String) -> String {
    String(s.map { c in c.isASCII ? (c.wholeNumberValue.map { arabicDigits[$0] } ?? c) : c })
}
func ayahRange(_ a: Int, _ b: Int) -> String { a == b ? ar(a) : ar(a) + "–" + ar(b) }

/// موضع الكلمة نفسها دون علامة الحزب قبلها وعلامة الوقف بعدها.
func coreRange(_ word: String) -> NSRange {
    let s = word as NSString
    let start = s.hasPrefix("\u{06DE}") ? min(2, s.length) : 0
    let space = s.range(of: " ", options: [], range: NSRange(location: start, length: s.length - start))
    let end = space.location == NSNotFound ? s.length : space.location
    return NSRange(location: start, length: end - start)
}
func coreWord(_ word: String) -> String { (word as NSString).substring(with: coreRange(word)) }
