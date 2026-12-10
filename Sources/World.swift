import AppKit

// MARK: small helpers

extension CGPoint {
    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: CGPoint, k: CGFloat) -> CGPoint { CGPoint(x: a.x * k, y: a.y * k) }
    func dist(_ o: CGPoint) -> CGFloat { hypot(x - o.x, y - o.y) }
    var length: CGFloat { hypot(x, y) }
}

func rnd(_ a: Double, _ b: Double) -> Double { a < b ? Double.random(in: a...b) : a }
func rndf(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a < b ? CGFloat.random(in: a...b) : a }
func chance(_ p: Double) -> Bool { Double.random(in: 0..<1) < p }

func pick<T>(_ options: [(T, Double)]) -> T {
    let total = options.reduce(0) { $0 + max(0, $1.1) }
    var r = Double.random(in: 0..<max(total, 0.0001))
    for (v, w) in options {
        r -= max(0, w)
        if r < 0 { return v }
    }
    return options[options.count - 1].0
}

// MARK: world objects

enum Mode: String, CaseIterable {
    case enter = "is arriving"
    case idle = "is standing around"
    case wander = "is going for a walk"
    case sniff = "is sniffing something"
    case sit = "is sitting nicely"
    case nap = "is napping"
    case zoomies = "has the zoomies"
    case dig = "is digging"
    case bark = "is barking at nothing"
    case beg = "is begging"
    case come = "is coming over"
    case giftGo = "is fetching you something"
    case giftBring = "is bringing you a present"
    case stealChase = "is after your cursor"
    case stealDrag = "has your cursor"
    case stealBury = "is burying your cursor"
    case ballChase = "is chasing the ball"
    case ballReturn = "is bringing the ball back"
    case treatGo = "smells a treat"
    case eat = "is eating"
    case bellyUp = "is getting belly rubs"
    case held = "is being held"
    case shake = "is shaking it off"
}

struct Particle {
    enum Kind { case dirt, heart, zed, dust, crumb, sniff, sparkle }
    var kind: Kind
    var pos: CGPoint
    var vel: CGPoint
    var life: Double
    var maxLife: Double
    var size: CGFloat
    var color: CGColor
    var floor: CGFloat = -.greatestFiniteMagnitude
}

struct Decal {
    enum Kind { case paw, hole }
    var kind: Kind
    var pos: CGPoint
    var facing: CGFloat
    var life: Double
    var maxLife: Double
    var scale: CGFloat
}

struct Bubble {
    var text: String
    var life: Double
}

final class Ball {
    var pos: CGPoint
    var vel = CGPoint.zero
    var inMouth = false
    var grabbed = false
    var waiting = false          // resting, waiting for the owner to throw it
    var samples: [(CGPoint, Double)] = []
    init(_ p: CGPoint) { pos = p }
}

struct Treat {
    var pos: CGPoint
    var landY: CGFloat
    var vy: CGFloat = 0
    var landed = false
}

final class DogState {
    var pos = CGPoint.zero
    var vel = CGPoint.zero
    var facing: CGFloat = 1
    var length: CGFloat = 34
    var lengthVel: CGFloat = 0
    var phase: CGFloat = 0
    var stepIndex = 0
    var wag: CGFloat = 0
    var wagAmount: CGFloat = 0.2
    var wagSpeed: CGFloat = 7
    var ear: CGFloat = 0
    var mode: Mode = .enter
    var t: Double = 0
    var dur: Double = 0
    var step = 0
    var speed: CGFloat = 80
    var target = CGPoint.zero
    var waypoints: [CGPoint] = []
    var backwards = false
    var panting: Double = 0
    var blink: Double = 3
    var hover: Double = 0
    var heartTimer: Double = 0
    var item: MouthItem = .none
    var gift: GiftPanel?
    var giftSide: CGFloat = 1
    var lastMode: Mode = .idle
}

enum Interaction {
    case none, ball, press(CGPoint), held
    var isNone: Bool { if case .none = self { return true } else { return false } }
}

// MARK: overlay window

final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class OverlayView: NSView {
    weak var world: World?
    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(dirtyRect)
        world?.draw(ctx)
    }

    override func mouseDown(with e: NSEvent) { world?.mouseDown(convert(e.locationInWindow, from: nil)) }
    override func mouseDragged(with e: NSEvent) { world?.mouseDragged(convert(e.locationInWindow, from: nil)) }
    override func mouseUp(with e: NSEvent) { world?.mouseUp(convert(e.locationInWindow, from: nil)) }
}

// MARK: the world

final class World {
    let cfg = Settings.shared
    let panel: OverlayPanel
    let view: OverlayView
    var screenFrame = CGRect.zero
    var area = CGRect.zero             // where the dog may roam, in view coordinates
    var timer: Timer?
    var lastTick = CACurrentMediaTime()
    var clock: Double = 0
    let dog = DogState()
    var particles: [Particle] = []
    var decals: [Decal] = []
    var ball: Ball?
    var treats: [Treat] = []
    var gifts: [GiftPanel] = []
    var bubble: Bubble?
    var mouse = CGPoint.zero
    var interaction = Interaction.none
    var prevRects: [CGRect] = []
    var extraDirty: [CGRect] = []
    var decalClock: Double = 0
    var nextGiftAt: Double = 0
    var nextStealAt: Double = 0
    var welcomePending: Bool
    var frameCount = 0

    var s: CGFloat { cfg.size.scale }

