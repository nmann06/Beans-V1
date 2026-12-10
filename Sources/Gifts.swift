import AppKit

enum GiftContent {
    case note(String)
    case photo(NSImage, String)
}

/// Notes and pictures the dog drags onto the screen. Users can add their own
/// in ~/Pictures/Weenie Gifts (images, plus one note per line in notes.txt).
enum GiftBox {
    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/Weenie Gifts", isDirectory: true)
    }

    static let notes = [
        "walk?", "walk??", "WALK.",
        "i dug a hole in your desktop.\nyou're welcome",
        "you've been sitting a long time.\nstretch like me",
        "drink some water.\ni just did. it was great",
        "i love you more than the ball.\nalmost",
        "where is my snack",
        "i did not eat your homework\n(i ate some of your homework)",
        "boop",
        "the mail came. i barked at it.\nwe are safe now",
        "nap time? nap time.",
        "you are my favourite human",
        "i am not long.\nyou are short",
        "10/10 would sniff again",
        "i heard a noise.\nit was me",
        "please throw ball",
        "i found a crumb under the keyboard",
        "this note is for you.\ni chewed it a little",
        "good job today",
        "don't forget to eat lunch",
        "i guarded your desktop all day",
        "can i have a bite",
        "a leaf blew past.\ni handled it",
        "you smell nice",
        "is it dinner yet",
        "i was a good dog today.\nask anyone",
        "zoomies are a lifestyle",
        "i barked at a squirrel for you",
        "you're doing great.\nkeep going",
        "my legs are short\nbut my love is long",
        "who's a good human?\nyou are",
        "take a break.\nlie on the floor with me",
        "i am a hot dog\nbut i am not for eating",
    ]

    static let captions = [
        "found this.\nit's yours now", "i dug this up for you", "look what i found",
        "a present.\ndo not ask where from", "for you",
    ]

    static func ensureFolder() {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let notesFile = folder.appendingPathComponent("notes.txt")
        if !fm.fileExists(atPath: notesFile.path) {
            let sample = """
            # Write your own notes here, one per line. The dog will bring them to you sometimes.
            # Lines starting with # are skipped. Use \\n for a line break inside a note.
            # Pictures (png, jpg, heic, gif) dropped in this folder get brought too.
            you've got this
            """
            try? sample.write(to: notesFile, atomically: true, encoding: .utf8)
        }
    }

    static func welcome(name: String) -> GiftContent {
        .note("hi! i'm \(name).\nclick me for belly rubs.\ntreats are in the little dog\nin your menu bar")
    }

    static func pick() -> GiftContent {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let images = files.filter { ["png", "jpg", "jpeg", "heic", "gif", "tiff", "webp"].contains($0.pathExtension.lowercased()) }
        if !images.isEmpty, Double.random(in: 0..<1) < 0.3,
           let url = images.randomElement(), let img = NSImage(contentsOf: url) {
            return .photo(img, captions.randomElement()!)
        }
        var pool = notes
        if let text = try? String(contentsOf: folder.appendingPathComponent("notes.txt"), encoding: .utf8) {
            let mine = text.split(whereSeparator: \.isNewline)
                .map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\\n", with: "\n") }
                .filter { !$0.isEmpty && !$0.hasPrefix("#") }
            for _ in 0..<3 { pool += mine }   // the owner's own notes come up more often
        }
        return .note(pool.randomElement()!)
    }
}

final class GiftPanel: NSPanel {
    var onClose: ((GiftPanel) -> Void)?

