import AppKit

/// A little kitchen-timer box for focus sessions: three seven-segment digits (H:MM)
/// above a knob. One full turn of the knob is one hour; keep turning for more.
/// While it runs, the knob slowly turns back toward zero. The hour digit only changes
/// when the dog presses the button on the side of the box.
final class FocusTimerPanel: NSPanel {
    enum State { case idle, running, ringing }

    // layout, in panel coordinates (the margins leave room for the button and the shake)
    static let size = CGSize(width: 190, height: 240)
    static let boxRect = CGRect(x: 20, y: 10, width: 150, height: 220)
    /// The bomb's dial is smaller and sits to the left, next to the dynamite.
    static var knobCenter: CGPoint {
        let b = boxRect
        return Settings.shared.timerStyle == .bomb ? CGPoint(x: b.minX + 50, y: b.minY + 86) : CGPoint(x: b.minX + 75, y: b.minY + 74)
    }
    static var dialRadius: CGFloat { Settings.shared.timerStyle == .bomb ? 38 : 58 }
    static let buttonY: CGFloat = FocusTimerPanel.boxRect.minY + 40
    static let buttonOut: CGFloat = 12
    static let maxSeconds: Double = 599 * 60      // 9:59 is all three digits can show

    /// Where the dog holds the box when carrying it while facing `facing`:
    /// the top corner of the side nearest the dog.
    static func grip(facing: CGFloat) -> CGPoint {
        CGPoint(x: facing > 0 ? boxRect.minX + 5 : boxRect.maxX - 5, y: boxRect.maxY - 16)
    }

    var onGrab: ((FocusTimerPanel) -> Void)?
    var onMoved: ((FocusTimerPanel) -> Void)?
    var onClose: ((FocusTimerPanel) -> Void)?
    var onStart: (() -> Void)?
    var onFinish: (() -> Void)?

    private(set) var timerState = State.idle
    private(set) var remaining: Double = 0
    private(set) var shownHours = 0
    private(set) var turning = false
    private(set) var ringT: Double = 0
    private(set) var pressAnim: CGFloat = 0
    private var dial: Double = 0
    private var lastAngle: CGFloat = 0
    private var wasRunning = false
    private var deadline: Double = 0
    private var pendingSince: Double?
    private var dings = 0
    private var lastBeep = -1
    private var lastDrawKey = -1
    let timerView: FocusTimerView

