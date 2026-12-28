import CoreText
import UIKit

/// يقسم الآية إلى أسطر، ويحسب مواضع الأقواس ومسارات الأسهم. الإحداثيات من أعلى اليسار.
struct AyahLayout {
    struct Line {
        let ct: CTLine
        let x: CGFloat
        let baseline: CGFloat
        let width: CGFloat
        let inkTop: CGFloat
        let inkBottom: CGFloat
        let isMarker: Bool
    }
    struct Span { let l: CGFloat; let r: CGFloat; let y: CGFloat }
    struct Mark {
        let index: Int
        let span: Span
        let row: Int
        let hit: CGRect
    }
    struct Arrow {
        let mark: Int
        let ref: String
        let points: [CGPoint]
        let tip: CGPoint
        let dashed: Bool
    }
    struct Underline { let ref: String; let spans: [Span] }
    struct Chip { let ref: String; let rect: CGRect }

    let size: CGSize
    let fontSize: CGFloat
    let words: [String]
    private(set) var lines: [Line] = []
    private(set) var marks: [Mark] = []
    private(set) var arrows: [Arrow] = []
    private(set) var underlines: [Underline] = []
    private(set) var chips: [Chip] = []
    private(set) var wordRects: [CGRect] = []

    static let laneGap: CGFloat = 6

