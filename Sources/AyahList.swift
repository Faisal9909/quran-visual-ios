import SwiftUI
import UIKit

/// قائمة الآيات. ارتفاع كل آية محسوب مسبقًا، فيقع الانتقال إلى أي آية في موضعه.
struct AyahList: UIViewControllerRepresentable {
    @ObservedObject var model: ReaderModel
    let fontSize: Double
    let openSurah: (Int) -> Void

    func makeUIViewController(context: Context) -> AyahListController { AyahListController(model: model) }
    func updateUIViewController(_ c: AyahListController, context: Context) {
        c.openSurah = openSurah
        c.refresh(fontSize: CGFloat(fontSize))
    }
}

final class AyahListController: UITableViewController {
    private enum Row { case header, basmala, sub(Int), ayah(Int), footer }

    let model: ReaderModel
    var openSurah: (Int) -> Void = { _ in }
    private var rows: [Row] = []
    private var layouts: [Int: AyahLayout] = [:]
    private var fontSize: CGFloat = 0
    private var width: CGFloat = 0
    private var section: Int?
    private var doneScroll = -1
    private var pulse: (v: Int, w: Int, c: String)?
    static let margin: CGFloat = 16

    init(model: ReaderModel) {
        self.model = model
        super.init(style: .plain)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        tableView.separatorStyle = .none
        tableView.backgroundColor = Palette.bg
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        tableView.register(AyahCell.self, forCellReuseIdentifier: "ayah")
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (c: AyahListController, _: UITraitCollection) in
            c.width = 0
            c.view.setNeedsLayout()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = tableView.bounds.width - 2 * Self.margin
        if w > 0, w != width { width = w; rebuild() }
    }

    func refresh(fontSize f: CGFloat) {
        let anchor = f != fontSize ? topAyah() : nil
        let changed = f != fontSize || model.section != section
        fontSize = f
        section = model.section
        guard width > 0 else { return }
        tableView.contentInset.bottom = model.sheet == nil ? 0 : tableView.bounds.height * ReaderScreen.sheetFraction
        if changed {
            rebuild()
            if let anchor { move(to: .ayahTop(anchor), animated: false) }
        } else {
            updateVisible()
            performScroll(animated: true)
        }
    }

    private func rebuild() {
        rows = [.header]
        let r = model.range
        layouts = Self.layouts(model.surah, range: r, width: width, fontSize: fontSize)
        if r.lowerBound == 1, model.surah.basmala != nil { rows.append(.basmala) }
        if let s = model.section, let subs = model.surah.sections?[s].subs {
            for (i, u) in subs.enumerated() { rows.append(.sub(i)); rows += (u.a...u.b).map { .ayah($0) } }
        } else {
            rows += r.map { .ayah($0) }
        }
        rows.append(.footer)
        tableView.reloadData()
        tableView.layoutIfNeeded()
        performScroll(animated: false)
    }

    /// كل آية مستقلة عن غيرها، فتُحسب على أنوية المعالج معًا.
    static func layouts(_ s: Surah, range: ClosedRange<Int>, width: CGFloat, fontSize: CGFloat) -> [Int: AyahLayout] {
        let first = range.lowerBound, chipFont = AyahLayout.chipFont
        var out = [AyahLayout?](repeating: nil, count: range.count)
        out.withUnsafeMutableBufferPointer { buffer in
            let b = buffer.baseAddress!
            DispatchQueue.concurrentPerform(iterations: range.count) { i in
                let v = first + i
                b[i] = AyahLayout(words: s.words(v), verse: v, pronouns: s.pronouns(in: v), refs: s.refs,
                                  width: width, fontSize: fontSize, chipFont: chipFont)
            }
        }
        return Dictionary(uniqueKeysWithValues: out.enumerated().map { (first + $0.offset, $0.element!) })
    }

