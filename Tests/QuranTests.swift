import CoreText
import XCTest
@testable import QuranVisual

final class QuranTests: XCTestCase {
    private lazy var surahs = (1...114).map(Library.surah)

    /// نص كل آية في موارد التطبيق يطابق ملف Tanzil الأصلي حرفًا بحرف.
    func testTextMatchesTanzil() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "quran-uthmani", withExtension: "txt"))
        let text = try String(contentsOf: url, encoding: .utf8)
        var checked = 0
        for line in text.components(separatedBy: "\n") where !line.hasPrefix("#") {
            let c = line.components(separatedBy: "|")
            guard c.count == 3, let n = Int(c[0]), let v = Int(c[1]) else { continue }
            var ours = surahs[n - 1].words(v).joined(separator: " ")
            if v == 1, let b = surahs[n - 1].basmala { ours = b + " " + ours }
            // مقارنة المحارف نفسها، لا التكافؤ القانوني
            XCTAssertTrue(Array(ours.unicodeScalars) == Array(c[2].unicodeScalars), "\(n):\(v)")
            checked += 1
        }
        XCTAssertEqual(checked, 6236)
        XCTAssertEqual(surahs.reduce(0) { $0 + $1.ayat.count }, 6236)
    }

    /// كل كلمة تُرسم كلها بخط Amiri Quran، بلا خط بديل ولا رمز مفقود ولا دائرة منقطة.
    func testFontCoversEveryWord() {
        let font = QuranFont.ui(28)
        var dotted: [UniChar] = [0x25CC], dottedGlyph: [CGGlyph] = [0]
        CTFontGetGlyphsForCharacters(font as CTFont, &dotted, &dottedGlyph, 1)
        var words = Set(surahs.flatMap { $0.ayat.flatMap { $0 } })
        words.formUnion(surahs.compactMap(\.basmala))
        words.formUnion((1...286).map(AyahLayout.marker))
        var bad: [String] = []
        for w in words {
            let line = CTLineCreateWithAttributedString(AyahLayout.attributed(w, font: font))
            for run in CTLineGetGlyphRuns(line) as! [CTRun] {
                let used = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName as String] as! CTFont
                var glyphs = [CGGlyph](repeating: 0, count: CTRunGetGlyphCount(run))
                CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
                if CTFontCopyPostScriptName(used) as String != QuranFont.name || glyphs.contains(0)
                    || (dottedGlyph[0] != 0 && glyphs.contains(dottedGlyph[0])) { bad.append(w); break }
            }
        }
        XCTAssertGreaterThan(words.count, 14000)
        XCTAssertTrue(bad.isEmpty, "\(bad.count): \(bad.prefix(20))")
    }

    /// كل آية تُقسم داخل العرض بلا تداخل أسطر، على أصغر شاشة وأكبر خط.
    func testLayoutOfEveryAyah() {
        for (width, size) in [(288.0, QuranFont.sizes.upperBound), (361.0, QuranFont.defaultSize)] {
            var problems: [String] = []
            for s in surahs {
                for v in 1...s.ayat.count {
                    let l = AyahLayout(words: s.words(v), verse: v, pronouns: s.pronouns(in: v), refs: s.refs, width: width, fontSize: size)
                    let id = "\(s.n):\(v)"
                    for (i, x) in l.lines.enumerated() {
                        if x.x < -1 || x.x + x.width > width + 1 { problems.append("\(id) عرض") }
                        if x.inkTop < 0 || x.inkBottom > l.size.height { problems.append("\(id) ارتفاع") }
                        if i > 0, x.baseline != l.lines[i - 1].baseline, x.inkTop < l.lines[i - 1].inkBottom { problems.append("\(id) تداخل") }
                    }
                    if l.marks.count != s.pronouns(in: v).count { problems.append("\(id) ضمائر") }
                    if l.arrows.count != s.pronouns(in: v).reduce(0, { $0 + $1.r.count }) { problems.append("\(id) أسهم") }
                    for m in l.marks {
                        let p = s.pronouns(in: v)[m.index], w = l.wordRects[p.w]
                        if m.span.r - m.span.l < 8.9 || m.span.l < w.minX - 5 || m.span.r > w.maxX + 5 { problems.append("\(id) قوس \(p.t)") }
                        if l.hit(CGPoint(x: m.hit.midX, y: m.hit.midY)) != .pronoun(m.index) { problems.append("\(id) لمس \(p.t)") }
                    }
                    for a in l.arrows where a.points.contains(where: { $0.x < 0 || $0.x > width || $0.y < 0 || $0.y > l.size.height }) {
                        problems.append("\(id) مسار")
                    }
                }
            }
            XCTAssertTrue(problems.isEmpty, "\(width)/\(size) \(problems.count): \(problems.prefix(30))")
        }
    }

    /// كل آية في سورة لها شرح تعرض نصًا ومصدرًا، والسور الأخرى لا تتعطل.
    func testExplanations() {
        for s in surahs {
            for v in 1...s.ayat.count {
                let e = s.explanation(for: v)
                XCTAssertEqual(e.isEmpty, s.tafsir == nil, "\(s.n):\(v)")
                XCTAssertTrue(e.isEmpty || e.contains { !$0.own.isEmpty }, "\(s.n):\(v)")
                for b in e {
                    XCTAssertTrue(!b.own.isEmpty || b.full != nil, "\(s.n):\(v)")
                    XCTAssertTrue(b.own.allSatisfy { URL(string: s.sources[$0.s].u) != nil })
                }
            }
            let m = ReaderModel(surah: s, ayah: s.ayat.count)
            m.openTafsir(s.ayat.count)
            XCTAssertEqual(m.currentAyah, s.ayat.count)
            XCTAssertTrue(m.range.contains(s.ayat.count))
            for p in m.pronounList { m.openPronoun(p.v, p.i) }
        }
    }

    /// زمن حساب مواضع البقرة كلها، وهو ما ينتظره القارئ عند فتحها.
    func testOpeningLongestSurah() {
        let s = surahs[1], start = Date()
        let l = AyahListController.layouts(s, range: 1...s.ayat.count, width: 361, fontSize: 28)
        print("TIMING al-baqarah layout: \(Date().timeIntervalSince(start)) s on \(ProcessInfo.processInfo.activeProcessorCount) cores")
        XCTAssertEqual(l.count, 286)
    }

    func testSearchAndPosition() {
        XCTAssertEqual(HomeScreen.plain("سورة الإسراء"), HomeScreen.plain("الاسراء"))
        XCTAssertNil(ReadingPosition("2:287"))
        XCTAssertEqual(ReadingPosition("2:286")?.ayah, 286)
        XCTAssertEqual(ar("ج ٣ ص 66"), "ج ٣ ص ٦٦")
    }

    /// صور للمراجعة بالعين: آيات فيها العلامات النادرة، ثم كل آيات الكهف التي فيها أسهم متعددة.
    func testRenderSamples() {
        for (n, v) in [(1, 7), (2, 245), (2, 282), (11, 41), (12, 11), (13, 15), (18, 1), (18, 17), (18, 19), (18, 21), (18, 28), (18, 42),
                       (21, 88), (36, 52), (41, 44), (52, 37), (75, 27), (109, 6), (112, 4)] {
            let s = surahs[n - 1]
            let l = AyahLayout(words: s.words(v), verse: v, pronouns: s.pronouns(in: v), refs: s.refs, width: 361, fontSize: 28)
            let view = AyahView(frame: CGRect(origin: .zero, size: l.size))
            view.configure(layout: l, pronouns: s.pronouns(in: v), refs: s.refs)
            view.backgroundColor = .white
            let image = UIGraphicsImageRenderer(size: l.size).image { view.layer.render(in: $0.cgContext) }
            let a = XCTAttachment(image: image)
            a.name = "ayah-\(n)-\(v)"
            a.lifetime = .keepAlways
            add(a)
        }
    }
}