    static var chipFont: UIFont {
        UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 14, weight: .medium), maximumPointSize: 22)
    }

    static func attributed(_ s: String, font: UIFont) -> NSMutableAttributedString {
        let p = NSMutableParagraphStyle()
        p.baseWritingDirection = .rightToLeft
        return NSMutableAttributedString(string: s, attributes: [
            .font: font, .paragraphStyle: p,
            NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true,
        ])
    }

    static func marker(_ verse: Int) -> String { "\u{06DD}" + ar(verse) }

    init(words: [String], verse: Int, pronouns: [Pronoun], refs: [String: Referent], width: CGFloat, fontSize fs: CGFloat,
         chipFont cf: UIFont = AyahLayout.chipFont) {
        self.words = words
        fontSize = fs
        let gap = Self.laneGap
        let font = QuranFont.ui(fs)

        // لكل مرجع مسار: إلى أقرب ذكر صريح قبل الضمير في الآية نفسها، وإلا فإلى وسم أعلى الآية
        func mention(_ r: String, before w: Int) -> [Int]? { refs[r]?.m.last { $0[0] == verse && $0[1] < w } }
        func lane(_ r: String, _ w: Int) -> String { mention(r, before: w).map { "\(r)@\($0[1])" } ?? r }
        var lanes: [String] = []
        for p in pronouns { for r in p.r { let k = lane(r, p.w); if !lanes.contains(k) { lanes.append(k) } } }
        let right = width - (lanes.isEmpty ? 0 : CGFloat(lanes.count) * gap + 10)

        // الوسوم
        let outside = lanes.filter { !$0.contains("@") }
        var chipRow: [String: Int] = [:]
        var y: CGFloat = 6
        if !outside.isEmpty {
            let h = ceil(cf.lineHeight) + 8
            let rowGap = 10 + CGFloat(min(outside.count, 4)) * gap
            var x = right, row = 0
            for r in outside {
                let text = (refs[r]?.n ?? r) as NSString
                let w = min(ceil(text.size(withAttributes: [.font: cf]).width) + 18, right)
                if x < right, x - w < 0 { x = right; y += h + rowGap; row += 1 }
                chips.append(Chip(ref: r, rect: CGRect(x: x - w, y: y, width: w, height: h)))
                chipRow[r] = row
                x -= w + 10
            }
            y += h + rowGap
        }

        // تقسيم الأسطر عند حدود الكلمات وحدها
        func measure(_ s: NSAttributedString) -> CGFloat {
            CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(s), nil, nil, nil))
        }
        let kern = fs * 0.08
        let space = measure(Self.attributed(" ", font: font)) + kern
        let widths = words.map { measure(Self.attributed($0, font: font)) }
        let markerCT = CTLineCreateWithAttributedString(Self.attributed(Self.marker(verse), font: font))
        let markerWidth = CGFloat(CTLineGetTypographicBounds(markerCT, nil, nil, nil))
        var rows: [[Int]] = [[]]
        var used: CGFloat = 0
        for (i, w) in widths.enumerated() {
            let need = w + (i == widths.count - 1 ? space + markerWidth : 0)
            if !rows[rows.count - 1].isEmpty, used + space + need > right - 1 { rows.append([]); used = 0 }
            used += (rows[rows.count - 1].isEmpty ? 0 : space) + w
            rows[rows.count - 1].append(i)
        }
        let markerFits = used + space + markerWidth <= right

        struct Built { let ct: CTLine; let width: CGFloat; let up: CGFloat; let down: CGFloat }
        var rowOf = [Int](repeating: 0, count: words.count)
        var startOf = [Int](repeating: 0, count: words.count)
        func ink(_ l: CTLine) -> (CGFloat, CGFloat) {
            let b = CTLineGetBoundsWithOptions(l, .useGlyphPathBounds)
            return b.isNull || b.isInfinite ? (fs, 0) : (b.maxY, -b.minY)
        }
        let built: [Built] = rows.enumerated().map { ri, row in
            let s = Self.attributed("", font: font)
            for (k, i) in row.enumerated() {
                if k > 0 {
                    let sp = Self.attributed(" ", font: font)
                    sp.addAttribute(.kern, value: kern, range: NSRange(location: 0, length: 1))
                    s.append(sp)
                }
                rowOf[i] = ri
                startOf[i] = s.length
                s.append(Self.attributed(words[i], font: font))
            }
            let l = CTLineCreateWithAttributedString(s)
            let (u, d) = ink(l)
            return Built(ct: l, width: CGFloat(CTLineGetTypographicBounds(l, nil, nil, nil)), up: u, down: d)
        }

        // المسارات المستعملة في كل سطر، ليتسع ما تحته لها
        var lanesInRow: [Int: Set<String>] = [:], lanesInChipRow: [Int: Set<String>] = [:]
        for p in pronouns {
            for r in p.r {
                let k = lane(r, p.w)
                lanesInRow[rowOf[p.w], default: []].insert(k)
                if let m = mention(r, before: p.w) { lanesInRow[rowOf[m[1]], default: []].insert(k) }
                else { lanesInChipRow[chipRow[r] ?? 0, default: []].insert(k) }
            }
        }
        let markerInk = ink(markerCT)
        let bracket = fs * 0.62
        var baselines: [CGFloat] = []
        var floor = y                              // أدنى ما رُسم فوق السطر الحالي
        for (ri, b) in built.enumerated() {
            let last = ri == built.count - 1
            let up = max(b.up, last && markerFits ? markerInk.0 : 0, fs * 0.9)
            var base = floor + up + 5
            if let prev = baselines.last { base = max(base, prev + fs * 1.95) }
            baselines.append(base)
            let used = lanesInRow[ri]?.count ?? 0
            floor = base + max(b.down, last && markerFits ? markerInk.1 : 0, used == 0 ? 0 : bracket + 7 + CGFloat(used) * gap)
        }
        for (ri, b) in built.enumerated() {
            lines.append(Line(ct: b.ct, x: right - b.width, baseline: baselines[ri], width: b.width,
                              inkTop: baselines[ri] - b.up, inkBottom: baselines[ri] + b.down, isMarker: false))
        }
        do {
            let lastLine = lines[lines.count - 1]
            let base = markerFits ? lastLine.baseline : floor + markerInk.0 + 5
            let x = markerFits ? lastLine.x - space - markerWidth : right - markerWidth
            lines.append(Line(ct: markerCT, x: x, baseline: base, width: markerWidth,
                              inkTop: base - markerInk.0, inkBottom: base + markerInk.1, isMarker: true))
            if !markerFits { floor = base + markerInk.1 }
        }
        size = CGSize(width: width, height: ceil(floor + 12))

        let textLines = lines
        func span(_ w: Int, _ s: Int, _ e: Int) -> Span {
            let l = textLines[rowOf[w]]
            let a = l.x + CTLineGetOffsetForStringIndex(l.ct, startOf[w] + s, nil)
            let b = l.x + CTLineGetOffsetForStringIndex(l.ct, startOf[w] + e, nil)
            return Span(l: min(a, b), r: max(a, b), y: l.baseline + bracket)
        }
        wordRects = words.indices.map { i in
            let s = span(i, 0, (words[i] as NSString).length), l = textLines[rowOf[i]]
            return CGRect(x: s.l, y: l.baseline - fs, width: s.r - s.l, height: fs * 1.5)
        }

        for (i, p) in pronouns.enumerated() {
            var s = span(p.w, p.s, p.e)
            let short = 9 - (s.r - s.l)
            if short > 0 { s = Span(l: s.l - short / 2, r: s.r + short / 2, y: s.y) }
            let top = textLines[rowOf[p.w]].baseline - fs
            marks.append(Mark(index: i, span: s, row: rowOf[p.w],
                              hit: CGRect(x: s.l, y: top, width: s.r - s.l, height: s.y + 8 - top)))
        }

        // أهداف الأسهم
        struct Target { let x: CGFloat; let y: CGFloat; let row: Int; let chip: Bool }
        var targets: [String: Target] = [:]
        for k in lanes {
            let parts = k.split(separator: "@").map(String.init), r = parts[0]
            if parts.count == 2, let w = Int(parts[1]), let m = refs[r]?.m.first(where: { $0[0] == verse && $0[1] == w }) {
                let core = coreRange(words[w])
                var end = core.location + core.length
                if let own = pronouns.filter({ $0.w == w }).map(\.s).min() { end = min(end, own) }
                if end <= core.location { end = core.location + core.length }
                var spans = [span(w, core.location, end)]
                if m[2] > w {
                    for j in (w + 1)...m[2] {
                        let c = coreRange(words[j])
                        spans.append(span(j, c.location, c.location + c.length))
                    }
                }
                targets[k] = Target(x: (spans[0].l + spans[0].r) / 2, y: spans[0].y, row: rowOf[w], chip: false)
                underlines.append(Underline(ref: r, spans: spans))
            } else if let c = chips.first(where: { $0.ref == r }) {
                targets[k] = Target(x: c.rect.midX, y: c.rect.maxY + 1, row: chipRow[r] ?? 0, chip: true)
            }
        }

        func laneY(_ y: CGFloat, _ k: String, row: Int, chip: Bool) -> CGFloat {
            let set = (chip ? lanesInChipRow[row] : lanesInRow[row]) ?? []
            let order = lanes.filter { set.contains($0) }.firstIndex(of: k) ?? 0
            return y + (chip ? 6 : 7) + CGFloat(order) * gap
        }
        for m in marks {
            let p = pronouns[m.index], n = CGFloat(p.r.count), s = m.span, mid = (s.l + s.r) / 2
            for (j, r) in p.r.enumerated() {
                let k = lane(r, p.w)
                guard let t = targets[k] else { continue }
                let x = mid + (CGFloat(j) - (n - 1) / 2) * min(5, (s.r - s.l) / n)
                let a = laneY(s.y, k, row: m.row, chip: false)
                let b = laneY(t.y, k, row: t.row, chip: t.chip)
                let edge = width - 4 - CGFloat(lanes.firstIndex(of: k) ?? 0) * gap
                let same = !t.chip && t.row == m.row
                let start = CGPoint(x: x, y: s.y), tip = CGPoint(x: t.x, y: t.y - 3), end = CGPoint(x: t.x, y: t.y + 3)
                let points = same
                    ? [start, CGPoint(x: x, y: a), CGPoint(x: t.x, y: a), end]
                    : [start, CGPoint(x: x, y: a), CGPoint(x: edge, y: a), CGPoint(x: edge, y: b), CGPoint(x: t.x, y: b), end]
                arrows.append(Arrow(mark: m.index, ref: r, points: points, tip: tip, dashed: !p.ops.isEmpty))
            }
        }
    }

    enum Hit: Equatable { case pronoun(Int), chip(String), ayah }

    /// لمس قريب من الضمير أو الوسم يكفي.
    func hit(_ p: CGPoint) -> Hit {
        func distance(_ r: CGRect) -> CGFloat {
            hypot(max(r.minX - p.x, 0, p.x - r.maxX), max(r.minY - p.y, 0, p.y - r.maxY))
        }
        if let m = marks.min(by: { distance($0.hit) < distance($1.hit) }), distance(m.hit) < 9 { return .pronoun(m.index) }
        if let c = chips.min(by: { distance($0.rect) < distance($1.rect) }), distance(c.rect) < 7 { return .chip(c.ref) }
        return .ayah
    }
}