    private func layout(_ v: Int) -> AyahLayout {
        if let l = layouts[v] { return l }
        let s = model.surah
        let l = AyahLayout(words: s.words(v), verse: v, pronouns: s.pronouns(in: v), refs: s.refs, width: width, fontSize: fontSize)
        layouts[v] = l
        return l
    }

    // MARK: - الصفوف

    override func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { rows.count }

    override func tableView(_ t: UITableView, heightForRowAt i: IndexPath) -> CGFloat {
        if case .ayah(let v) = rows[i.row] { return layout(v).size.height }
        return UITableView.automaticDimension
    }
    override func tableView(_ t: UITableView, estimatedHeightForRowAt i: IndexPath) -> CGFloat {
        if case .ayah(let v) = rows[i.row] { return layout(v).size.height }
        return 80
    }

    override func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
        if case .ayah(let v) = rows[i.row] {
            let c = t.dequeueReusableCell(withIdentifier: "ayah", for: i) as! AyahCell
            c.configure(v, layout: layout(v), model: model)
            c.update(model, pulse: pulse.flatMap { $0.v == v ? ($0.w, $0.c) : nil })
            return c
        }
        let c = t.dequeueReusableCell(withIdentifier: "row", for: i)
        c.selectionStyle = .none
        c.backgroundColor = .clear
        let surah = model.surah
        switch rows[i.row] {
        case .header:
            c.contentConfiguration = host { ReaderNote(surah: surah) }
        case .basmala:
            let size = fontSize
            c.contentConfiguration = host { QuranLine(text: surah.basmala ?? "", size: size) }
        case .sub(let k):
            if let s = model.section, let u = surah.sections?[s].subs[k] {
                c.contentConfiguration = host { SubHeader(sub: u, sources: surah.sources) }
            }
        default:
            let model = model, open = openSurah
            c.contentConfiguration = host { ReaderFooter(model: model, openSurah: open) }
        }
        return c
    }

    private func host<V: View>(@ViewBuilder _ v: () -> V) -> some UIContentConfiguration {
        let view = v()
        return UIHostingConfiguration {
            view.frame(maxWidth: .infinity).environment(\.layoutDirection, .rightToLeft)
        }
        .margins(.horizontal, Self.margin)
    }

    private func updateVisible() {
        for case let c as AyahCell in tableView.visibleCells {
            c.update(model, pulse: pulse.flatMap { $0.v == c.verse ? ($0.w, $0.c) : nil })
        }
    }

    // MARK: - الانتقال

    private func performScroll(animated: Bool) {
        guard let r = model.scroll, r.id != doneScroll else { return }
        doneScroll = r.id
        move(to: r.place, animated: animated)
    }

    private func row(of v: Int) -> Int? {
        rows.firstIndex { if case .ayah(let x) = $0 { return x == v } else { return false } }
    }

    private func move(to place: ScrollRequest.Place, animated: Bool) {
        let visible = tableView.bounds.height - tableView.adjustedContentInset.top - tableView.adjustedContentInset.bottom
        func offset() -> CGFloat? {
            let top = tableView.adjustedContentInset.top
            func rect(_ v: Int) -> CGRect? { row(of: v).map { tableView.rectForRow(at: IndexPath(row: $0, section: 0)) } }
            switch place {
            case .top:
                return -top
            case .ayahTop(let v):
                guard let k = row(of: v) else { return nil }
                if k > 0, case .sub = rows[k - 1] { return tableView.rectForRow(at: IndexPath(row: k - 1, section: 0)).minY - top }
                return tableView.rectForRow(at: IndexPath(row: k, section: 0)).minY - top - 8
            case .pronoun(let v, let i):
                guard let r = rect(v), i < layout(v).marks.count else { return nil }
                let h = layout(v).marks[i].hit.offsetBy(dx: 0, dy: r.minY), y0 = tableView.contentOffset.y + top
                if h.minY >= y0 + 8, h.maxY + 24 <= y0 + visible { return nil }
                return h.midY - top - visible * 0.45
            case .word(let v, let w, _):
                guard let r = rect(v), w < layout(v).wordRects.count else { return nil }
                return layout(v).wordRects[w].midY + r.minY - top - visible * 0.35
            }
        }
        func clamp(_ y: CGFloat) -> CGFloat {
            let top = -tableView.adjustedContentInset.top
            return max(top, min(y, tableView.contentSize.height + tableView.adjustedContentInset.bottom - tableView.bounds.height))
        }
        if let y = offset().map(clamp) {
            if animated, !UIAccessibility.isReduceMotionEnabled, abs(y - tableView.contentOffset.y) < tableView.bounds.height * 2 {
                tableView.setContentOffset(CGPoint(x: 0, y: y), animated: true)
            } else {
                // المرة الثانية بعد قياس العناوين التي صارت ظاهرة
                for _ in 0..<2 {
                    if let y = offset().map(clamp) { tableView.setContentOffset(CGPoint(x: 0, y: y), animated: false) }
                    tableView.layoutIfNeeded()
                }
                savePosition()
            }
        }
        if case .word(let v, let w, let c) = place {
            pulse = (v, w, c)
            updateVisible()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
                self?.pulse = nil
                self?.updateVisible()
            }
        }
    }

    private func topAyah() -> Int? {
        let y = tableView.contentOffset.y + tableView.adjustedContentInset.top + 24
        for i in tableView.indexPathsForVisibleRows ?? [] where tableView.rectForRow(at: i).maxY > y {
            if case .ayah(let v) = rows[i.row] { return v }
        }
        return nil
    }
    private func savePosition() {
        guard let v = topAyah() else { return }
        UserDefaults.standard.set(ReadingPosition(surah: model.surah.n, ayah: v).text, forKey: ReadingPosition.key)
    }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); savePosition() }
    override func scrollViewDidEndDecelerating(_ s: UIScrollView) { savePosition() }
    override func scrollViewDidEndScrollingAnimation(_ s: UIScrollView) { savePosition() }
    override func scrollViewDidEndDragging(_ s: UIScrollView, willDecelerate d: Bool) { if !d { savePosition() } }
}