    init(content: GiftContent, name: String, biteLeft: Bool) {
        let size: CGSize
        switch content {
        case .note: size = CGSize(width: 214, height: 164)
        case .photo: size = CGSize(width: 220, height: 262)
        }
        super.init(contentRect: CGRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let v = GiftView(frame: CGRect(origin: .zero, size: size))
        v.content = content
        v.name = name
        v.biteLeft = biteLeft
        v.panel = self
        contentView = v
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show() {
        orderFrontRegardless()
        display()
        invalidateShadow()
    }

    func dismiss() {
        orderOut(nil)
        onClose?(self)
        onClose = nil
    }
}

final class GiftView: NSView {
    var content: GiftContent = .note("")
    var name = "Beans"
    var biteLeft = true
    weak var panel: GiftPanel?
    private let tint: NSColor = [
        NSColor(srgbRed: 1.0, green: 0.94, blue: 0.55, alpha: 1),
        NSColor(srgbRed: 1.0, green: 0.80, blue: 0.86, alpha: 1),
        NSColor(srgbRed: 0.76, green: 0.90, blue: 1.0, alpha: 1),
        NSColor(srgbRed: 0.80, green: 0.96, blue: 0.76, alpha: 1),
    ].randomElement()!

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var paper: CGRect { bounds.insetBy(dx: 9, dy: 9) }
    private var closeRect: CGRect {
        let x = biteLeft ? paper.maxX - 24 : paper.minX + 6
        return CGRect(x: x, y: paper.maxY - 24, width: 18, height: 18)
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if closeRect.insetBy(dx: -5, dy: -5).contains(p) {
            panel?.dismiss()
        } else {
            window?.performDrag(with: event)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        let isPhoto: Bool
        if case .photo = content { isPhoto = true } else { isPhoto = false }
        let paperColor = isPhoto ? NSColor(white: 0.98, alpha: 1) : tint
        let path = CGPath(roundedRect: paper, cornerWidth: 3, cornerHeight: 3, transform: nil)
        ctx.setFillColor(paperColor.cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        if !isPhoto {
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            ctx.setFillColor((tint.blended(withFraction: 0.1, of: .black) ?? tint).cgColor)
            ctx.fill(CGRect(x: paper.minX, y: paper.maxY - 26, width: paper.width, height: 26))
            ctx.restoreGState()
        }

        // bite mark where the dog held it
        let cx = biteLeft ? paper.minX : paper.maxX
        let dir: CGFloat = biteLeft ? 1 : -1
        ctx.setBlendMode(.clear)
        for (dx, dy, r) in [(CGFloat(2), CGFloat(-3), CGFloat(12)), (13, 4, 8), (-1, -15, 7)] {
            let c = CGPoint(x: cx + dx * dir, y: paper.maxY + dy)
            ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        }
        ctx.setBlendMode(.normal)
        // tooth dents
        ctx.setFillColor(NSColor(white: 0, alpha: 0.12).cgColor)
        for (dx, dy) in [(CGFloat(14), CGFloat(-9)), (21, -4), (8, -16), (5, -23)] {
            ctx.fillEllipse(in: CGRect(x: cx + dx * dir - 1.2, y: paper.maxY + dy - 1.2, width: 2.4, height: 2.4))
        }

        // close button
        let cr = closeRect
        ctx.setStrokeColor(NSColor(white: 0.2, alpha: 0.45).cgColor)
        ctx.setLineWidth(1.6)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: cr.minX + 5, y: cr.minY + 5)); ctx.addLine(to: CGPoint(x: cr.maxX - 5, y: cr.maxY - 5))
        ctx.move(to: CGPoint(x: cr.minX + 5, y: cr.maxY - 5)); ctx.addLine(to: CGPoint(x: cr.maxX - 5, y: cr.minY + 5))
        ctx.strokePath()

        let ink = NSColor(srgbRed: 0.17, green: 0.19, blue: 0.32, alpha: 1)
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byWordWrapping

        switch content {
        case .note(let text):
            let font = NSFont(name: "Marker Felt", size: 17) ?? NSFont.systemFont(ofSize: 15, weight: .medium)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink, .paragraphStyle: para]
            let area = CGRect(x: paper.minX + 12, y: paper.minY + 26, width: paper.width - 24, height: paper.height - 56)
            drawCentered(text, attrs, in: area)
        case .photo(let img, let caption):
            let side = paper.width - 24
            let frame = CGRect(x: paper.minX + 12, y: paper.maxY - 12 - side, width: side, height: side)
            let src = img.size
            if src.width > 0, src.height > 0 {
                let crop = min(src.width, src.height)
                let from = CGRect(x: (src.width - crop) / 2, y: (src.height - crop) / 2, width: crop, height: crop)
                img.draw(in: frame, from: from, operation: .sourceOver, fraction: 1)
            }
            let font = NSFont(name: "Marker Felt", size: 14) ?? NSFont.systemFont(ofSize: 13)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink, .paragraphStyle: para]
            drawCentered(caption, attrs, in: CGRect(x: paper.minX + 8, y: paper.minY + 20, width: paper.width - 16, height: frame.minY - paper.minY - 22))
        }

        // signature and paw stamp
        let sigFont = NSFont(name: "Marker Felt", size: 12) ?? NSFont.systemFont(ofSize: 11)
        let sig = NSAttributedString(string: "— \(name)", attributes: [.font: sigFont, .foregroundColor: ink.withAlphaComponent(0.8)])
        let sz = sig.size()
        sig.draw(at: CGPoint(x: paper.maxX - sz.width - 12, y: paper.minY + 7))
        drawPaw(ctx, at: CGPoint(x: paper.minX + 18, y: paper.minY + 14), color: ink.withAlphaComponent(0.25).cgColor)
    }

    private func drawCentered(_ text: String, _ attrs: [NSAttributedString.Key: Any], in area: CGRect) {
        let s = NSAttributedString(string: text, attributes: attrs)
        let h = s.boundingRect(with: CGSize(width: area.width, height: 1000), options: [.usesLineFragmentOrigin]).height
        let r = CGRect(x: area.minX, y: area.midY - h / 2, width: area.width, height: h + 2)
        s.draw(with: r, options: [.usesLineFragmentOrigin])
    }
}

func drawPaw(_ ctx: CGContext, at c: CGPoint, color: CGColor, scale k: CGFloat = 1, facing: CGFloat = 1) {
    ctx.setFillColor(color)
    ctx.fillEllipse(in: CGRect(x: c.x - 3.4 * k, y: c.y - 3 * k, width: 6.8 * k, height: 5.6 * k))
    let toes: [(CGFloat, CGFloat)] = [(-3.6, 3.4), (-1.1, 4.9), (1.6, 4.9), (4.0, 3.2)]
    for (dx, dy) in toes {
        let x = c.x + dx * k * facing
        ctx.fillEllipse(in: CGRect(x: x - 1.3 * k, y: c.y + dy * k - 1.3 * k, width: 2.6 * k, height: 2.6 * k))
    }
}
