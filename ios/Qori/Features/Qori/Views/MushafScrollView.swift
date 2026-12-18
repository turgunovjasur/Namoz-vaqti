import UIKit

struct MushafPassage {
    let text: NSAttributedString
    let verses: [NSRange]
    let accessibilityText: String

    private var font: UIFont? {
        guard text.length > 0 else { return nil }
        return text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont
    }

    var insets: UIEdgeInsets {
        let margin = max(12, ceil((font?.pointSize ?? 0) * 0.4))
        return UIEdgeInsets(top: margin, left: margin, bottom: margin * 2, right: margin)
    }

    var lineDrawingOutset: CGFloat { ceil(font?.lineHeight ?? 0) }
}

private struct VerseLines {
    let top: CGFloat
    let bottom: CGFloat

    static func measure(_ ranges: [NSRange], using manager: NSLayoutManager) -> [VerseLines] {
        ranges.map { range in
            let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            let first = manager.lineFragmentRect(forGlyphAt: glyphs.location, effectiveRange: nil)
            let last = manager.lineFragmentRect(forGlyphAt: max(glyphs.location, NSMaxRange(glyphs) - 1),
                                                effectiveRange: nil)
            return VerseLines(top: first.minY, bottom: last.maxY)
        }
    }
}

// Use the same glyph layout that drew the text, including RTL and wrapped lines.
private func verseAt(_ point: CGPoint, origin: CGPoint, ranges: [NSRange],
                     manager: NSLayoutManager, container: NSTextContainer) -> Int? {
    let local = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
    guard manager.usedRect(for: container).contains(local) else { return nil }
    let glyph = manager.glyphIndex(for: local, in: container)
    guard glyph < manager.numberOfGlyphs,
          manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container).contains(local)
    else { return nil }
    let character = manager.characterIndexForGlyph(at: glyph)
    return ranges.firstIndex { NSLocationInRange(character, $0) }
}

private func highlightPath(_ range: NSRange, origin: CGPoint, manager: NSLayoutManager,
                           container: NSTextContainer) -> CGPath {
    let glyphs = manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
    let path = CGMutablePath()
    manager.enumerateEnclosingRects(forGlyphRange: glyphs,
                                    withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0),
                                    in: container) { rect, _ in
        path.addRoundedRect(in: rect.offsetBy(dx: origin.x, dy: origin.y), cornerWidth: 4, cornerHeight: 4)
    }
    return path
}

private final class MushafTiles: CATiledLayer {
    override class func fadeDuration() -> CFTimeInterval { 0 }
}

private final class MushafTileLayout: NSObject, CALayerDelegate {
    private let storage: NSTextStorage
    private let manager = NSLayoutManager()
    private let container: NSTextContainer
    private let drawingLock = NSLock()
    private let origin: CGPoint
    private let lineDrawingOutset: CGFloat
    let pageHeight: CGFloat

    let verseLines: [VerseLines]