final class AyahCell: UITableViewCell {
    let ayah = AyahView()
    private(set) var verse = 0
    private weak var model: ReaderModel?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .none
        backgroundColor = .clear
        contentView.addSubview(ayah)
        ayah.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap)))
        ayah.isAccessibilityElement = true
        ayah.accessibilityTraits = .button
        ayah.accessibilityLanguage = "ar"
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        ayah.frame = contentView.bounds.insetBy(dx: AyahListController.margin, dy: 0)
    }

    func configure(_ v: Int, layout: AyahLayout, model: ReaderModel) {
        verse = v
        self.model = model
        let s = model.surah, list = s.pronouns(in: v)
        ayah.configure(layout: layout, pronouns: list, refs: s.refs)
        ayah.accessibilityIdentifier = "ayah-\(v)"
        ayah.accessibilityLabel = s.words(v).joined(separator: " ") + "، الآية " + ar(v)
        ayah.accessibilityHint = "يفتح شرح الآية"
        ayah.accessibilityCustomActions = list.enumerated().map { i, p in
            UIAccessibilityCustomAction(name: "الضمير \(p.t) في \(coreWord(s.words(v)[p.w]))") { [weak model] _ in
                model?.openPronoun(v, i)
                return true
            }
        }
    }

    func update(_ model: ReaderModel, pulse: (Int, String)?) {
        ayah.ayahFocus = model.focus(in: verse)
        ayah.isCurrent = model.currentAyah == verse
        ayah.pulse = pulse.map { (word: $0.0, color: $0.1) }
    }

    @objc private func tap(_ g: UITapGestureRecognizer) {
        guard let layout = ayah.layout, let model else { return }
        switch layout.hit(g.location(in: ayah)) {
        case .pronoun(let i): model.openPronoun(verse, i)
        case .chip(let r): model.openReferent(r, from: verse)
        case .ayah: model.openTafsir(verse)
        }
    }
}