    init() {
        welcomePending = !Settings.shared.hasLaunched
        let frame = NSScreen.screens.first?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        panel = OverlayPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        view = OverlayView(frame: CGRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        panel.contentView = view
        view.world = self
        layoutScreen()

        scheduleGift(first: true)
        scheduleSteal(first: true)
        dog.pos = CGPoint(x: -60 * s, y: area.minY + area.height * rndf(0.12, 0.45))
        dog.facing = 1
        setMode(.enter)
    }

    func start() {
        panel.orderFrontRegardless()
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func layoutScreen() {
        guard let screen = NSScreen.screens.first else { return }
        screenFrame = screen.frame
        panel.setFrame(screenFrame, display: false)
        view.frame = CGRect(origin: .zero, size: screenFrame.size)
        let v = screen.visibleFrame
        area = CGRect(x: v.minX - screenFrame.minX, y: v.minY - screenFrame.minY, width: v.width, height: v.height)
        view.needsDisplay = true
    }

    // MARK: coordinates

    func toGlobal(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + screenFrame.minX, y: p.y + screenFrame.minY) }

    var mouthOffset: CGPoint { CGPoint(x: dog.facing * 38 * s, y: 27 * s) }
    var mouth: CGPoint { dog.pos + mouthOffset }

    func randomSpot() -> CGPoint {
        CGPoint(x: rndf(area.minX + 75 * s, area.maxX - 55 * s),
                y: rndf(area.minY + 6, area.maxY - 75 * s))
    }

    func clampSpot(_ p: CGPoint) -> CGPoint {
        CGPoint(x: min(max(p.x, area.minX + 75 * s), max(area.minX + 75 * s, area.maxX - 55 * s)),
                y: min(max(p.y, area.minY + 6), max(area.minY + 6, area.maxY - 75 * s)))
    }

    /// Where the dog should stand so it ends up beside the cursor, facing it.
    func spotBesideMouse(_ gap: CGFloat) -> CGPoint {
        let side: CGFloat = dog.pos.x < mouse.x ? -1 : 1
        return clampSpot(CGPoint(x: mouse.x + side * gap * s, y: mouse.y - 30 * s))
    }

    func faceMouse() {
        if abs(mouse.x - dog.pos.x) > 10 { dog.facing = mouse.x > dog.pos.x ? 1 : -1 }
    }

    func warpCursor(to p: CGPoint) {
        let g = toGlobal(p)
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screenFrame.height
        CGWarpMouseCursorPosition(CGPoint(x: g.x, y: primaryHeight - g.y))
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    // MARK: main loop

    func tick() {
        let now = CACurrentMediaTime()
        let dt = min(0.05, now - lastTick)
        lastTick = now
        clock += dt
        let m = NSEvent.mouseLocation
        mouse = CGPoint(x: m.x - screenFrame.minX, y: m.y - screenFrame.minY)

        updateDog(dt)
        updateBody(dt)
        updateBall(dt)
        updateTreats(dt)
        updateParticles(dt)
        updateDecals(dt)
        if var b = bubble {
            b.life -= dt
            bubble = b.life > 0 ? b : nil
        }
        updateMouseCapture(dt)
        if debug { debugPoll() }
        frameCount += 1
        let calm = [.nap, .sit, .idle].contains(dog.mode) && dog.vel.length < 5 && particles.isEmpty
            && treats.isEmpty && (ball?.vel.length ?? 0) < 1 && bubble == nil && interaction.isNone && dog.hover == 0
        if !calm || frameCount % 3 == 0 || !extraDirty.isEmpty { invalidate() }
    }

    // MARK: modes

    func setMode(_ m: Mode, dur: Double = 0) {
        if dog.mode != m { dog.lastMode = dog.mode }
        dog.mode = m
        dog.t = 0
        dog.dur = dur
        dog.step = 0
        dog.backwards = false
        switch m {
        case .enter:
            dog.target = CGPoint(x: area.minX + area.width * rndf(0.18, 0.35), y: dog.pos.y)
        case .wander:
            dog.target = chance(0.25) ? spotBesideMouse(rndf(60, 160)) : randomSpot()
            dog.speed = chance(0.2) ? rndf(120, 150) : rndf(55, 85)
        case .sniff:
            dog.target = clampSpot(dog.pos + CGPoint(x: dog.facing * rndf(20, 50) * s, y: rndf(-10, 10)))
        case .zoomies:
            dog.waypoints = (0..<Int.random(in: 4...7)).map { _ in randomSpot() }
            Sounds.shared.play("yip", volume: 0.2)
        case .bark:
            say(["Woof!", "Bork!", "Arf!", "Boof!", "Yap!", "Wuf!"].randomElement()!)
            Sounds.shared.play(chance(0.5) ? "bark" : "woofwoof")
        case .bellyUp:
            Sounds.shared.play("yip", volume: 0.2)
            dog.panting = dur
        case .giftGo:
            dog.giftSide = mouse.x < area.midX ? 1 : -1   // fetch from the far side, bring it toward you
            if chance(0.3) { dog.giftSide = -dog.giftSide }
            let x = dog.giftSide > 0 ? screenFrame.width + 40 * s : -40 * s
            dog.target = CGPoint(x: x, y: rndf(area.minY + area.height * 0.25, area.maxY - 220))
        case .stealChase:
            Sounds.shared.play("yip", volume: 0.2)
        case .eat:
            Sounds.shared.play("crunch", volume: 0.35)
        default:
            break
        }
    }

    func next() {
        if canMischief() {
            if cfg.stealCursor && cfg.mischief != .angel && clock >= nextStealAt {
                scheduleSteal()
                setMode(.stealChase)
                return
            }
            if cfg.gifts && clock >= nextGiftAt {
                scheduleGift()
                if gifts.count < cfg.mischief.maxGifts {
                    setMode(.giftGo)
                    return
                }
            }
        }
        let hour = Calendar.current.component(.hour, from: Date())
        let night = hour >= 23 || hour < 6
        let mealtime = hour == 12 || hour == 18
        let tired = dog.lastMode == .zoomies
        let options: [(Mode, Double)] = [
            (.wander, 34), (.sniff, 12), (.sit, 10), (.idle, 6),
            (.nap, night ? 40 : (tired ? 14 : 5)), (.zoomies, night ? 1 : 5),
            (.dig, 6), (.beg, mealtime ? 14 : 2), (.bark, 3), (.come, 6),
        ]
        var m = pick(options)
        if m == dog.lastMode && (m == .zoomies || m == .dig || m == .bark) { m = .wander }
        switch m {
        case .idle: setMode(.idle, dur: rnd(1.5, 4))
        case .sniff: setMode(.sniff, dur: rnd(2, 4.5))
        case .sit: setMode(.sit, dur: rnd(3, 8))
        case .nap: setMode(.nap, dur: night ? rnd(90, 300) : rnd(25, 70))
        case .dig: setMode(.dig, dur: rnd(2.5, 4))
        case .bark: setMode(.bark, dur: 1)
        default: setMode(m)
        }
    }

    func canMischief() -> Bool { interaction.isNone && ball == nil && treats.isEmpty && clock > 20 }

    func boldness() -> Double { min(1, clock / 1500) }

    func scheduleGift(first: Bool = false) {
        let r: (Double, Double)
        switch cfg.mischief {
        case .angel: r = (300, 600)
        case .cheeky: r = (120, 260)
        case .gremlin: r = (40, 100)
        }
        nextGiftAt = clock + rnd(r.0, r.1) * (1 - 0.35 * boldness()) + (first ? 40 : 0)
    }

    func scheduleSteal(first: Bool = false) {
        let r: (Double, Double)
        switch cfg.mischief {
        case .angel: nextStealAt = .infinity; return
        case .cheeky: r = (200, 420)
        case .gremlin: r = (60, 150)
        }
        nextStealAt = clock + rnd(r.0, r.1) * (1 - 0.4 * boldness()) + (first ? 100 : 0)
    }

    func mischiefChanged() {
        scheduleGift()
        scheduleSteal()
    }

    func say(_ text: String, _ life: Double = 1.6) { bubble = Bubble(text: text, life: life) }

    // MARK: movement

    @discardableResult
    func move(to t: CGPoint, speed: CGFloat, dt: Double, backwards: Bool = false, arrive: CGFloat = 6) -> Bool {
        let d = t - dog.pos
        let dist = d.length
        dog.backwards = backwards
        if dist < arrive {
            brake(dt)
            return true
        }
        let sp = min(speed, dist * 4 + 25)
        let want = d * (sp / dist)
        let k = CGFloat(min(1, dt * 6))
        dog.vel = dog.vel + (want - dog.vel) * k
        dog.pos = dog.pos + dog.vel * CGFloat(dt)
        if abs(dog.vel.x) > 18 {
            let dir: CGFloat = dog.vel.x > 0 ? 1 : -1
            dog.facing = backwards ? -dir : dir
        }
        return false
    }

    func brake(_ dt: Double) {
        dog.vel = dog.vel * CGFloat(max(0, 1 - dt * 10))
        dog.pos = dog.pos + dog.vel * CGFloat(dt)
    }

    func releaseCarried() {
        if dog.item == .ball, let b = ball {
            b.inMouth = false
            b.pos = mouth
            b.vel = .zero
            b.waiting = true
        }
        dog.item = .none
        if let g = dog.gift { keepOnScreen(g) }
        dog.gift = nil
    }

    func keepOnScreen(_ g: GiftPanel) {
        guard let v = NSScreen.screens.first?.visibleFrame else { return }
        var f = g.frame
        f.origin.x = min(max(f.minX, v.minX - 10), v.maxX - f.width + 10)
        f.origin.y = min(max(f.minY, v.minY - 10), v.maxY - f.height + 10)
        if f.origin != g.frame.origin { g.setFrame(f, display: true, animate: true) }
    }

    // MARK: behaviour

    func updateDog(_ dt: Double) {
        let d = dog
        d.t += dt
        if d.panting > 0 { d.panting -= dt }
        d.blink -= dt
        if d.blink < -0.13 { d.blink = rnd(2, 5.5) }

        // food and toys beat everything except being held
        if d.mode != .held && d.mode != .eat && d.mode != .enter {
            if treats.contains(where: { $0.landed }) && d.mode != .treatGo {
                releaseCarried()
                setMode(.treatGo)
            } else if let b = ball, !b.grabbed, !b.inMouth, !b.waiting,
                      ![.ballChase, .ballReturn, .treatGo, .bellyUp].contains(d.mode) {
                releaseCarried()
                setMode(.ballChase)
            }
        }

        switch d.mode {
        case .enter:
            if move(to: d.target, speed: 110, dt: dt) {
                say(welcomePending ? "hi!!" : "hi!")
                Sounds.shared.play("woofwoof", volume: 0.25)
                if welcomePending {
                    setMode(.giftGo)
                } else {
                    setMode(.sit, dur: 2.5)
                }
            }

        case .idle:
            brake(dt)
            if mouse.dist(d.pos) < 320 { faceMouse() }
            if d.t > d.dur { next() }

        case .wander:
            if move(to: d.target, speed: d.speed, dt: dt) || d.t > 15 { next() }

        case .sniff:
            move(to: d.target, speed: 14, dt: dt, arrive: 2)
            if chance(dt * 6) {
                let nose = d.pos + CGPoint(x: d.facing * 40 * s, y: 18 * s)
                emit(.sniff, at: nose, vel: CGPoint(x: d.facing * rndf(5, 25), y: rndf(5, 20)), life: 0.6, size: 1.5 * s, color: rgb(0.5, 0.5, 0.55, 0.6))
            }
            if d.t > d.dur { next() }

        case .sit:
            brake(dt)
            if d.t > d.dur { next() }

        case .nap:
            brake(dt)
            if d.t.truncatingRemainder(dividingBy: 1.5) < dt {
                emit(.zed, at: d.pos + CGPoint(x: d.facing * 26 * s, y: 30 * s), vel: CGPoint(x: d.facing * 10, y: 22), life: 2.2, size: 11 * s, color: rgb(0.35, 0.4, 0.7))
            }
            if d.t > d.dur { setMode(.shake, dur: 0.8) }

        case .zoomies:
            if d.step >= d.waypoints.count {
                d.panting = 5
                setMode(.sit, dur: 3)
            } else if move(to: d.waypoints[d.step], speed: 440, dt: dt, arrive: 30) {
                d.step += 1
            }
            if chance(dt * 8) {
                emit(.dust, at: d.pos - CGPoint(x: d.facing * d.length * s, y: 0), vel: CGPoint(x: -d.vel.x * 0.1, y: 10), life: 0.5, size: 4 * s, color: rgb(0.6, 0.55, 0.5, 0.3))
            }

        case .dig:
            brake(dt)
            digDirt(dt)
            if d.t > d.dur {
                addHole(at: d.pos + CGPoint(x: d.facing * 12 * s, y: 0))
                next()
            }

        case .bark:
            brake(dt)
            faceMouse()
            if d.dur > 0, d.t > d.dur { next() }

        case .beg:
            if d.step == 0 {
                if move(to: spotBesideMouse(70), speed: 150, dt: dt, arrive: 12) || d.t > 8 {
                    d.step = 1
                    d.t = 0
                    say(["snack?", "treat? 🥺", "i'm so hungry", "one bite?"].randomElement()!, 2.5)
                    Sounds.shared.play("whine", volume: 0.2)
                }
            } else {
                brake(dt)
                faceMouse()
                if d.t > 5 { next() }
            }

        case .come:
            if move(to: spotBesideMouse(75), speed: 170, dt: dt, arrive: 14) || d.t > 8 {
                faceMouse()
                setMode(.sit, dur: rnd(2.5, 4))
            }

        case .giftGo:
            if move(to: d.target, speed: 260, dt: dt, arrive: 12) || d.t > 12 {
                startCarryingGift()
            }

        case .giftBring:
            let arrived = move(to: d.target, speed: 80, dt: dt, backwards: true, arrive: 8)
            d.pos.y += sin(CGFloat(d.t) * 18) * 0.3    // tugging
            if d.gift != nil { attachGift() }
            if arrived || d.t > 22 || d.gift == nil {
                if let g = d.gift { keepOnScreen(g) }
                d.gift = nil
                say(["for you!", "a present!", "here!", "look!"].randomElement()!)
                Sounds.shared.play("bark", volume: 0.25)
                setMode(.sit, dur: 2.5)
            }

        case .stealChase:
            if NSEvent.pressedMouseButtons != 0 || d.t > 9 {
                say("hmph")
                setMode(.idle, dur: 1.5)
                break
            }
            move(to: mouse - mouthOffset, speed: 330, dt: dt, arrive: 2)
            if mouth.dist(mouse) < 18 * s {
                Sounds.shared.play("bark", volume: 0.3)
                say("mine!")
                setMode(.stealDrag)
                var t = randomSpot()
                if t.dist(d.pos) < 250 { t = clampSpot(CGPoint(x: area.midX * 2 - d.pos.x, y: t.y)) }
                d.target = t
            }

        case .stealDrag:
            if NSEvent.pressedMouseButtons != 0 { setMode(.idle, dur: 1); break }
            let arrived = move(to: d.target, speed: 240, dt: dt)
            warpCursor(to: mouth)
            if arrived || d.t > 3.2 { setMode(.stealBury, dur: 1.9) }

        case .stealBury:
            if NSEvent.pressedMouseButtons != 0 { setMode(.idle, dur: 1); break }
            brake(dt)
            digDirt(dt)
            warpCursor(to: d.pos + CGPoint(x: d.facing * 14 * s, y: 3 * s))
            if d.t > d.dur {
                addHole(at: d.pos + CGPoint(x: d.facing * 14 * s, y: 0))
                say(["buried it", "it's safe now", "you can have it back"].randomElement()!)
                setMode(.sit, dur: 2)
            }

        case .ballChase:
            guard let b = ball else { next(); break }
            if b.grabbed || b.waiting {
                faceMouse()
                setMode(.sit, dur: 3)
                break
            }
            move(to: b.pos - mouthOffset, speed: 390, dt: dt, arrive: 3)
            if mouth.dist(b.pos) < 16 * s {
                b.inMouth = true
                b.vel = .zero
                d.item = .ball
                Sounds.shared.play("squeak", volume: 0.25)
                setMode(.ballReturn)
            }

        case .ballReturn:
            guard let b = ball else { d.item = .none; next(); break }
            b.pos = mouth
            if move(to: spotBesideMouse(55), speed: 230, dt: dt, arrive: 14) || d.t > 10 {
                faceMouse()
                b.inMouth = false
                b.pos = mouth + CGPoint(x: d.facing * 6 * s, y: -18 * s)
                b.waiting = true
                d.item = .none
                say(["again!", "throw it!", "again again!"].randomElement()!)
                setMode(.sit, dur: 4)
            }

        case .treatGo:
            guard let i = treats.firstIndex(where: { $0.landed }) else { next(); break }
            let tp = treats[i].pos
            move(to: tp - CGPoint(x: d.facing * 34 * s, y: 6 * s), speed: 300, dt: dt, arrive: 4)
            if mouth.dist(tp + CGPoint(x: 0, y: 20 * s)) < 26 * s {
                treats.remove(at: i)
                extraDirty.append(CGRect(x: tp.x - 20, y: tp.y - 20, width: 40, height: 40))
                setMode(.eat, dur: 1.6)
            }

        case .eat:
            brake(dt)
            if chance(dt * 10) {
                emit(.crumb, at: mouth - CGPoint(x: 0, y: 6 * s), vel: CGPoint(x: rndf(-50, 50), y: rndf(20, 90)), life: 0.7, size: 2 * s, color: rgb(0.8, 0.6, 0.38), floor: d.pos.y)
            }
            if d.t > 0.7 && d.step == 0 { d.step = 1; Sounds.shared.play("crunch", volume: 0.3) }
            if d.t > d.dur {
                hearts(3)
                if chance(0.6) { say(["yum!", "more?", "thank you!!"].randomElement()!) }
                d.panting = 2
                setMode(.sit, dur: 2)
            }

        case .bellyUp:
            brake(dt)
            d.heartTimer -= dt
            if d.heartTimer <= 0 {
                hearts(1)
                d.heartTimer = 0.35
            }
            if d.t > d.dur { setMode(.shake, dur: 0.8) }

        case .held:
            d.vel = .zero
            d.pos = mouse - CGPoint(x: d.facing * 8 * s, y: 40 * s)

        case .shake:
            brake(dt)
            if d.t < dt * 1.5 {
                for _ in 0..<6 {
                    emit(.dust, at: d.pos + CGPoint(x: rndf(-d.length, 20) * s * d.facing, y: rndf(10, 30) * s), vel: CGPoint(x: rndf(-60, 60), y: rndf(-10, 40)), life: 0.5, size: 3 * s, color: rgb(0.6, 0.55, 0.5, 0.35))
                }
            }
            if d.t > d.dur { next() }
        }
    }

    func digDirt(_ dt: Double) {
        let d = dog
        if chance(min(1, dt * 40)) {
            let paws = d.pos + CGPoint(x: d.facing * 6 * s, y: 3 * s)
            let browns = [rgb(0.45, 0.30, 0.16), rgb(0.36, 0.24, 0.13), rgb(0.55, 0.40, 0.24)]
            emit(.dirt, at: paws, vel: CGPoint(x: -d.facing * rndf(80, 260), y: rndf(110, 300)), life: rnd(0.6, 1.0), size: rndf(2, 4) * s, color: browns.randomElement()!, floor: d.pos.y - rndf(0, 8))
        }
    }

    func hearts(_ n: Int) {
        for _ in 0..<n {
            let head = dog.pos + CGPoint(x: dog.facing * 18 * s, y: 40 * s)
            emit(.heart, at: head + CGPoint(x: rndf(-12, 12), y: rndf(0, 8)), vel: CGPoint(x: rndf(-12, 12), y: rndf(30, 50)), life: 1.4, size: rndf(5, 7) * s, color: rgb(0.96, 0.36, 0.52))
        }
    }

    // MARK: gifts

    func startCarryingGift() {
        let content = welcomePending ? GiftBox.welcome(name: cfg.name) : GiftBox.pick()
        if welcomePending {
            welcomePending = false
            cfg.hasLaunched = true
        }
        // the dog is facing the edge it ran to; the gift sits beyond its mouth
        dog.facing = dog.giftSide
        let g = GiftPanel(content: content, name: cfg.name, biteLeft: dog.facing > 0)
        g.onClose = { [weak self] panel in
            guard let self = self else { return }
            self.gifts.removeAll { $0 === panel }
            if self.dog.gift === panel { self.dog.gift = nil }
        }
        gifts.append(g)
        dog.gift = g
        attachGift()
        g.show()
        setMode(.giftBring)
        let w = g.frame.width
        let lo = dog.giftSide > 0 ? area.maxX - area.width * 0.55 : area.minX + w + 60
        let hi = dog.giftSide > 0 ? area.maxX - w - 60 : area.minX + area.width * 0.55
        var t = clampSpot(CGPoint(x: rndf(min(lo, hi), max(lo, hi)), y: dog.pos.y + rndf(-80, 80)))
        t.y = min(max(t.y, area.minY + g.frame.height), area.maxY - 60 * s)
        dog.target = t
    }

    func attachGift() {
        guard let g = dog.gift else { return }
        let m = toGlobal(mouth)
        let size = g.frame.size
        let x = dog.facing > 0 ? m.x - 16 : m.x - size.width + 16
        g.setFrameOrigin(CGPoint(x: x, y: m.y - size.height + 24))
    }

    func cleanUpGifts() {
        dog.gift = nil
        for g in gifts { g.dismiss() }
        gifts.removeAll()
    }

    // MARK: owner actions

    func giveTreat() {
        let x = min(max(mouse.x, area.minX + 40), area.maxX - 40)
        let landY = rndf(area.minY + 20, area.minY + area.height * 0.6)
        treats.append(Treat(pos: CGPoint(x: x, y: area.maxY - 10), landY: landY))
    }

    func toggleBall() {
        if ball != nil {
            if dog.item == .ball { dog.item = .none }
            if [.ballChase, .ballReturn].contains(dog.mode) { setMode(.idle, dur: 1) }
            ball = nil
            extraDirty.append(view.bounds)
        } else {
            let x = min(max(mouse.x, area.minX + 40), area.maxX - 40)
            let b = Ball(CGPoint(x: x, y: area.maxY - 20))
            b.vel = CGPoint(x: rndf(-250, 250), y: -rndf(500, 800))
            ball = b
        }
    }

    // MARK: debug hook (only with BEANS_DEBUG=1): commands from /tmp/beans-cmd

    let debug = ProcessInfo.processInfo.environment["BEANS_DEBUG"] == "1"
    var debugClock: Double = 0

    func debugPoll() {
        guard clock - debugClock > 0.3 else { return }
        debugClock = clock
        let path = "/tmp/beans-cmd"
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return }
        try? FileManager.default.removeItem(atPath: path)
        for line in text.split(separator: "\n") {
            let w = line.split(separator: " ").map(String.init)
            guard let cmd = w.first else { continue }
            let num = { (i: Int) -> CGFloat in i < w.count ? CGFloat(Double(w[i]) ?? 0) : 0 }
            switch cmd {
            case "treat": giveTreat()
            case "ball": toggleBall()
            case "throw": if let b = ball { b.inMouth = false; dog.item = .none; b.pos = CGPoint(x: num(1), y: num(2)); b.vel = CGPoint(x: num(3), y: num(4)); b.waiting = false }
            case "gift": setMode(.giftGo)
            case "steal": setMode(.stealChase)
            case "pos": dog.pos = CGPoint(x: num(1), y: num(2))
            case "coat": if w.count > 1, let c = Coat(rawValue: w[1]) { cfg.coat = c }
            case "outfit": if w.count > 1, let o = Outfit(rawValue: w[1]) { cfg.outfit = o }
            case "size": if w.count > 1, let z = DogSize(rawValue: w[1]) { cfg.size = z }
            case "say": say(w.dropFirst().joined(separator: " "))
            case "freeze": setMode(.sit, dur: 1e9)
            default:
                if let m = Mode.allCases.first(where: { "\($0)" == cmd }) { setMode(m, dur: w.count > 1 ? Double(w[1]) ?? 4 : 4) }
            }
        }
    }

    func callDog() {
        releaseCarried()
        Sounds.shared.play("bark", volume: 0.2)
        setMode(.come)
    }

    func startZoomies() { releaseCarried(); setMode(.zoomies) }
    func startNap() { releaseCarried(); setMode(.nap, dur: 120) }

    // MARK: physics for body, ball, treats, particles

    func updateBody(_ dt: Double) {
        let d = dog
        let speedLocal = d.vel.length / s
        var targetLen: CGFloat = 34 + min(52, speedLocal * 0.16)
        if d.mode == .held { targetLen = 74 }
        if d.mode == .nap { targetLen = 32 }
        let acc = (targetLen - d.length) * 70 - d.lengthVel * 9
        d.lengthVel += acc * CGFloat(dt)
        d.length = max(24, d.length + d.lengthVel * CGFloat(dt))

        let rate = min(30, speedLocal * 0.28)
        d.phase += rate * CGFloat(dt) * (d.backwards ? -1 : 1)

        // paw prints, one per step
        let idx = Int(floor(d.phase / .pi))
        if idx != d.stepIndex {
            d.stepIndex = idx
            if cfg.pawPrints && speedLocal > 15 && d.mode != .held && d.mode != .zoomies {
                let front = idx % 2 == 0
                let x = front ? d.pos.x + d.facing * 2 * s : d.pos.x - d.facing * d.length * s
                let y = d.pos.y + (front ? -1.5 : 1.5) * s
                decals.append(Decal(kind: .paw, pos: CGPoint(x: x, y: y), facing: d.facing, life: 9, maxLife: 9, scale: s * 0.55))
                if decals.count > 260 { decals.removeFirst(decals.count - 260) }
            }
        }

        var wagAmt: CGFloat = 0.22, wagSpd: CGFloat = 7
        switch d.mode {
        case .nap: wagAmt = 0.03; wagSpd = 2
        case .bellyUp, .eat, .ballReturn, .come, .beg, .zoomies, .enter, .giftBring, .ballChase:
            wagAmt = 0.5; wagSpd = 20
        case .sit: wagAmt = 0.35; wagSpd = 12
        case .held: wagAmt = 0.4; wagSpd = 16
        default: break
        }
        if d.hover > 0.8 { wagAmt = 0.55; wagSpd = 24 }
        d.wagAmount += (wagAmt - d.wagAmount) * CGFloat(min(1, dt * 4))
        d.wagSpeed += (wagSpd - d.wagSpeed) * CGFloat(min(1, dt * 4))
        d.wag += d.wagSpeed * CGFloat(dt)

        var earTarget: CGFloat = -min(0.9, speedLocal * 0.004)
        if speedLocal > 30 { earTarget += sin(d.phase) * 0.1 }
        if d.mode == .held { earTarget = -0.4 + sin(CGFloat(clock) * 3) * 0.2 }
        if d.mode == .shake { earTarget = sin(CGFloat(d.t) * 40) * 0.8 }
        d.ear += (earTarget - d.ear) * CGFloat(min(1, dt * 10))
    }

    func updateBall(_ dt: Double) {
        guard let b = ball else { return }
        let r = 7 * s
        if b.grabbed {
            b.pos = mouse
            b.samples.append((mouse, clock))
            b.samples.removeAll { clock - $0.1 > 0.12 }
        } else if !b.inMouth {
            b.pos = b.pos + b.vel * CGFloat(dt)
            b.vel = b.vel * CGFloat(pow(0.3, dt))
            if b.pos.x < area.minX + r { b.pos.x = area.minX + r; b.vel.x = abs(b.vel.x) * 0.7 }
            if b.pos.x > area.maxX - r { b.pos.x = area.maxX - r; b.vel.x = -abs(b.vel.x) * 0.7 }
            if b.pos.y < area.minY + r { b.pos.y = area.minY + r; b.vel.y = abs(b.vel.y) * 0.7 }
            if b.pos.y > area.maxY - r { b.pos.y = area.maxY - r; b.vel.y = -abs(b.vel.y) * 0.7 }
            if b.vel.length < 6 { b.vel = .zero }
        }
    }

    func updateTreats(_ dt: Double) {
        for i in treats.indices where !treats[i].landed {
            treats[i].vy -= 1400 * CGFloat(dt)
            treats[i].pos.y += treats[i].vy * CGFloat(dt)
            if treats[i].pos.y <= treats[i].landY {
                treats[i].pos.y = treats[i].landY
                treats[i].landed = true
                for _ in 0..<5 {
                    emit(.sparkle, at: treats[i].pos + CGPoint(x: rndf(-12, 12), y: rndf(0, 14)), vel: CGPoint(x: 0, y: 20), life: 0.7, size: 4 * s, color: rgb(1, 0.85, 0.3))
                }
            }
        }
    }

    func emit(_ kind: Particle.Kind, at p: CGPoint, vel: CGPoint, life: Double, size: CGFloat, color: CGColor, floor: CGFloat = -.greatestFiniteMagnitude) {
        particles.append(Particle(kind: kind, pos: p, vel: vel, life: life, maxLife: life, size: size, color: color, floor: floor))
        if particles.count > 400 { particles.removeFirst(particles.count - 400) }
    }

    func updateParticles(_ dt: Double) {
        let fdt = CGFloat(dt)
        for i in particles.indices {
            particles[i].life -= dt
            switch particles[i].kind {
            case .dirt, .crumb:
                particles[i].vel.y -= 900 * fdt
            case .heart:
                particles[i].vel.x += sin(CGFloat(particles[i].life) * 6) * 20 * fdt
            default:
                break
            }
            particles[i].pos = particles[i].pos + particles[i].vel * fdt
            if particles[i].pos.y < particles[i].floor {
                particles[i].pos.y = particles[i].floor
                particles[i].vel = .zero
            }
        }
        particles.removeAll { $0.life <= 0 }
    }

    func addHole(at p: CGPoint) {
        decals.append(Decal(kind: .hole, pos: p, facing: dog.facing, life: 30, maxLife: 30, scale: s))
    }

    func decalRect(_ d: Decal) -> CGRect {
        let r: CGFloat = d.kind == .hole ? 30 * d.scale : 10 * d.scale
        return CGRect(x: d.pos.x - r, y: d.pos.y - r, width: r * 2, height: r * 2)
    }

    func updateDecals(_ dt: Double) {
        var kept: [Decal] = []
        for var d in decals {
            d.life -= dt
            if d.life > 0 { kept.append(d) } else { extraDirty.append(decalRect(d)) }
        }
        let added = kept.count > decals.count
        decals = kept
        decalClock += dt
        if decalClock > 0.25 || added {
            decalClock = 0
            for d in decals { extraDirty.append(decalRect(d)) }
        }
    }

    // MARK: mouse

    func dogHitRect() -> CGRect {
        let tall: CGFloat = dog.mode == .sit || dog.mode == .beg ? 72 : 46
        let x1 = dog.pos.x - dog.facing * (dog.length + 14) * s
        let x2 = dog.pos.x + dog.facing * 42 * s
        return CGRect(x: min(x1, x2), y: dog.pos.y, width: abs(x2 - x1), height: tall * s)
    }

    func ballHit(_ p: CGPoint) -> Bool {
        guard let b = ball, !b.inMouth else { return false }
        return b.pos.dist(p) < 7 * s + 8
    }

    func updateMouseCapture(_ dt: Double) {
        let overDog = dog.mode != .held && dogHitRect().contains(mouse)
        let capture = !interaction.isNone || dog.mode == .held || overDog || ballHit(mouse)
        if panel.ignoresMouseEvents == capture { panel.ignoresMouseEvents = !capture }

        let petting = overDog && interaction.isNone && ![.stealChase, .stealDrag, .stealBury].contains(dog.mode)
        dog.hover = petting ? dog.hover + dt : 0
        if dog.hover > 0.9 {
            dog.heartTimer -= dt
            if dog.heartTimer <= 0 {
                hearts(1)
                dog.heartTimer = 0.5
            }
        }
    }

    func mouseDown(_ p: CGPoint) {
        if ballHit(p), let b = ball {
            b.grabbed = true
            b.waiting = true
            b.samples = [(p, clock)]
            interaction = .ball
            return
        }
        if [.stealChase, .stealDrag, .stealBury].contains(dog.mode) {
            say("ok fine")
            setMode(.idle, dur: 1.2)
            return
        }
        if dogHitRect().contains(p) { interaction = .press(p) }
    }

    func mouseDragged(_ p: CGPoint) {
        switch interaction {
        case .ball:
            ball?.pos = p
        case .press(let start):
            if p.dist(start) > 6 {
                releaseCarried()
                setMode(.held)
                Sounds.shared.play("yip", volume: 0.2)
                say(["wheee", "put me down", "i am long", "uh oh"].randomElement()!, 1.4)
                interaction = .held
            }
        default:
            break
        }
    }

    func mouseUp(_ p: CGPoint) {
        switch interaction {
        case .ball:
            if let b = ball {
                b.grabbed = false
                if let first = b.samples.first, clock - first.1 > 0.005 {
                    let dtS = CGFloat(clock - first.1)
                    var v = (p - first.0) * (1 / dtS)
                    if v.length > 2600 { v = v * (2600 / v.length) }
                    b.vel = v
                }
                if b.vel.length > 150 { b.waiting = false }
            }
        case .press:
            if dog.mode == .bellyUp {
                dog.dur += 1.5
                hearts(2)
            } else {
                releaseCarried()
                setMode(.bellyUp, dur: 4)
            }
        case .held:
            dog.pos = clampSpot(CGPoint(x: p.x - dog.facing * 8 * s, y: p.y - 40 * s))
            dog.vel = .zero
            dog.length = 40
            setMode(.shake, dur: 0.9)
        case .none:
            break
        }
        interaction = .none
    }

    // MARK: drawing

    func dogDrawRect() -> CGRect {
        if dog.mode == .held {
            return CGRect(x: mouse.x - 150 * s, y: mouse.y - 150 * s, width: 300 * s, height: 300 * s)
        }
        let x1 = dog.pos.x - dog.facing * (dog.length + 34) * s
        let x2 = dog.pos.x + dog.facing * 52 * s
        return CGRect(x: min(x1, x2) - 8, y: dog.pos.y - 14 * s, width: abs(x2 - x1) + 16, height: 104 * s)
    }

    func currentRects() -> [CGRect] {
        var rects = [dogDrawRect()]
        if let b = ball { rects.append(CGRect(x: b.pos.x - 12 * s, y: b.pos.y - 12 * s, width: 24 * s, height: 24 * s)) }
        for t in treats { rects.append(CGRect(x: t.pos.x - 14 * s, y: t.pos.y - 14 * s, width: 28 * s, height: 28 * s)) }
        if !particles.isEmpty {
            var u = CGRect.null
            for p in particles { u = u.union(CGRect(x: p.pos.x - p.size - 4, y: p.pos.y - p.size - 4, width: p.size * 2 + 8, height: p.size * 2 + 8)) }
            rects.append(u)
        }
        if let b = bubble { rects.append(bubbleRect(b).insetBy(dx: -4, dy: -12)) }
        return rects
    }

    func invalidate() {
        let cur = currentRects()
        for r in prevRects + cur + extraDirty where !r.isNull && !r.isEmpty {
            view.setNeedsDisplay(r.insetBy(dx: -3, dy: -3).integral)
        }
        prevRects = cur
        extraDirty.removeAll()
    }

    func dogFrame() -> DogFrame {
        let d = dog
        var f = DogFrame()
        let speedLocal = d.vel.length / s
        f.length = d.length
        f.phase = d.phase
        f.stride = min(7, speedLocal * 0.045)
        f.tail = sin(d.wag) * d.wagAmount
        f.ear = d.ear
        f.tongue = d.panting > 0 || d.mode == .zoomies
        f.item = d.item
        switch d.mode {
        case .sit:
            f.pose = .sit
        case .beg:
            if d.step == 1 { f.pose = .sit; f.eyes = .big; f.headTilt = 0.1 }
        case .nap:
            f.pose = .lie
            f.eyes = .closed
            f.breathe = sin(CGFloat(clock) * 2.2) * 0.8
            f.stride = 0
        case .dig, .stealBury:
            f.pose = .dig
            f.phase = CGFloat(clock) * 28
            f.headTilt = -0.15
        case .bellyUp:
            f.pose = .bellyUp
            f.kick = CGFloat(clock) * 4
            f.eyes = .happy
            f.tongue = true
        case .sniff:
            f.headTilt = -0.38 + sin(CGFloat(clock) * 9) * 0.04
        case .eat:
            f.headTilt = -0.45 + abs(sin(CGFloat(clock) * 12)) * 0.15
            f.eyes = .happy
        case .shake:
            f.wobble = sin(CGFloat(d.t) * 40) * 2.5 * CGFloat(max(0, 1 - d.t / max(d.dur, 0.1)))
            f.eyes = .closed
        case .bark:
            f.headTilt = 0.12 + abs(sin(CGFloat(d.t) * 14)) * 0.1
        case .held:
            f.stride = 1.2
            f.phase = sin(CGFloat(clock) * 3) * 1.2
            f.eyes = .big
        case .stealDrag:
            f.eyes = .happy
        default:
            break
        }
        if f.eyes == .open && d.blink < 0 { f.eyes = .closed }
        if d.hover > 0.8 && f.eyes == .open { f.eyes = .happy }
        return f
    }

    func draw(_ ctx: CGContext) {
        for d in decals { drawDecal(d, ctx) }
        for t in treats {
            ctx.saveGState()
            ctx.translateBy(x: t.pos.x, y: t.pos.y + 4 * s)
            ctx.rotate(by: t.landed ? 0.2 : CGFloat(clock) * 8)
            DogArt.drawTreat(ctx, at: .zero, size: s)
            ctx.restoreGState()
        }
        if let b = ball, !b.inMouth {
            ctx.setFillColor(rgb(0, 0, 0, 0.1))
            ctx.fillEllipse(in: CGRect(x: b.pos.x - 6 * s, y: b.pos.y - 8.5 * s, width: 12 * s, height: 3 * s))
            DogArt.drawBall(ctx, at: b.pos, r: 7 * s)
        }

        let d = dog
        let f = dogFrame()
        ctx.saveGState()
        if d.mode == .held {
            ctx.translateBy(x: mouse.x, y: mouse.y)
            ctx.scaleBy(x: s * d.facing, y: s)
            ctx.rotate(by: 1.2 + sin(CGFloat(clock) * 2.6) * 0.12)
            ctx.translateBy(x: -8, y: -28)
        } else {
            ctx.setFillColor(rgb(0, 0, 0, 0.1))
            let w = (d.length + 40) * s
            let cx = d.pos.x - d.facing * (d.length - 12) * s / 2
            ctx.fillEllipse(in: CGRect(x: cx - w / 2, y: d.pos.y - 2.5 * s, width: w, height: 5 * s))
            ctx.translateBy(x: d.pos.x, y: d.pos.y)
            ctx.scaleBy(x: s * d.facing, y: s)
        }
        DogArt.draw(f, coat: cfg.coat, outfit: cfg.outfit, in: ctx)
        ctx.restoreGState()

        for p in particles { drawParticle(p, ctx) }
        if let b = bubble { drawBubble(b, ctx) }
    }

    func drawDecal(_ d: Decal, _ ctx: CGContext) {
        let a = CGFloat(min(1, d.life / (d.kind == .hole ? 5 : d.maxLife)))
        switch d.kind {
        case .paw:
            ctx.saveGState()
            ctx.translateBy(x: d.pos.x, y: d.pos.y)
            ctx.rotate(by: -d.facing * .pi / 2)
            drawPaw(ctx, at: .zero, color: rgb(0.35, 0.25, 0.17, 0.3 * a), scale: d.scale)
            ctx.restoreGState()
        case .hole:
            let k = d.scale
            let c = d.pos
            ctx.setFillColor(rgb(0.50, 0.34, 0.18, 0.9 * a))
            ctx.fillEllipse(in: CGRect(x: c.x - 18 * k, y: c.y - 6 * k, width: 36 * k, height: 12 * k))
            ctx.setFillColor(rgb(0.20, 0.12, 0.06, 0.95 * a))
            ctx.fillEllipse(in: CGRect(x: c.x - 10 * k, y: c.y - 3 * k, width: 20 * k, height: 6.5 * k))
            ctx.setFillColor(rgb(0.42, 0.28, 0.14, 0.9 * a))
            for (dx, dy) in [(-15, 4), (13, 3), (17, -3), (-19, -2), (4, 6)] as [(CGFloat, CGFloat)] {
                ctx.fillEllipse(in: CGRect(x: c.x + dx * k - 2 * k, y: c.y + dy * k - 1.5 * k, width: 4 * k, height: 3 * k))
            }
        }
    }

    func drawParticle(_ p: Particle, _ ctx: CGContext) {
        let a = CGFloat(max(0, min(1, p.life / p.maxLife * 1.5)))
        let c = p.color.copy(alpha: (p.color.alpha) * a) ?? p.color
        switch p.kind {
        case .dirt, .crumb:
            ctx.setFillColor(c)
            ctx.fill(CGRect(x: p.pos.x - p.size / 2, y: p.pos.y - p.size / 2, width: p.size, height: p.size))
        case .heart:
            let r = p.size * (1 + CGFloat(1 - p.life / p.maxLife) * 0.3)
            ctx.setFillColor(c)
            ctx.fillEllipse(in: CGRect(x: p.pos.x - r, y: p.pos.y - r * 0.1, width: r * 1.1, height: r * 1.1))
            ctx.fillEllipse(in: CGRect(x: p.pos.x - r * 0.1, y: p.pos.y - r * 0.1, width: r * 1.1, height: r * 1.1))
            ctx.move(to: CGPoint(x: p.pos.x - r * 0.98, y: p.pos.y + r * 0.3))
            ctx.addLine(to: CGPoint(x: p.pos.x + r * 0.98, y: p.pos.y + r * 0.3))
            ctx.addLine(to: CGPoint(x: p.pos.x, y: p.pos.y - r * 0.95))
            ctx.closePath()
            ctx.fillPath()
        case .zed:
            let size = p.size * (0.7 + CGFloat(1 - p.life / p.maxLife) * 0.6)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: size, weight: .heavy),
                .foregroundColor: NSColor(cgColor: c) ?? .systemIndigo,
            ]
            NSAttributedString(string: "z", attributes: attrs).draw(at: p.pos)
        case .dust, .sniff:
            let r = p.size * (1 + CGFloat(1 - p.life / p.maxLife))
            ctx.setFillColor(c)
            ctx.fillEllipse(in: CGRect(x: p.pos.x - r, y: p.pos.y - r, width: r * 2, height: r * 2))
        case .sparkle:
            let r = p.size
            ctx.setFillColor(c)
            ctx.move(to: CGPoint(x: p.pos.x, y: p.pos.y + r))
            ctx.addLine(to: CGPoint(x: p.pos.x + r * 0.25, y: p.pos.y + r * 0.25))
            ctx.addLine(to: CGPoint(x: p.pos.x + r, y: p.pos.y))
            ctx.addLine(to: CGPoint(x: p.pos.x + r * 0.25, y: p.pos.y - r * 0.25))
            ctx.addLine(to: CGPoint(x: p.pos.x, y: p.pos.y - r))
            ctx.addLine(to: CGPoint(x: p.pos.x - r * 0.25, y: p.pos.y - r * 0.25))
            ctx.addLine(to: CGPoint(x: p.pos.x - r, y: p.pos.y))
            ctx.addLine(to: CGPoint(x: p.pos.x - r * 0.25, y: p.pos.y + r * 0.25))
            ctx.closePath()
            ctx.fillPath()
        }
    }

    private let bubbleFont = NSFont.systemFont(ofSize: 13, weight: .bold)

    func bubbleAnchor() -> CGPoint {
        if dog.mode == .held { return mouse + CGPoint(x: 0, y: 40 * s) }
        let up: CGFloat = dog.mode == .sit || dog.mode == .beg ? 82 : 54
        return dog.pos + CGPoint(x: dog.facing * 22 * s, y: up * s)
    }

    func bubbleRect(_ b: Bubble) -> CGRect {
        let size = NSAttributedString(string: b.text, attributes: [.font: bubbleFont]).size()
        let a = bubbleAnchor()
        return CGRect(x: a.x - size.width / 2 - 9, y: a.y + 8, width: size.width + 18, height: size.height + 8)
    }

    func drawBubble(_ b: Bubble, _ ctx: CGContext) {
        let r = bubbleRect(b)
        let a = CGFloat(min(1, b.life * 4))
        let anchor = bubbleAnchor()
        ctx.setFillColor(rgb(1, 1, 1, 0.97 * a))
        ctx.setStrokeColor(rgb(0.2, 0.2, 0.25, 0.85 * a))
        ctx.setLineWidth(1.5)
        let path = CGMutablePath()
        path.addRoundedRect(in: r, cornerWidth: 9, cornerHeight: 9)
        ctx.addPath(path)
        ctx.drawPath(using: .fillStroke)
        ctx.move(to: CGPoint(x: anchor.x - 5, y: r.minY + 0.8))
        ctx.addLine(to: CGPoint(x: anchor.x, y: anchor.y))
        ctx.addLine(to: CGPoint(x: anchor.x + 5, y: r.minY + 0.8))
        ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(rgb(1, 1, 1, 0.97 * a))
        ctx.fill(CGRect(x: anchor.x - 4, y: r.minY, width: 8, height: 2.5))
        let attrs: [NSAttributedString.Key: Any] = [.font: bubbleFont, .foregroundColor: NSColor(white: 0.12, alpha: a)]
        NSAttributedString(string: b.text, attributes: attrs).draw(at: CGPoint(x: r.minX + 9, y: r.minY + 4))
    }
}