    init(origin: CGPoint) {
        timerView = FocusTimerView(frame: CGRect(origin: .zero, size: FocusTimerPanel.size))
        super.init(contentRect: CGRect(origin: origin, size: FocusTimerPanel.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        timerView.panel = self
        contentView = timerView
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

    // MARK: time

    var isRunning: Bool { timerState == .running }
    /// Whole minutes left, rounded up, as a kitchen timer shows them.
    var minutesLeft: Int { max(0, Int(ceil(remaining / 60 - 1e-6))) }
    var actualHours: Int { minutesLeft / 60 }
    /// The hour has rolled over but nobody has pressed the button yet.
    var needsPress: Bool { timerState == .running && shownHours > actualHours }

    /// Seconds until the display goes from H:00 to (H-1):59, i.e. until the next press.
    var secondsToNextHour: Double {
        guard timerState == .running, actualHours >= 1 else { return .infinity }
        return remaining - Double(actualHours * 60 - 1) * 60
    }

    var displayHours: Int { timerState == .running ? shownHours : actualHours }
    /// While waiting for the press, the minutes hold at :00 so the time never looks like it went up.
    var displayMinutes: Int { needsPress ? 0 : minutesLeft % 60 }

    /// Knob position as a fraction of a turn, clockwise from the top.
    var knobTurns: Double {
        let secs = turning ? dial : remaining
        return secs.truncatingRemainder(dividingBy: 3600) / 3600
    }

    var buttonOnLeft: Bool {
        guard let screen = NSScreen.screens.first else { return true }
        return frame.midX > screen.frame.midX     // the button faces the middle of the screen
    }

    /// The end of the button, in screen coordinates.
    var buttonTip: CGPoint {
        let b = FocusTimerPanel.boxRect
        let x = buttonOnLeft ? b.minX - FocusTimerPanel.buttonOut : b.maxX + FocusTimerPanel.buttonOut
        return CGPoint(x: frame.minX + x, y: frame.minY + FocusTimerPanel.buttonY)
    }

    func start(seconds: Double) {
        remaining = min(max(0, seconds), FocusTimerPanel.maxSeconds)
        guard remaining > 0 else { return }
        deadline = Date().timeIntervalSince1970 + remaining
        timerState = .running
        shownHours = actualHours
        pendingSince = nil
        lastBeep = -1
        redraw()
    }

    func stopRinging() {
        timerState = .idle
        remaining = 0
        shownHours = 0
        redraw()
    }

    /// The dog pressed the button: the hour digit goes down by one.
    func pressHour() {
        pressAnim = 1
        Sounds.shared.play("click", volume: 0.35)
        if shownHours > actualHours { shownHours -= 1 }
        pendingSince = nil
        redraw()
    }

    // MARK: knob

    func beginTurn(at angle: CGFloat) {
        wasRunning = timerState == .running
        if timerState == .ringing { remaining = 0 }
        timerState = .idle                 // holding the knob pauses it
        pendingSince = nil
        shownHours = actualHours
        turning = true
        dial = remaining
        lastAngle = angle
        redraw()
    }

    func turn(to angle: CGFloat) {
        var d = lastAngle - angle         // clockwise is positive
        while d > .pi { d -= 2 * .pi }
        while d < -.pi { d += 2 * .pi }
        lastAngle = angle
        dial = min(max(0, dial + Double(d / (2 * .pi)) * 3600), FocusTimerPanel.maxSeconds)
        let snapped = (dial / 60).rounded() * 60
        if snapped != remaining {
            remaining = snapped
            Sounds.shared.play("tick", volume: 0.12)
        }
        shownHours = actualHours
        redraw()
    }

    func endTurn() {
        turning = false
        if remaining >= 60 {
            start(seconds: remaining)
            if !wasRunning { onStart?() }
        } else {
            remaining = 0
            shownHours = 0
            redraw()
        }
    }

    // MARK: per frame, called by the world

    func advance(_ dt: Double) {
        let now = Date().timeIntervalSince1970
        if timerState == .running {
            remaining = max(0, deadline - now)
            if Settings.shared.timerStyle == .bomb {
                let sec = Int(ceil(remaining))
                if sec <= 10 && sec > 0 && sec != lastBeep {
                    lastBeep = sec
                    Sounds.shared.play("beep", volume: 0.25)
                }
            }
            if needsPress {
                if pendingSince == nil { pendingSince = now }
                // the dog couldn't make it (it's being held, say): change the hour anyway
                if let p = pendingSince, now - p > 45 {
                    shownHours = actualHours
                    pendingSince = nil
                }
            }
            if remaining <= 0 {
                timerState = .ringing
                ringT = 0
                dings = 0
                shownHours = 0
                pendingSince = nil
                onFinish?()
            }
        }
        if timerState == .ringing && isVisible {      // a bomb that went off is already gone
            ringT += dt
            if Double(dings) <= ringT && dings < 6 {
                dings += 1
                Sounds.shared.play("ding", volume: 0.4)
            }
            if ringT > 30 { stopRinging() }
        }
        let animating = pressAnim > 0
        if animating { pressAnim = max(0, pressAnim - CGFloat(dt) * 3) }

        let key = timerState == .running ? Int(now * 2) : -1     // colon blink and knob, twice a second
        if turning || timerState == .ringing || animating || key != lastDrawKey {
            lastDrawKey = key
            redraw()
        }
    }

    func redraw() { timerView.needsDisplay = true }
}

final class FocusTimerView: NSView {
    weak var panel: FocusTimerPanel?
    private enum Drag { case none, knob, move }
    private var drag = Drag.none
    private var startMouse = CGPoint.zero
    private var startOrigin = CGPoint.zero
    private var moved = false

    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var closeRect: CGRect {
        let b = FocusTimerPanel.boxRect
        let left = panel?.buttonOnLeft ?? true
        let inset: CGFloat = Settings.shared.timerStyle == .cute ? 32 : 25     // the cute box has rounder corners
        let y: CGFloat = Settings.shared.timerStyle == .cute ? b.maxY - 30 : b.maxY - 25
        return CGRect(x: left ? b.maxX - inset : b.minX + inset - 18, y: y, width: 18, height: 18)
    }

    private func angle(_ p: CGPoint) -> CGFloat {
        let c = FocusTimerPanel.knobCenter
        return atan2(p.y - c.y, p.x - c.x)
    }

    // MARK: mouse

    override func mouseDown(with event: NSEvent) {
        guard let pn = panel else { return }
        let p = convert(event.locationInWindow, from: nil)
        pn.onGrab?(pn)
        moved = false
        drag = .none
        if pn.timerState == .ringing {
            pn.stopRinging()
            return
        }
        if closeRect.insetBy(dx: -5, dy: -5).contains(p) {
            pn.dismiss()
            return
        }
        if p.dist(FocusTimerPanel.knobCenter) <= FocusTimerPanel.dialRadius {
            drag = .knob
            pn.beginTurn(at: angle(p))
            return
        }
        drag = .move
        startMouse = NSEvent.mouseLocation
        startOrigin = pn.frame.origin
    }

    override func mouseDragged(with event: NSEvent) {
        guard let pn = panel else { return }
        switch drag {
        case .knob:
            pn.turn(to: angle(convert(event.locationInWindow, from: nil)))
        case .move:
            let m = NSEvent.mouseLocation
            pn.setFrameOrigin(CGPoint(x: startOrigin.x + m.x - startMouse.x, y: startOrigin.y + m.y - startMouse.y))
            moved = true
            needsDisplay = true      // the button may swap sides
        case .none:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let pn = panel else { return }
        switch drag {
        case .knob: pn.endTurn()
        case .move: if moved { pn.onMoved?(pn) }
        case .none: break
        }
        drag = .none
    }

    // MARK: drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let pn = panel else { return }
        let style = Settings.shared.timerStyle
        ctx.clear(bounds)
        ctx.saveGState()
        if pn.timerState == .ringing && pn.ringT < 6 {
            let k = CGFloat(max(0, 1 - pn.ringT.truncatingRemainder(dividingBy: 1) * 2.5))
            ctx.translateBy(x: sin(CGFloat(pn.ringT) * 70) * 2.5 * k, y: 0)
        }
        let left = pn.buttonOnLeft
        switch style {
        case .bomb:
            drawBombButton(ctx, left: left, press: pn.pressAnim)
            drawBombBody(ctx, running: pn.isRunning)
            drawDynamite(ctx, running: pn.isRunning)
        case .cute:
            drawCuteButton(ctx, left: left, press: pn.pressAnim)
            drawCuteBody(ctx)
        }
        drawDisplay(ctx, pn, style)
        drawDial(ctx, turns: CGFloat(pn.knobTurns), style)
        drawLabel(style)
        drawClose(ctx, style)
        ctx.restoreGState()
    }

    private func roundRect(_ ctx: CGContext, _ r: CGRect, _ radius: CGFloat, fill: CGColor) {
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
        ctx.setFillColor(fill)
        ctx.fillPath()
    }

    private func heart(_ ctx: CGContext, at c: CGPoint, r: CGFloat, color: CGColor) {
        ctx.setFillColor(color)
        ctx.move(to: CGPoint(x: c.x, y: c.y - r * 0.9))
        ctx.addCurve(to: CGPoint(x: c.x - r, y: c.y + r * 0.3),
                     control1: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.45), control2: CGPoint(x: c.x - r, y: c.y - r * 0.1))
        ctx.addArc(center: CGPoint(x: c.x - r * 0.5, y: c.y + r * 0.3), radius: r * 0.5, startAngle: .pi, endAngle: 0, clockwise: true)
        ctx.addArc(center: CGPoint(x: c.x + r * 0.5, y: c.y + r * 0.3), radius: r * 0.5, startAngle: .pi, endAngle: 0, clockwise: true)
        ctx.addCurve(to: CGPoint(x: c.x, y: c.y - r * 0.9),
                     control1: CGPoint(x: c.x + r, y: c.y - r * 0.1), control2: CGPoint(x: c.x + r * 0.3, y: c.y - r * 0.45))
        ctx.closePath()
        ctx.fillPath()
    }

    private func buttonOut(_ press: CGFloat) -> CGFloat { FocusTimerPanel.buttonOut * (1 - 0.7 * press) }

    // MARK: bomb: a bundle of dynamite with a timer taped on

    private func drawBombButton(_ ctx: CGContext, left: Bool, press: CGFloat) {
        let b = FocusTimerPanel.boxRect
        let out = buttonOut(press)
        let h: CGFloat = 26
        let y = FocusTimerPanel.buttonY - h / 2
        let r = left ? CGRect(x: b.minX - out, y: y, width: out + 8, height: h)
                     : CGRect(x: b.maxX - 8, y: y, width: out + 8, height: h)
        let path = CGPath(roundedRect: r, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.addPath(path)
        ctx.setFillColor(rgb(0.86, 0.27, 0.20))
        ctx.fillPath()
        ctx.setFillColor(rgb(1, 1, 1, 0.3))
        ctx.fill(CGRect(x: r.minX + 3, y: r.maxY - 6, width: r.width - 6, height: 2.5))
        ctx.addPath(path)
        ctx.setStrokeColor(rgb(0.45, 0.12, 0.08, 0.8))
        ctx.setLineWidth(1)
        ctx.strokePath()
        ctx.setFillColor(rgb(0.12, 0.12, 0.13))
        ctx.fill(CGRect(x: left ? b.minX - 1 : b.maxX - 3, y: y - 3, width: 4, height: h + 6))
    }

    private func drawBombBody(_ ctx: CGContext, running: Bool) {
        let b = FocusTimerPanel.boxRect
        let x0 = b.minX, y0 = b.minY

        // the breadboard
        let board = CGPath(roundedRect: b, cornerWidth: 6, cornerHeight: 6, transform: nil)
        ctx.addPath(board)
        ctx.setFillColor(rgb(0.94, 0.93, 0.89))
        ctx.fillPath()
        ctx.addPath(board)
        ctx.setStrokeColor(rgb(0.68, 0.66, 0.60))
        ctx.setLineWidth(1)
        ctx.strokePath()
        // power rails down both edges
        ctx.setLineWidth(1.2)
        for (x, red) in [(x0 + 5, true), (x0 + 13, false), (b.maxX - 13, false), (b.maxX - 5, true)] {
            ctx.setStrokeColor(red ? rgb(0.85, 0.2, 0.2, 0.8) : rgb(0.2, 0.35, 0.85, 0.8))
            ctx.move(to: CGPoint(x: x, y: y0 + 8))
            ctx.addLine(to: CGPoint(x: x, y: b.maxY - 8))
            ctx.strokePath()
        }
        ctx.setFillColor(rgb(0.52, 0.50, 0.47))
        var y = y0 + 10
        while y < b.maxY - 8 {
            for x in [x0 + 9, b.maxX - 9] { ctx.fill(CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8)) }
            var x = x0 + 21
            while x < b.maxX - 18 {
                ctx.fill(CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8))
                x += 6
            }
            y += 6
        }
        // centre channel
        ctx.setFillColor(rgb(0.82, 0.80, 0.75))
        ctx.fill(CGRect(x: b.midX - 1.5, y: y0 + 6, width: 3, height: b.height - 12))

        // the IC the three displays are wired into
        let chip = FocusTimerView.bombChip
        ctx.setFillColor(rgb(0.7, 0.7, 0.72))
        for k in 0..<10 {
            let px = chip.minX + 4 + CGFloat(k) * 7.4
            ctx.fill(CGRect(x: px, y: chip.minY - 2.5, width: 2.2, height: chip.height + 5))
        }
        roundRect(ctx, chip, 1.5, fill: rgb(0.12, 0.12, 0.13))
        ctx.setFillColor(rgb(0.3, 0.3, 0.32))
        ctx.fillEllipse(in: CGRect(x: chip.minX + 2.5, y: chip.midY - 1.5, width: 3, height: 3))
        let part = NSAttributedString(string: "NE555", attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 7, weight: .medium),
            .foregroundColor: NSColor(white: 0.75, alpha: 1),
        ])
        part.draw(at: CGPoint(x: chip.midX - part.size().width / 2, y: chip.midY - part.size().height / 2))