    init(passage: MushafPassage, width: CGFloat) {
        let insets = passage.insets
        origin = CGPoint(x: insets.left, y: insets.top)
        lineDrawingOutset = passage.lineDrawingOutset
        storage = NSTextStorage(attributedString: passage.text)
        container = NSTextContainer(size: CGSize(width: width - insets.left - insets.right, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        storage.addLayoutManager(manager)
        manager.addTextContainer(container)
        manager.ensureLayout(for: container)
        pageHeight = insets.top + ceil(manager.usedRect(for: container).maxY) + insets.bottom
        verseLines = VerseLines.measure(passage.verses, using: manager)
        super.init()
    }

    func verse(at point: CGPoint, ranges: [NSRange]) -> Int? {
        drawingLock.lock()
        defer { drawingLock.unlock() }
        return verseAt(point, origin: origin, ranges: ranges, manager: manager, container: container)
    }

    func highlight(_ range: NSRange) -> CGPath {
        drawingLock.lock()
        defer { drawingLock.unlock() }
        return highlightPath(range, origin: origin, manager: manager, container: container)
    }

    func draw(_ layer: CALayer, in context: CGContext) {
        // CATiledLayer calls from worker threads; a TextKit stack has one owner at a time.
        drawingLock.lock()
        defer { drawingLock.unlock() }
        // A word's coloured ink can extend beyond its advance and line fragment.
        // Draw complete nearby lines and let the tile clip the resulting pixels.
        let clip = context.boundingBoxOfClipPath.offsetBy(dx: -origin.x, dy: -origin.y)
        let lines = CGRect(x: 0, y: clip.minY - lineDrawingOutset, width: container.size.width,
                           height: clip.height + 2 * lineDrawingOutset)
        let range = manager.glyphRange(forBoundingRect: lines, in: container)
        UIGraphicsPushContext(context)
        manager.drawGlyphs(forGlyphRange: range, at: origin)
        UIGraphicsPopContext()
    }
}

private final class MushafScrollView: UIScrollView {
    private var tiles: MushafTiles?
    // CALayer holds its drawing delegate weakly.
    fileprivate private(set) var tileLayout: MushafTileLayout?
    var verseLines: [VerseLines] { tileLayout?.verseLines ?? [] }
    private var passage: MushafPassage?
    private var layoutWidth: CGFloat = 0

    func display(_ passage: MushafPassage) {
        self.passage = passage
        layoutWidth = 0
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        guard let passage, width != layoutWidth, width > passage.insets.left + passage.insets.right else { return }
        layoutWidth = width
        let layout = MushafTileLayout(passage: passage, width: width)
        let height = layout.pageHeight
        let scale = traitCollection.displayScale
        let replacement = MushafTiles()
        replacement.contentsScale = scale
        replacement.tileSize = CGSize(width: ceil(width * scale), height: ceil(220 * scale))
        replacement.levelsOfDetail = 1
        replacement.levelsOfDetailBias = 0
        replacement.delegate = layout
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tiles?.delegate = nil
        tiles?.removeFromSuperlayer()
        replacement.frame = CGRect(x: 0, y: 0, width: width, height: height)
        layer.insertSublayer(replacement, at: 0)
        tiles = replacement
        tileLayout = layout
        contentSize = CGSize(width: width, height: height)
        replacement.setNeedsDisplay()
        CATransaction.commit()
    }
}

// The rail is a sibling of the scroll view so dragging it never pans the text.
final class MushafReaderPane: UIView, UITextViewDelegate {
    let reader: UIScrollView
    private let rail = VerseRail()
    private let highlight = CAShapeLayer()
    private var selection: Int?
    var onPageTap: (() -> Void)?
    var onReadingPosition: ((Int) -> Void)?
    var onSelectVerse: ((Int) -> Void)?
    private var passage: MushafPassage?
    private var lines: [VerseLines] = []
    private var measuredWidth: CGFloat = 0
    private var pendingVerse: Int?

    init(nativeText: Bool) {
        if nativeText {
            // Keep the native text-navigation rotor for VoiceOver.
            let text = UITextView(usingTextLayoutManager: false)
            text.isEditable = false
            text.isSelectable = false
            text.backgroundColor = .clear
            text.textContainer.lineFragmentPadding = 0
            reader = text
        } else {
            reader = MushafScrollView()
            reader.isAccessibilityElement = true
            reader.accessibilityTraits = .staticText
        }
        super.init(frame: .zero)
        reader.accessibilityLanguage = "ar"
        reader.contentInsetAdjustmentBehavior = .never
        reader.showsVerticalScrollIndicator = false
        reader.delegate = self
        rail.accessibilityIdentifier = "qori.mushaf.verseRail"
        addSubview(reader)
        addSubview(rail)
        highlight.fillColor = UIColor.systemGreen.withAlphaComponent(0.23).cgColor
        reader.layer.addSublayer(highlight)
        let press = UILongPressGestureRecognizer(target: self, action: #selector(heldVerse(_:)))
        reader.addGestureRecognizer(press)
        if !nativeText {
            let tap = UITapGestureRecognizer(target: self, action: #selector(tappedPage))
            tap.require(toFail: press)
            reader.addGestureRecognizer(tap)
        } else {
            reader.accessibilityCustomActions = [UIAccessibilityCustomAction(name: "Oyatni tinglash yoki saqlash") { [weak self] _ in
                guard let self, !self.lines.isEmpty else { return false }
                self.onSelectVerse?(self.rail.current - 1)
                return true
            }]
        }
        rail.onPress = { [weak self] in
            guard let reader = self?.reader else { return }
            reader.setContentOffset(reader.contentOffset, animated: false)
        }
        rail.onSelect = { [weak self] verse in self?.goToVerse(verse) }
    }

    required init?(coder: NSCoder) { fatalError() }

    @objc private func tappedPage() { onPageTap?() }

    @objc private func heldVerse(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let passage else { return }
        let point = gesture.location(in: reader)
        let index: Int?
        if let tiled = reader as? MushafScrollView {
            index = tiled.tileLayout?.verse(at: point, ranges: passage.verses)
        } else if let native = reader as? UITextView {
            index = verseAt(point, origin: CGPoint(x: passage.insets.left, y: passage.insets.top),
                            ranges: passage.verses, manager: native.layoutManager, container: native.textContainer)
        } else { return }
        if let index { onSelectVerse?(index) }
    }

    func select(_ index: Int?) {
        guard index != selection else { return }
        selection = index
        updateHighlight()
    }

    private func updateHighlight() {
        highlight.path = nil
        guard let selection, let passage, passage.verses.indices.contains(selection) else { return }
        let range = passage.verses[selection]
        if let tiled = reader as? MushafScrollView {
            highlight.path = tiled.tileLayout?.highlight(range)
        } else if let native = reader as? UITextView {
            highlight.path = highlightPath(range, origin: CGPoint(x: passage.insets.left, y: passage.insets.top),
                                          manager: native.layoutManager, container: native.textContainer)
        }
    }

    func display(_ passage: MushafPassage, reset: Bool, verseReferences: [String]?, initialVerse: Int?) {
        pendingVerse = reset ? (initialVerse ?? 1) : rail.current
        self.passage = passage
        measuredWidth = 0
        lines = []
        if let tiled = reader as? MushafScrollView { tiled.display(passage) }
        if let native = reader as? UITextView {
            native.textContainerInset = passage.insets
            native.attributedText = passage.text
        }
        rail.verseReferences = verseReferences
        rail.count = passage.verses.count
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        reader.frame = bounds
        rail.frame = CGRect(x: 0, y: 0, width: VerseRail.touchWidth, height: bounds.height)
        guard let passage, reader.bounds.width > passage.insets.left + passage.insets.right, bounds.height > 0 else { return }
        if measuredWidth != reader.bounds.width {
            let anchor = pendingVerse ?? rail.current
            measuredWidth = reader.bounds.width
            reader.layoutIfNeeded()
            if let tiled = reader as? MushafScrollView {
                lines = tiled.verseLines
            } else if let native = reader as? UITextView {
                native.layoutManager.ensureLayout(for: native.textContainer)
                lines = VerseLines.measure(passage.verses, using: native.layoutManager)
            }
            updateHighlight()
            pendingVerse = anchor
        }
        // Leave enough space to bring the last verse up to the same reading position.
        if let last = lines.last {
            let bottom = max(0, last.top + reader.bounds.height - reader.contentSize.height)
            if reader.contentInset.bottom != bottom { reader.contentInset.bottom = bottom }
        }
        if let verse = pendingVerse, !lines.isEmpty {
            pendingVerse = nil
            jump(to: verse)
        }
    }

    private func jump(to verse: Int) {
        guard lines.indices.contains(verse - 1) else { return }
        // Match the first line's top margin, including when two ayahs share a line.
        reader.setContentOffset(CGPoint(x: 0, y: lines[verse - 1].top), animated: false)
        rail.current = verse
    }

    func goToVerse(_ verse: Int) {
        jump(to: verse)
        onReadingPosition?(verse)
        rail.showWhileScrolling()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard !lines.isEmpty else { return }
        if scrollView.isDragging || scrollView.isDecelerating { rail.showWhileScrolling() }
        // Find the first verse that still has text on the top reading line.
        let y = scrollView.contentOffset.y
        var low = 0
        var high = lines.count
        while low < high {
            let mid = (low + high) / 2
            if lines[mid].bottom <= y { low = mid + 1 } else { high = mid }
        }
        rail.current = min(low + 1, lines.count)
        if scrollView.isDragging || scrollView.isDecelerating || UIAccessibility.isVoiceOverRunning {
            onReadingPosition?(rail.current)
        }
    }
}

final class VerseRail: UIControl {
    private let green = UIColor(red: 0.03, green: 0.35, blue: 0.20, alpha: 1)
    private let visuals = UIView()
    private let track = UIView()
    private let halo = UIView()
    private let thumb = UIView()
    private let badge = UILabel()
    private let inset: CGFloat = 14
    static let touchWidth = AppControl.minimumHeight
    var onPress: (() -> Void)?
    var onSelect: ((Int) -> Void)?
    var verseReferences: [String]? { didSet { refresh() } }
    var count = 0 {
        didSet {
            selection = nil
            updateIdleVisibility()
            refresh()
        }
    }
    var current = 1 { didSet { if oldValue != current { refresh() } } }
    private var selection: Int?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityLabel = "Oyat raqami"
        accessibilityLanguage = "uz"
        accessibilityTraits = .adjustable
        isHidden = true
        NotificationCenter.default.addObserver(self, selector: #selector(voiceOverChanged(_:)),
                                               name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil)
        tintTrack(green)
        badge.textAlignment = .center
        badge.layer.masksToBounds = true
        visuals.isUserInteractionEnabled = false
        addSubview(visuals)
        for view in [track, halo, thumb, badge] { visuals.addSubview(view) }
        refresh()
    }

    required init?(coder: NSCoder) { fatalError() }

    func showWhileScrolling() {
        guard count > 0 else { return }
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(fadeWhenIdle), object: nil)
        isHidden = false
        if visuals.alpha != 1 {
            visuals.layer.removeAllAnimations()
            visuals.alpha = 1
        }
        if selection == nil {
            perform(#selector(fadeWhenIdle), with: nil, afterDelay: 2, inModes: [.common])
        }
    }

    @objc private func voiceOverChanged(_ notification: Notification) { updateIdleVisibility() }

    private func updateIdleVisibility() {
        // Keep the adjustable element available to VoiceOver even when the ink is hidden.
        visuals.alpha = 0
        isHidden = count == 0 || !UIAccessibility.isVoiceOverRunning
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        visuals.alpha > 0 && super.point(inside: point, with: event)
    }

    @objc private func fadeWhenIdle() {
        guard selection == nil else { return }
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.18,
                       delay: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.visuals.alpha = 0
        } completion: { _ in
            if self.visuals.alpha == 0 { self.updateIdleVisibility() }
        }
    }

    func tintTrack(_ color: UIColor) {
        track.backgroundColor = color.withAlphaComponent(0.25)
        thumb.backgroundColor = color
        halo.backgroundColor = color.withAlphaComponent(0.14)
    }

    private func refresh() {
        let verse = selection ?? current
        let active = selection != nil
        badge.font = .monospacedDigitSystemFont(ofSize: active ? 15 : 10, weight: .semibold)
        let reference = verseReferences.flatMap { $0.indices.contains(verse - 1) ? $0[verse - 1] : nil }
        badge.text = active ? (reference ?? "\(verse)-oyat") : "\(verse) / \(count)"
        badge.textColor = active ? .white : green
        badge.backgroundColor = active ? green : UIColor(red: 0.87, green: 0.92, blue: 0.82, alpha: 1)
        badge.layer.cornerRadius = active ? 7 : 4
        halo.isHidden = !active
        accessibilityValue = reference ?? "\(verse) / \(count)"
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        visuals.frame = bounds
        let x: CGFloat = 9
        let length = max(0, bounds.height - 2 * inset)
        let fraction = CGFloat((selection ?? current) - 1) / CGFloat(max(1, count - 1))
        let y = inset + length * fraction
        track.frame = CGRect(x: x - 0.5, y: inset, width: 1, height: length)
        thumb.frame = CGRect(x: x - 4, y: y - 4, width: 8, height: 8)
        thumb.layer.cornerRadius = 4
        halo.frame = thumb.frame.insetBy(dx: -8, dy: -8)
        halo.layer.cornerRadius = 12
        let active = selection != nil
        let height: CGFloat = active ? 30 : 19
        let width = ceil(badge.intrinsicContentSize.width) + (active ? 16 : 6)
        badge.frame = CGRect(x: active ? 24 : 16,
                             y: min(max(0, y - height / 2), max(0, bounds.height - height)),
                             width: width, height: height)
    }

    private func verse(at touch: UITouch) -> Int {
        let progress = min(1, max(0, (touch.location(in: self).y - inset) / max(1, bounds.height - 2 * inset)))
        return 1 + Int((progress * CGFloat(max(0, count - 1))).rounded())
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard count > 0 else { return false }
        onPress?()
        selection = verse(at: touch)
        showWhileScrolling()
        refresh()
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let next = verse(at: touch)
        if next != selection { selection = next; refresh() }
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        let target = touch.map(verse(at:)) ?? selection
        selection = nil
        if let target { onSelect?(target) }
        showWhileScrolling()
        refresh()
    }

    override func cancelTracking(with event: UIEvent?) {
        selection = nil
        showWhileScrolling()
        refresh()
    }

    override func accessibilityIncrement() { onSelect?(min(count, current + 1)) }
    override func accessibilityDecrement() { onSelect?(max(1, current - 1)) }
}
