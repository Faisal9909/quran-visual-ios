import CoreText
import UIKit

enum AyahFocus: Equatable {
    case none
    case pronoun(Int)
    case ref(String)
    case dimmed                      // التركيز على آية أخرى
}

final class AyahView: UIView {
    private(set) var layout: AyahLayout?
    private var pronouns: [Pronoun] = []
    private var refs: [String: Referent] = [:]
    var ayahFocus: AyahFocus = .none { didSet { if ayahFocus != oldValue { setNeedsDisplay() } } }
    var isCurrent = false { didSet { if isCurrent != oldValue { setNeedsDisplay() } } }
    var pulse: (word: Int, color: String)? { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (v: AyahView, _: UITraitCollection) in v.setNeedsDisplay() }
    }
    required init?(coder: NSCoder) { fatalError() }

    func configure(layout: AyahLayout, pronouns: [Pronoun], refs: [String: Referent]) {
        self.layout = layout
        self.pronouns = pronouns
        self.refs = refs
        setNeedsDisplay()
    }

    private func color(_ ref: String) -> UIColor { Palette.ref(refs[ref]?.c) }

    private func isOn(_ i: Int) -> Bool {
        switch ayahFocus {
        case .none: return true
        case .pronoun(let k): return k == i
        case .ref(let r): return pronouns[i].r.contains(r)
        case .dimmed: return false
        }
    }

    override func draw(_ rect: CGRect) {
        guard let layout, let ctx = UIGraphicsGetCurrentContext() else { return }
        if isCurrent {
            Palette.accent.withAlphaComponent(0.1).setFill()
            UIBezierPath(roundedRect: bounds.insetBy(dx: 0, dy: 1), cornerRadius: 8).fill()
        }
        if let pulse, pulse.word < layout.wordRects.count {
            Palette.ref(pulse.color).withAlphaComponent(0.28).setFill()
            UIBezierPath(roundedRect: layout.wordRects[pulse.word].insetBy(dx: -3, dy: 0), cornerRadius: 6).fill()
        }
        ctx.setLineCap(.butt)
        for u in layout.underlines {
            ctx.setStrokeColor(color(u.ref).withAlphaComponent(0.28).cgColor)
            ctx.setLineWidth(5)
            for s in u.spans {
                ctx.move(to: CGPoint(x: s.l + 1, y: s.y - 3)); ctx.addLine(to: CGPoint(x: s.r - 1, y: s.y - 3))
            }
            ctx.strokePath()
        }

        ctx.saveGState()
        ctx.textMatrix = .identity
        ctx.translateBy(x: 0, y: bounds.height)
        ctx.scaleBy(x: 1, y: -1)
        for l in layout.lines {
            ctx.setFillColor((l.isMarker ? Palette.muted : Palette.ink).cgColor)
            ctx.textPosition = CGPoint(x: l.x, y: bounds.height - l.baseline)
            CTLineDraw(l.ct, ctx)
        }
        ctx.restoreGState()

        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        for a in layout.arrows {
            let c = color(a.ref).withAlphaComponent(isOn(a.mark) ? 1 : 0.1).cgColor
            ctx.setStrokeColor(c)
            ctx.setFillColor(c)
            ctx.setLineWidth(1.7)
            ctx.setLineDash(phase: 0, lengths: a.dashed ? [3, 4] : [])
            ctx.addPath(Self.rounded(a.points))
            ctx.strokePath()
            ctx.move(to: a.tip)
            ctx.addLine(to: CGPoint(x: a.tip.x - 4.2, y: a.tip.y + 7))
            ctx.addLine(to: CGPoint(x: a.tip.x + 4.2, y: a.tip.y + 7))
            ctx.closePath()
            ctx.fillPath()
        }
        ctx.setLineDash(phase: 0, lengths: [])
        for m in layout.marks {
            let p = pronouns[m.index]
            let c = p.r.count > 1 ? Palette.ink : color(p.r[0])
            ctx.setStrokeColor(c.withAlphaComponent(isOn(m.index) ? 1 : 0.1).cgColor)
            ctx.setLineWidth(2.4)
            let pad = min(1.5, (m.span.r - m.span.l) / 6), y = m.span.y
            ctx.move(to: CGPoint(x: m.span.l + pad, y: y - 5))
            ctx.addLine(to: CGPoint(x: m.span.l + pad, y: y))
            ctx.addLine(to: CGPoint(x: m.span.r - pad, y: y))
            ctx.addLine(to: CGPoint(x: m.span.r - pad, y: y - 5))
            ctx.strokePath()
        }

        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.baseWritingDirection = .rightToLeft
        style.lineBreakMode = .byTruncatingTail
        for c in layout.chips {
            color(c.ref).withAlphaComponent(0.12).setFill()
            UIBezierPath(roundedRect: c.rect, cornerRadius: 7).fill()
            ((refs[c.ref]?.n ?? "") as NSString).draw(in: c.rect.insetBy(dx: 4, dy: 4), withAttributes: [
                .font: AyahLayout.chipFont, .foregroundColor: color(c.ref), .paragraphStyle: style])
        }

        Palette.line.setFill()
        ctx.fill(CGRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1))
    }

    static func rounded(_ input: [CGPoint], radius: CGFloat = 5) -> CGPath {
        var p: [CGPoint] = []
        for q in input where p.isEmpty || hypot(q.x - p[p.count - 1].x, q.y - p[p.count - 1].y) > 0.5 { p.append(q) }
        let path = CGMutablePath()
        guard let first = p.first, let last = p.last, p.count > 1 else { return path }
        path.move(to: first)
        for i in 1..<(p.count - 1) {
            let a = p[i - 1], b = p[i], c = p[i + 1]
            let l1 = hypot(b.x - a.x, b.y - a.y), l2 = hypot(c.x - b.x, c.y - b.y), q = min(radius, l1 / 2, l2 / 2)
            path.addLine(to: CGPoint(x: b.x - (b.x - a.x) / l1 * q, y: b.y - (b.y - a.y) / l1 * q))
            path.addQuadCurve(to: CGPoint(x: b.x + (c.x - b.x) / l2 * q, y: b.y + (c.y - b.y) / l2 * q), control: b)
        }
        path.addLine(to: last)
        return path
    }
}