        // a resistor
        let ry = y0 + 46
        ctx.setStrokeColor(rgb(0.6, 0.6, 0.62))
        ctx.setLineWidth(1)
        ctx.move(to: CGPoint(x: x0 + 70, y: ry)); ctx.addLine(to: CGPoint(x: x0 + 98, y: ry))
        ctx.strokePath()
        let body = CGRect(x: x0 + 76, y: ry - 3, width: 16, height: 6)
        roundRect(ctx, body, 3, fill: rgb(0.86, 0.76, 0.58))
        for (k, col) in [rgb(0.55, 0.3, 0.1), rgb(0.1, 0.1, 0.1), rgb(0.9, 0.5, 0.1)].enumerated() {
            ctx.setFillColor(col)
            ctx.fill(CGRect(x: body.minX + 3.5 + CGFloat(k) * 3.5, y: body.minY, width: 1.6, height: body.height))
        }

        // a blinking LED
        let blink = running && Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1) < 0.5
        let led = CGPoint(x: x0 + 92, y: y0 + 114)
        ctx.setStrokeColor(rgb(0.6, 0.6, 0.62))
        ctx.move(to: CGPoint(x: led.x - 2, y: led.y - 9)); ctx.addLine(to: CGPoint(x: led.x - 2, y: led.y))
        ctx.move(to: CGPoint(x: led.x + 2, y: led.y - 9)); ctx.addLine(to: CGPoint(x: led.x + 2, y: led.y))
        ctx.strokePath()
        ctx.saveGState()
        if blink { ctx.setShadow(offset: .zero, blur: 8, color: rgb(1, 0.2, 0.1, 0.9)) }
        ctx.setFillColor(blink ? rgb(1, 0.25, 0.15) : rgb(0.55, 0.1, 0.08))
        ctx.fillEllipse(in: CGRect(x: led.x - 4.5, y: led.y - 4.5, width: 9, height: 9))
        ctx.restoreGState()

        // a 9 volt battery
        let bat = CGRect(x: x0 + 22, y: y0 + 16, width: 46, height: 24)
        roundRect(ctx, bat, 3, fill: rgb(0.15, 0.15, 0.16))
        roundRect(ctx, CGRect(x: bat.minX + 3, y: bat.minY + 3, width: 14, height: bat.height - 6), 2, fill: rgb(0.85, 0.65, 0.15))
        ctx.setFillColor(rgb(0.75, 0.75, 0.78))
        ctx.fill(CGRect(x: bat.maxX, y: bat.midY + 2, width: 4, height: 6))
        ctx.fillEllipse(in: CGRect(x: bat.maxX, y: bat.midY - 8, width: 5, height: 6))
        let nine = NSAttributedString(string: "9V", attributes: [
            .font: NSFont.systemFont(ofSize: 10, weight: .heavy),
            .foregroundColor: NSColor(white: 0.95, alpha: 1),
        ])
        nine.draw(at: CGPoint(x: bat.minX + 22, y: bat.midY - nine.size().height / 2))

        // jumper wires, ends tucked under the dial, chip and dynamite
        let wires: [(CGColor, CGPoint, CGPoint, CGPoint, CGPoint)] = [
            (rgb(0.9, 0.15, 0.12), CGPoint(x: x0 + 92, y: y0 + 129), CGPoint(x: x0 + 96, y: y0 + 116), CGPoint(x: x0 + 86, y: y0 + 98), CGPoint(x: x0 + 104, y: y0 + 96)),
            (rgb(0.98, 0.82, 0.15), CGPoint(x: x0 + 72, y: y0 + 34), CGPoint(x: x0 + 84, y: y0 + 40), CGPoint(x: x0 + 92, y: y0 + 54), CGPoint(x: x0 + 104, y: y0 + 52)),
            (rgb(0.2, 0.45, 0.95), CGPoint(x: x0 + 80, y: y0 + 84), CGPoint(x: x0 + 92, y: y0 + 86), CGPoint(x: x0 + 94, y: y0 + 74), CGPoint(x: x0 + 104, y: y0 + 72)),
            (rgb(0.15, 0.65, 0.3), CGPoint(x: x0 + 24, y: y0 + 28), CGPoint(x: x0 + 12, y: y0 + 34), CGPoint(x: x0 + 16, y: y0 + 52), CGPoint(x: x0 + 13, y: y0 + 60)),
        ]
        // three wires from each display down into the IC
        let colors = [rgb(0.9, 0.15, 0.12), rgb(0.98, 0.82, 0.15), rgb(0.2, 0.45, 0.95), rgb(0.15, 0.65, 0.3),
                      rgb(1.0, 0.55, 0.1), rgb(0.95, 0.95, 0.95), rgb(0.6, 0.3, 0.85), rgb(0.15, 0.15, 0.15), rgb(0.9, 0.15, 0.12)]
        var displayWires: [(CGColor, CGPoint, CGPoint, CGPoint, CGPoint)] = []
        for (i, m) in FocusTimerView.bombDigits.enumerated() {
            for (k, x) in [m.minX + 8, m.midX, m.maxX - 8].enumerated() {
                let pin = [0, 1, 2, 3, 4, 5, 7, 8, 9][i * 3 + k]
                let a = CGPoint(x: x, y: m.minY - 2)
                let e = CGPoint(x: chip.minX + 5.1 + CGFloat(pin) * 7.4, y: chip.maxY + 1.5)
                displayWires.append((colors[i * 3 + k], a, CGPoint(x: a.x, y: a.y - 9), CGPoint(x: e.x, y: e.y + 9), e))
            }
        }
        ctx.setLineCap(.round)
        for (col, a, c1, c2, e) in wires + displayWires {
            ctx.setStrokeColor(col)
            ctx.setLineWidth(2.4)
            ctx.move(to: a)
            ctx.addCurve(to: e, control1: c1, control2: c2)
            ctx.strokePath()
        }
    }

    /// One stick of dynamite taped to the breadboard, fuse lit while the timer runs.
    private func drawDynamite(_ ctx: CGContext, running: Bool) {
        let b = FocusTimerPanel.boxRect
        let stick = CGRect(x: b.minX + 100, y: b.minY + 16, width: 32, height: 112)
        // fuse
        let tip = CGPoint(x: stick.midX + 12, y: stick.maxY + 12)
        ctx.setStrokeColor(rgb(0.55, 0.45, 0.30))
        ctx.setLineWidth(2.2)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: stick.midX, y: stick.maxY - 2))
        ctx.addQuadCurve(to: tip, control: CGPoint(x: stick.midX - 2, y: stick.maxY + 12))
        ctx.strokePath()
        if running {
            let flick = CGFloat.random(in: 0.7...1.2)
            ctx.setFillColor(rgb(1, 0.55, 0.1, 0.7))
            ctx.fillEllipse(in: CGRect(x: tip.x - 4 * flick, y: tip.y - 4 * flick, width: 8 * flick, height: 8 * flick))
            ctx.setFillColor(rgb(1, 0.95, 0.5))
            ctx.fillEllipse(in: CGRect(x: tip.x - 2, y: tip.y - 2, width: 4, height: 4))
        }
        // the stick
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 1, height: -2), blur: 3, color: rgb(0, 0, 0, 0.3))
        ctx.addPath(CGPath(roundedRect: stick, cornerWidth: 8, cornerHeight: 8, transform: nil))
        ctx.setFillColor(rgb(0.7, 0.12, 0.09))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: stick, cornerWidth: 8, cornerHeight: 8, transform: nil))
        ctx.clip()
        if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                              colors: [rgb(0.50, 0.07, 0.06), rgb(0.86, 0.20, 0.15), rgb(0.95, 0.38, 0.30), rgb(0.55, 0.08, 0.06)] as CFArray,
                              locations: [0, 0.35, 0.5, 1]) {
            ctx.drawLinearGradient(g, start: CGPoint(x: stick.minX, y: 0), end: CGPoint(x: stick.maxX, y: 0), options: [])
        }
        ctx.restoreGState()
        // tape
        for y in [stick.minY + 14, stick.maxY - 24] {
            let t = CGRect(x: stick.minX - 5, y: y, width: stick.width + 10, height: 9)
            roundRect(ctx, t, 1.5, fill: rgb(0.13, 0.13, 0.14))
            ctx.setFillColor(rgb(1, 1, 1, 0.12))
            ctx.fill(CGRect(x: t.minX + 2, y: t.maxY - 2.5, width: t.width - 4, height: 1.2))
        }
        // TNT, reading up the stick
        let tnt = NSAttributedString(string: "TNT", attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .black),
            .foregroundColor: NSColor(white: 1, alpha: 0.9),
            .kern: 2,
        ])
        let sz = tnt.size()
        ctx.saveGState()
        ctx.translateBy(x: stick.midX, y: stick.midY)
        ctx.rotate(by: .pi / 2)
        tnt.draw(at: CGPoint(x: -sz.width / 2 + 1, y: -sz.height / 2))
        ctx.restoreGState()
    }

    // MARK: cute: a round peach box with floppy ears

    private func drawCuteButton(_ ctx: CGContext, left: Bool, press: CGFloat) {
        // a little bone
        let b = FocusTimerPanel.boxRect
        let out = buttonOut(press)
        let y = FocusTimerPanel.buttonY
        let edge = left ? b.minX + 6 : b.maxX - 6
        let tip = left ? b.minX - out : b.maxX + out
        let dir: CGFloat = left ? -1 : 1
        let knobX = tip - dir * 6
        let fill = rgb(0.99, 0.96, 0.90)
        let line = rgb(0.75, 0.58, 0.45)
        ctx.setLineWidth(1.2)
        let shaft = CGRect(x: min(edge, knobX), y: y - 4.5, width: abs(edge - knobX), height: 9)
        for c in [CGPoint(x: knobX, y: y - 5.5), CGPoint(x: knobX, y: y + 5.5)] {
            let r = CGRect(x: c.x - 6, y: c.y - 6, width: 12, height: 12)
            ctx.setFillColor(fill)
            ctx.fillEllipse(in: r)
            ctx.setStrokeColor(line)
            ctx.strokeEllipse(in: r)
        }
        ctx.setFillColor(fill)
        ctx.fill(shaft)
        ctx.setStrokeColor(line)
        ctx.move(to: CGPoint(x: shaft.minX, y: shaft.minY)); ctx.addLine(to: CGPoint(x: shaft.maxX, y: shaft.minY))
        ctx.move(to: CGPoint(x: shaft.minX, y: shaft.maxY)); ctx.addLine(to: CGPoint(x: shaft.maxX, y: shaft.maxY))
        ctx.strokePath()
    }

    private func drawCuteBody(_ ctx: CGContext) {
        let b = FocusTimerPanel.boxRect
        roundRect(ctx, b, 32, fill: rgb(0.96, 0.76, 0.68))
        roundRect(ctx, CGRect(x: b.minX + 3, y: b.minY + 4, width: b.width - 6, height: b.height - 6), 29, fill: rgb(1.0, 0.89, 0.84))
        // floppy ears
        let ear = rgb(0.62, 0.40, 0.26)
        for (x, tilt) in [(b.minX - 2, CGFloat(0.22)), (b.maxX + 2, CGFloat(-0.22))] {
            ctx.saveGState()
            ctx.translateBy(x: x, y: b.maxY - 44)
            ctx.rotate(by: tilt)
            ctx.setFillColor(ear)
            ctx.fillEllipse(in: CGRect(x: -11, y: -28, width: 22, height: 56))
            ctx.setFillColor(rgb(0.72, 0.50, 0.36))
            ctx.fillEllipse(in: CGRect(x: -6, y: -20, width: 12, height: 38))
            ctx.restoreGState()
        }
        // blushing cheeks
        ctx.setFillColor(rgb(1.0, 0.55, 0.62, 0.45))
        ctx.fillEllipse(in: CGRect(x: b.minX + 16, y: b.minY + 134, width: 20, height: 10))
        ctx.fillEllipse(in: CGRect(x: b.maxX - 36, y: b.minY + 134, width: 20, height: 10))
    }

    // MARK: display

    /// The bomb's three separate seven-segment displays, and the IC they feed.
    static var bombDigits: [CGRect] {
        let b = FocusTimerPanel.boxRect
        return [12, 58, 104].map { CGRect(x: b.minX + $0, y: b.minY + 156, width: 34, height: 48) }
    }
    static var bombChip: CGRect {
        let b = FocusTimerPanel.boxRect
        return CGRect(x: b.minX + 18, y: b.minY + 128, width: 76, height: 12)
    }

    static func displayRect(_ style: TimerStyle) -> CGRect {
        let b = FocusTimerPanel.boxRect
        switch style {
        case .bomb: return CGRect(x: b.minX + 12, y: b.minY + 156, width: 126, height: 48)
        case .cute: return CGRect(x: b.midX - 46, y: b.minY + 154, width: 92, height: 42)
        }
    }

    private func drawDisplay(_ ctx: CGContext, _ pn: FocusTimerPanel, _ style: TimerStyle) {
        let d = FocusTimerView.displayRect(style)
        let on: CGColor, off: CGColor
        switch style {
        case .bomb:
            for m in FocusTimerView.bombDigits {
                ctx.setFillColor(rgb(0.7, 0.7, 0.72))
                for k in 0..<5 { ctx.fill(CGRect(x: m.minX + 4 + CGFloat(k) * 6, y: m.minY - 3, width: 2, height: 4)) }
                roundRect(ctx, m, 3, fill: rgb(0.14, 0.13, 0.13))
                roundRect(ctx, m.insetBy(dx: 2.5, dy: 2.5), 2, fill: rgb(0.06, 0.04, 0.04))
            }
            on = rgb(1, 0.27, 0.18)
            off = rgb(1, 0.27, 0.18, 0.08)
        case .cute:
            roundRect(ctx, d, 14, fill: rgb(0.93, 0.66, 0.58))
            roundRect(ctx, d.insetBy(dx: 3, dy: 3), 11, fill: rgb(0.88, 0.97, 0.90))
            on = rgb(0.42, 0.26, 0.20)
            off = rgb(0.42, 0.26, 0.20, 0.07)
        }

        var lit = true
        var colon = true
        switch pn.timerState {
        case .ringing:
            lit = pn.ringT.truncatingRemainder(dividingBy: 0.5) < 0.3
            colon = lit
        case .running:
            colon = Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1) < 0.5
        case .idle:
            break
        }
        let m = pn.displayMinutes
        let digits = [pn.displayHours, m / 10, m % 10]
        switch style {
        case .bomb:
            let size = CGSize(width: 22, height: 38)
            for (i, m) in FocusTimerView.bombDigits.enumerated() {
                drawDigit(ctx, digits[i], at: CGPoint(x: m.minX + 5, y: m.minY + 5), size: size, style: style, lit: lit, on: on, off: off)
            }
            // the colon is two loose LEDs on the breadboard
            let cx = (FocusTimerView.bombDigits[0].maxX + FocusTimerView.bombDigits[1].minX) / 2
            ctx.saveGState()
            if colon { ctx.setShadow(offset: .zero, blur: 4, color: on.copy(alpha: 0.8)) }
            ctx.setFillColor(colon ? on : rgb(0.45, 0.1, 0.08))
            for dy in [-8, 8] as [CGFloat] {
                ctx.fillEllipse(in: CGRect(x: cx - 2.8, y: d.midY + dy - 2.8, width: 5.6, height: 5.6))
            }
            ctx.restoreGState()
        case .cute:
            let size = CGSize(width: 17, height: 26)
            for (i, x) in [CGFloat(13), 44, 64].enumerated() {
                drawDigit(ctx, digits[i], at: CGPoint(x: d.minX + x, y: d.minY + 8), size: size, style: style, lit: lit, on: on, off: off)
            }
            let pink = rgb(0.95, 0.42, 0.55, colon ? 1 : 0.15)
            heart(ctx, at: CGPoint(x: d.minX + 37, y: d.midY + 5), r: 3, color: pink)
            heart(ctx, at: CGPoint(x: d.minX + 37, y: d.midY - 5), r: 3, color: pink)
        }
    }

    private static let segmentMasks: [UInt8] = [0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07, 0x7F, 0x6F]

    private func drawDigit(_ ctx: CGContext, _ n: Int, at o: CGPoint, size: CGSize, style: TimerStyle,
                           lit: Bool, on: CGColor, off: CGColor) {
        let w = size.width, h = size.height
        let mask = FocusTimerView.segmentMasks[max(0, min(9, n))]
        ctx.saveGState()
        ctx.translateBy(x: o.x, y: o.y)
        switch style {
        case .bomb:
            // classic hexagonal LED segments with a slight slant
            let t: CGFloat = 6, g: CGFloat = 1
            func hseg(_ yc: CGFloat) -> [CGPoint] {
                let x0 = t / 2 + g, x1 = w - t / 2 - g
                return [CGPoint(x: x0, y: yc), CGPoint(x: x0 + t / 2, y: yc + t / 2), CGPoint(x: x1 - t / 2, y: yc + t / 2),
                        CGPoint(x: x1, y: yc), CGPoint(x: x1 - t / 2, y: yc - t / 2), CGPoint(x: x0 + t / 2, y: yc - t / 2)]
            }
            func vseg(_ xc: CGFloat, _ y0: CGFloat, _ y1: CGFloat) -> [CGPoint] {
                let a = y0 + g, b = y1 - g
                return [CGPoint(x: xc, y: a), CGPoint(x: xc + t / 2, y: a + t / 2), CGPoint(x: xc + t / 2, y: b - t / 2),
                        CGPoint(x: xc, y: b), CGPoint(x: xc - t / 2, y: b - t / 2), CGPoint(x: xc - t / 2, y: a + t / 2)]
            }
            // segments a to g
            let segs = [hseg(h - t / 2), vseg(w - t / 2, h / 2, h - t / 2), vseg(w - t / 2, t / 2, h / 2), hseg(t / 2),
                        vseg(t / 2, t / 2, h / 2), vseg(t / 2, h / 2, h - t / 2), hseg(h / 2)]
            ctx.concatenate(CGAffineTransform(a: 1, b: 0, c: 0.08, d: 1, tx: 0, ty: 0))
            for pass in 0..<2 {
                let litPass = pass == 1
                if litPass { ctx.setShadow(offset: .zero, blur: 5, color: on.copy(alpha: 0.7)) }
                for (i, pts) in segs.enumerated() {
                    let isOn = lit && mask & (1 << i) != 0
                    guard isOn == litPass else { continue }
                    ctx.setFillColor(isOn ? on : off)
                    ctx.addLines(between: pts)
                    ctx.closePath()
                    ctx.fillPath()
                }
            }
        case .cute:
            // soft round-ended strokes
            let t: CGFloat = 4.5, gap: CGFloat = 3
            let l = t / 2, r = w - t / 2, top = h - t / 2, mid = h / 2, bot = t / 2
            let ends: [(CGPoint, CGPoint)] = [
                (CGPoint(x: l, y: top), CGPoint(x: r, y: top)), (CGPoint(x: r, y: top), CGPoint(x: r, y: mid)),
                (CGPoint(x: r, y: mid), CGPoint(x: r, y: bot)), (CGPoint(x: l, y: bot), CGPoint(x: r, y: bot)),
                (CGPoint(x: l, y: mid), CGPoint(x: l, y: bot)), (CGPoint(x: l, y: top), CGPoint(x: l, y: mid)),
                (CGPoint(x: l, y: mid), CGPoint(x: r, y: mid)),
            ]
            ctx.setLineWidth(t)
            ctx.setLineCap(.round)
            for (i, (a, b)) in ends.enumerated() {
                let isOn = lit && mask & (1 << i) != 0
                let len = max(0.01, a.dist(b))
                let u = CGPoint(x: (b.x - a.x) / len, y: (b.y - a.y) / len)
                ctx.setStrokeColor(isOn ? on : off)
                ctx.move(to: a + u * gap)
                ctx.addLine(to: b - u * gap)
                ctx.strokePath()
            }
        }
        ctx.restoreGState()
    }

    // MARK: dial and knob

    private func drawDial(_ ctx: CGContext, turns: CGFloat, _ style: TimerStyle) {
        let c = FocusTimerPanel.knobCenter
        let R: CGFloat = 58       // drawn at full size, then scaled to the style's dial radius
        let cute = style == .cute
        func dir(_ a: CGFloat) -> CGPoint { CGPoint(x: sin(a), y: cos(a)) }   // clockwise from the top
        let a = turns * 2 * .pi
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let u = FocusTimerPanel.dialRadius / R
        ctx.translateBy(x: c.x, y: c.y)
        ctx.scaleBy(x: u, y: u)
        ctx.translateBy(x: -c.x, y: -c.y)

        ctx.setFillColor(cute ? rgb(1.0, 0.95, 0.91) : rgb(0.66, 0.67, 0.66))
        ctx.fillEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2))
        if !cute {
            ctx.setStrokeColor(rgb(0.3, 0.3, 0.3))
            ctx.setLineWidth(1.5)
            ctx.strokeEllipse(in: CGRect(x: c.x - R, y: c.y - R, width: R * 2, height: R * 2))
        }

        // what's left of this hour
        if a > 0.001 {
            ctx.setFillColor(cute ? rgb(1.0, 0.55, 0.65, 0.4) : rgb(0.86, 0.15, 0.10, 0.45))
            ctx.move(to: c)
            ctx.addArc(center: c, radius: cute ? 48 : 47, startAngle: .pi / 2, endAngle: .pi / 2 - a, clockwise: true)
            ctx.closePath()
            ctx.fillPath()
        }

        if cute {
            // dots every five minutes and a heart at zero
            ctx.setFillColor(rgb(0.80, 0.55, 0.50))
            for i in 1..<12 {
                let p = c + dir(CGFloat(i) / 12 * 2 * .pi) * 52
                ctx.fillEllipse(in: CGRect(x: p.x - 2.2, y: p.y - 2.2, width: 4.4, height: 4.4))
            }
            heart(ctx, at: CGPoint(x: c.x, y: c.y + 52), r: 5, color: rgb(0.95, 0.42, 0.55))
        } else {
            ctx.setLineCap(.round)
            for i in 1..<60 {
                let ta = CGFloat(i) / 60 * 2 * .pi
                let major = i % 5 == 0
                ctx.setStrokeColor(rgb(0.12, 0.12, 0.12, major ? 0.9 : 0.6))
                ctx.setLineWidth(major ? 1.6 : 0.8)
                ctx.move(to: c + dir(ta) * (major ? 49 : 52))
                ctx.addLine(to: c + dir(ta) * 56)
                ctx.strokePath()
            }
            ctx.setFillColor(rgb(0.86, 0.15, 0.10))
            ctx.move(to: CGPoint(x: c.x - 4, y: c.y + 57))
            ctx.addLine(to: CGPoint(x: c.x + 4, y: c.y + 57))
            ctx.addLine(to: CGPoint(x: c.x, y: c.y + 49))
            ctx.closePath()
            ctx.fillPath()
        }

        let k: CGFloat = 42
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 4, color: rgb(0, 0, 0, cute ? 0.2 : 0.35))
        ctx.setFillColor(cute ? rgb(0.86, 0.62, 0.40) : rgb(0.25, 0.24, 0.26))
        ctx.fillEllipse(in: CGRect(x: c.x - k, y: c.y - k, width: k * 2, height: k * 2))
        ctx.restoreGState()

        if cute {
            // a cookie with a paw print; the toes point at the time
            ctx.setFillColor(rgb(0.93, 0.72, 0.50))
            ctx.fillEllipse(in: CGRect(x: c.x - 37, y: c.y - 37, width: 74, height: 74))
            ctx.saveGState()
            ctx.translateBy(x: c.x, y: c.y)
            ctx.rotate(by: -a)
            ctx.setFillColor(rgb(0.62, 0.40, 0.26, 0.5))
            for (x, y) in [(-22, -12), (20, -16), (-14, 22), (24, 8)] as [(CGFloat, CGFloat)] {   // choc chips
                ctx.fillEllipse(in: CGRect(x: x - 2.5, y: y - 2, width: 5, height: 4))
            }
            let paw = rgb(1.0, 0.93, 0.86)
            ctx.setFillColor(paw)
            ctx.fillEllipse(in: CGRect(x: -12, y: -17, width: 24, height: 20))
            for (x, y) in [(-13, 8), (-5, 15), (5, 15), (13, 8)] as [(CGFloat, CGFloat)] {
                ctx.fillEllipse(in: CGRect(x: x - 5, y: y - 5, width: 10, height: 10))
            }
            ctx.setFillColor(rgb(0.95, 0.42, 0.55))
            ctx.fillEllipse(in: CGRect(x: -3.5, y: 27, width: 7, height: 7))
            ctx.restoreGState()
        } else {
            ctx.setStrokeColor(rgb(0.13, 0.13, 0.14))
            ctx.setLineWidth(1.5)
            for i in 0..<40 {
                let na = a + CGFloat(i) / 40 * 2 * .pi       // the grip turns with the knob
                ctx.move(to: c + dir(na) * 37.5)
                ctx.addLine(to: c + dir(na) * 41.5)
            }
            ctx.strokePath()
            let face: CGFloat = 34
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: c.x - face, y: c.y - face, width: face * 2, height: face * 2))
            ctx.clip()
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                     colors: [rgb(0.46, 0.45, 0.48), rgb(0.22, 0.21, 0.23)] as CFArray,
                                     locations: [0, 1]) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: c.x, y: c.y + face), end: CGPoint(x: c.x, y: c.y - face), options: [])
            }
            ctx.restoreGState()
            ctx.setStrokeColor(rgb(1.0, 0.62, 0.30))
            ctx.setLineWidth(4)
            ctx.setLineCap(.round)
            ctx.move(to: c + dir(a) * 10)
            ctx.addLine(to: c + dir(a) * 38)
            ctx.strokePath()
        }
    }

    // MARK: label and close button

    private func drawLabel(_ style: TimerStyle) {
        let b = FocusTimerPanel.boxRect
        switch style {
        case .bomb:
            break
        case .cute:
            var font = NSFont.systemFont(ofSize: 11, weight: .bold)
            if let rounded = font.fontDescriptor.withDesign(.rounded) {
                font = NSFont(descriptor: rounded, size: 11) ?? font
            }
            let attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor(srgbRed: 0.62, green: 0.40, blue: 0.36, alpha: 1),
            ]
            let s = NSAttributedString(string: "focus", attributes: attrs)
            let sz = s.size()
            s.draw(at: CGPoint(x: b.midX - sz.width / 2, y: b.minY + 135))
        }
    }

    private func drawClose(_ ctx: CGContext, _ style: TimerStyle) {
        let cr = closeRect
        ctx.setStrokeColor(style == .bomb ? rgb(1, 1, 1, 0.7) : rgb(0.55, 0.35, 0.3, 0.6))
        ctx.setLineWidth(1.6)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: cr.minX + 5, y: cr.minY + 5)); ctx.addLine(to: CGPoint(x: cr.maxX - 5, y: cr.maxY - 5))
        ctx.move(to: CGPoint(x: cr.minX + 5, y: cr.maxY - 5)); ctx.addLine(to: CGPoint(x: cr.maxX - 5, y: cr.minY + 5))
        ctx.strokePath()
    }
}
