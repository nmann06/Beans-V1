import AppKit

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}

enum Pose { case stand, sit, lie, dig, bellyUp }
enum Eyes { case open, closed, happy, big }
enum MouthItem { case none, ball, treat }

/// Everything needed to draw one frame of the dog, in the dog's own units
/// (about 1 unit = 1 point at scale 1). Origin is the ground under the front
/// paws, +x points the way the dog faces, +y is up.
struct DogFrame {
    var pose: Pose = .stand
    var length: CGFloat = 34      // front legs to back legs
    var phase: CGFloat = 0        // walk cycle
    var stride: CGFloat = 0       // 0 = standing still
    var tail: CGFloat = 0         // tail angle offset
    var ear: CGFloat = 0          // ear rotation (negative = flaps back)
    var headTilt: CGFloat = 0     // + = nose up
    var eyes: Eyes = .open
    var tongue = false
    var breathe: CGFloat = 0
    var kick: CGFloat = 0
    var wobble: CGFloat = 0
    var item: MouthItem = .none
}

struct Palette {
    var coat: CGColor
    var dark: CGColor
    var tan: CGColor
    var belly: CGColor
    var ear: CGColor
    var nose: CGColor
    var spotLight: CGColor
    var spotDark: CGColor
    var spots = false
    var tanPoints = false
    var details = true

    static func make(_ coat: Coat, silhouette: Bool) -> Palette {
        if silhouette {
            let k = rgb(0, 0, 0)
            return Palette(coat: k, dark: k, tan: k, belly: k, ear: k, nose: k,
                           spotLight: k, spotDark: k, details: false)
        }
        switch coat {
        case .dapple:
            return Palette(coat: rgb(0.50, 0.31, 0.19), dark: rgb(0.36, 0.21, 0.12),
                           tan: rgb(0.80, 0.62, 0.45), belly: rgb(0.64, 0.46, 0.33),
                           ear: rgb(0.33, 0.19, 0.11), nose: rgb(0.10, 0.07, 0.07),
                           spotLight: rgb(0.80, 0.76, 0.70), spotDark: rgb(0.27, 0.16, 0.10),
                           spots: true)
        case .red:
            return Palette(coat: rgb(0.70, 0.36, 0.16), dark: rgb(0.52, 0.25, 0.10),
                           tan: rgb(0.86, 0.58, 0.34), belly: rgb(0.80, 0.50, 0.27),
                           ear: rgb(0.55, 0.26, 0.10), nose: rgb(0.10, 0.07, 0.07),
                           spotLight: rgb(0, 0, 0), spotDark: rgb(0, 0, 0))
        case .blackTan:
            return Palette(coat: rgb(0.17, 0.14, 0.13), dark: rgb(0.10, 0.08, 0.08),
                           tan: rgb(0.78, 0.50, 0.26), belly: rgb(0.20, 0.17, 0.15),
                           ear: rgb(0.09, 0.08, 0.07), nose: rgb(0.03, 0.03, 0.03),
                           spotLight: rgb(0, 0, 0), spotDark: rgb(0, 0, 0),
                           tanPoints: true)
        }
    }
}

enum DogArt {
    static let collarColor = rgb(0.85, 0.14, 0.17)
    static let tagColor = rgb(0.98, 0.80, 0.25)
    static let neck = CGPoint(x: 12, y: 25)

    static func draw(_ f: DogFrame, coat: Coat, outfit: Outfit, silhouette: Bool = false, in ctx: CGContext) {
        let p = Palette.make(coat, silhouette: silhouette)
        let o: Outfit = silhouette ? .none : outfit
        ctx.saveGState()
        ctx.translateBy(x: f.wobble, y: 0)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        if f.pose == .bellyUp {
            drawBellyUp(f, p, o, ctx)
        } else {
            drawUpright(f, p, o, ctx)
        }
        ctx.restoreGState()
    }

    // MARK: upright poses (stand, sit, lie, dig)

    private static func drawUpright(_ f: DogFrame, _ p: Palette, _ o: Outfit, _ ctx: CGContext) {
        let L = f.length
        var angle: CGFloat = 0
        var lift: CGFloat = 0
        switch f.pose {
        case .sit: angle = 0.42
        case .dig: angle = -0.16
        case .lie: lift = -7
        default: break
        }
        let pivot = CGPoint(x: -L - 2, y: 10 + lift)
        let bodyT = CGAffineTransform.identity
            .translatedBy(x: pivot.x, y: pivot.y)
            .rotated(by: angle)
            .translatedBy(x: -pivot.x, y: -pivot.y + lift)
        func bp(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y).applying(bodyT) }

        // legs: (shoulder in body space, phase offset, near?)
        let legs: [(CGFloat, CGFloat, Bool, Bool)] = [
            (-3, .pi, false, true), (-L - 3, 0, false, false),   // far front, far back
            (3, 0, true, true), (-L + 3, .pi, true, false),      // near front, near back
        ]
        func drawLeg(_ leg: (CGFloat, CGFloat, Bool, Bool)) {
            let (sx, off, near, front) = leg
            let col = near ? p.coat : p.dark
            let paw = p.tanPoints ? p.tan : col
            let hip = bp(sx, 14)
            switch f.pose {
            case .stand:
                let sw = sin(f.phase + off) * f.stride
                let up = max(0, cos(f.phase + off)) * f.stride * 0.45
                limb(ctx, from: hip, to: CGPoint(x: hip.x + sw, y: up), col, paw)
            case .sit:
                if front {
                    limb(ctx, from: bp(sx, 12), to: CGPoint(x: bp(sx, 12).x + 1, y: 0), col, paw)
                } else {
                    ctx.setFillColor(col)
                    ctx.fillEllipse(in: CGRect(x: hip.x - 8, y: 2, width: 18, height: 14))
                    paws(ctx, at: CGPoint(x: hip.x + 9, y: 0), paw)
                }
            case .lie:
                if front {
                    limb(ctx, from: bp(sx, 9), to: CGPoint(x: bp(sx, 9).x + 13, y: -1), col, paw)
                } else {
                    ctx.setFillColor(col)
                    ctx.fillEllipse(in: CGRect(x: hip.x - 8, y: -1, width: 17, height: 11))
                    paws(ctx, at: CGPoint(x: hip.x + 7, y: -1), paw)
                }
            case .dig:
                if front {
                    let sw = sin(f.phase + off) * 6
                    let up = max(0, cos(f.phase + off)) * 4
                    limb(ctx, from: hip, to: CGPoint(x: hip.x + 3 + sw, y: up), col, paw)
                } else {
                    limb(ctx, from: hip, to: CGPoint(x: hip.x - 1, y: 0), col, paw)
                }
            case .bellyUp:
                break
            }
        }

        drawLeg(legs[0])
        drawLeg(legs[1])

        ctx.saveGState()
        ctx.concatenate(bodyT)
        drawTail(f, p, ctx, base: CGPoint(x: -L - 10, y: 22), lying: f.pose == .lie)
        if o == .bun { bunBack(L, ctx) }
        drawBody(f, p, o, ctx)
        ctx.restoreGState()

        drawLeg(legs[2])
        drawLeg(legs[3])

        ctx.saveGState()
        ctx.concatenate(bodyT)
        if o == .bun { bunFront(L, ctx) }
        var tilt = f.headTilt
        if f.pose == .sit { tilt -= 0.3 }
        if f.pose == .lie { tilt -= 0.12 }
        ctx.translateBy(x: neck.x, y: neck.y)
        ctx.rotate(by: tilt)
        ctx.translateBy(x: -neck.x, y: -neck.y)
        drawHead(f, p, o, ctx)
        ctx.restoreGState()
    }

    private static func limb(_ ctx: CGContext, from a: CGPoint, to b: CGPoint, _ col: CGColor, _ paw: CGColor) {
        ctx.setStrokeColor(col)
        ctx.setLineWidth(6.2)
        ctx.move(to: a)
        ctx.addLine(to: CGPoint(x: b.x, y: b.y + 2.6))
        ctx.strokePath()
        paws(ctx, at: b, paw)
    }

    private static func paws(_ ctx: CGContext, at b: CGPoint, _ paw: CGColor) {
        ctx.setFillColor(paw)
        ctx.fillEllipse(in: CGRect(x: b.x - 3.2, y: b.y, width: 7.6, height: 4.4))
    }

    private static func bodyRect(_ L: CGFloat, _ breathe: CGFloat) -> CGRect {
        CGRect(x: -L - 12, y: 8, width: L + 26, height: 20 + breathe)
    }

    private static func drawBody(_ f: DogFrame, _ p: Palette, _ o: Outfit, _ ctx: CGContext) {
        let L = f.length
        let rect = bodyRect(L, f.breathe)
        let path = CGPath(roundedRect: rect, cornerWidth: 9.9, cornerHeight: 9.9, transform: nil)
        ctx.setFillColor(p.coat)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.fillEllipse(in: CGRect(x: -3, y: 6, width: 22, height: 22))   // chest

        guard p.details else { return }
        ctx.saveGState()
        ctx.addPath(path)
        ctx.addEllipse(in: CGRect(x: -3, y: 6, width: 22, height: 22))
        ctx.clip()
        // lighter belly
        ctx.setFillColor(p.belly)
        ctx.fillEllipse(in: CGRect(x: -L - 4, y: 1, width: L + 18, height: 13))
        if p.tanPoints {
            ctx.setFillColor(p.tan)
            ctx.fillEllipse(in: CGRect(x: 3, y: 6, width: 16, height: 15))
            // glossy sheen so a black dog still reads on dark windows
            ctx.setFillColor(rgb(0.42, 0.38, 0.36, 0.35))
            ctx.fillEllipse(in: CGRect(x: -L - 2, y: 23, width: L + 8, height: 3))
        }
        if p.spots {
            let spots: [(CGFloat, CGFloat, CGFloat, Bool)] = [
                (0.06, 0.72, 3.4, true), (0.22, 0.32, 2.8, false), (0.36, 0.82, 4.2, true),
                (0.55, 0.45, 3.2, true), (0.72, 0.80, 2.6, false), (0.90, 0.38, 3.6, true),
                (0.47, 0.16, 2.2, true), (0.15, 0.95, 2.2, false), (0.28, 0.58, 1.8, true),
                (0.64, 0.66, 1.6, false), (0.82, 0.18, 1.9, true), (0.98, 0.70, 2.0, false),
            ]
            for (fx, fy, r, light) in spots {
                let c = CGPoint(x: 8 - (L + 16) * fx, y: 8 + 20 * fy)
                ctx.setFillColor(light ? p.spotLight : p.spotDark)
                ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r * 0.7, width: r * 2, height: r * 1.4))
                ctx.fillEllipse(in: CGRect(x: c.x - r * 0.2, y: c.y - r * 0.2, width: r * 1.3, height: r))
            }
        }
        switch o {
        case .sweater:
            ctx.setFillColor(rgb(0.80, 0.12, 0.16))
            ctx.fill(CGRect(x: -L - 4, y: 0, width: L + 13, height: 32))
            ctx.setFillColor(rgb(0.12, 0.45, 0.22))
            ctx.fill(CGRect(x: -L - 4, y: 0, width: 3, height: 32))
            ctx.fill(CGRect(x: 6, y: 0, width: 3, height: 32))
            ctx.setStrokeColor(rgb(1, 1, 1))
            ctx.setLineWidth(1.6)
            var x = -L - 1
            ctx.move(to: CGPoint(x: x, y: 17))
            var up = true
            while x < 6 {
                x += 3
                ctx.addLine(to: CGPoint(x: x, y: up ? 21 : 17))
                up.toggle()
            }
            ctx.strokePath()
            ctx.setFillColor(rgb(1, 1, 1))
            var sx = -L + 2
            while sx < 3 {
                ctx.fillEllipse(in: CGRect(x: sx, y: 24, width: 2.2, height: 2.2))
                ctx.fillEllipse(in: CGRect(x: sx + 3, y: 11, width: 2.2, height: 2.2))
                sx += 7
            }
        case .raincoat:
            ctx.setFillColor(rgb(0.99, 0.82, 0.16))
            ctx.fill(CGRect(x: -L - 13, y: 0, width: L + 17, height: 32))
            ctx.fillEllipse(in: CGRect(x: -2, y: 4, width: 12, height: 26))   // rounded front edge
            ctx.setStrokeColor(rgb(0.80, 0.62, 0.05))
            ctx.setLineWidth(1.2)
            ctx.move(to: CGPoint(x: -L - 7, y: 25))
            ctx.addLine(to: CGPoint(x: 11, y: 25))
            ctx.strokePath()
            ctx.setFillColor(rgb(0.86, 0.66, 0.06))
            ctx.fill(CGRect(x: -L - 13, y: 6, width: L + 19, height: 4.5))  // hem
            ctx.setStrokeColor(rgb(0.86, 0.66, 0.06))
            ctx.setLineWidth(1.2)
            ctx.move(to: CGPoint(x: 9.6, y: 26))
            ctx.addQuadCurve(to: CGPoint(x: 9.6, y: 8), control: CGPoint(x: 12, y: 17))
            ctx.strokePath()
            ctx.setFillColor(rgb(0.25, 0.25, 0.3))
            ctx.fillEllipse(in: CGRect(x: 4, y: 18, width: 2.6, height: 2.6))
            ctx.fillEllipse(in: CGRect(x: 4, y: 12, width: 2.6, height: 2.6))
        default:
            break
        }
        ctx.restoreGState()
    }

    private static func drawTail(_ f: DogFrame, _ p: Palette, _ ctx: CGContext, base: CGPoint, lying: Bool) {
        let a = (lying ? 3.0 : 2.45) + f.tail
        let len: CGFloat = 17
        let tip = CGPoint(x: base.x + cos(a) * len, y: base.y + sin(a) * len)
        let mid = CGPoint(x: (base.x + tip.x) / 2, y: (base.y + tip.y) / 2)
        let ctrl = CGPoint(x: mid.x + sin(a) * 4, y: mid.y - cos(a) * 4)
        ctx.setStrokeColor(p.coat)
        ctx.setLineWidth(4.4)
        ctx.move(to: base)
        ctx.addQuadCurve(to: tip, control: ctrl)
        ctx.strokePath()
        if p.spots {
            ctx.setFillColor(p.spotLight)
            ctx.fillEllipse(in: CGRect(x: mid.x - 1.8, y: mid.y - 1.5, width: 3.4, height: 3))
        }
    }

    private static func bunBack(_ L: CGFloat, _ ctx: CGContext) {
        let r = CGRect(x: -L - 18, y: 3, width: L + 37, height: 17)
        ctx.setFillColor(rgb(0.84, 0.56, 0.27))
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: 8.4, cornerHeight: 8.4, transform: nil))
        ctx.fillPath()
    }

    /// `mustard` is off when the dog is belly-up: the mustard is on its back, underneath.
    private static func bunFront(_ L: CGFloat, _ ctx: CGContext, mustard: Bool = true) {
        let r = CGRect(x: -L - 16, y: 2, width: L + 34, height: 12)
        let path = CGPath(roundedRect: r, cornerWidth: 5.9, cornerHeight: 5.9, transform: nil)
        ctx.setFillColor(rgb(0.93, 0.68, 0.38))
        ctx.addPath(path)
        ctx.fillPath()
        ctx.setStrokeColor(rgb(0.72, 0.44, 0.18))
        ctx.setLineWidth(1.1)
        ctx.addPath(path)
        ctx.strokePath()
        ctx.setFillColor(rgb(1, 0.86, 0.6, 0.7))
        ctx.fillEllipse(in: CGRect(x: -L - 8, y: 9, width: L + 16, height: 3))
        guard mustard else { return }
        // mustard
        ctx.setStrokeColor(rgb(0.98, 0.80, 0.10))
        ctx.setLineWidth(2.4)
        var x = -L - 6
        ctx.move(to: CGPoint(x: x, y: 28))
        var up = true
        while x < 8 {
            x += 4
            ctx.addLine(to: CGPoint(x: x, y: up ? 31 : 27.5))
            up.toggle()
        }
        ctx.strokePath()
    }

    // MARK: head (drawn in body space)

    private static func drawHead(_ f: DogFrame, _ p: Palette, _ o: Outfit, _ ctx: CGContext) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: neck.x, y: neck.y)
        ctx.scaleBy(x: 1.1, y: 1.1)
        ctx.translateBy(x: -neck.x, y: -neck.y)
        // neck
        ctx.setStrokeColor(p.coat)
        ctx.setLineWidth(12)
        ctx.move(to: CGPoint(x: 6, y: 20))
        ctx.addLine(to: CGPoint(x: 16, y: 30))
        ctx.strokePath()
        // skull, stop and snout
        ctx.setFillColor(p.coat)
        ctx.fillEllipse(in: CGRect(x: 9.5, y: 25, width: 19, height: 16))
        ctx.fillEllipse(in: CGRect(x: 19, y: 28.5, width: 13, height: 9.5))
        ctx.addPath(CGPath(roundedRect: CGRect(x: 21, y: 26.5, width: 17, height: 7.6),
                           cornerWidth: 3.7, cornerHeight: 3.7, transform: nil))
        ctx.fillPath()

        if p.details {
            if p.tanPoints {
                ctx.setFillColor(p.tan)
                ctx.addPath(CGPath(roundedRect: CGRect(x: 25, y: 26.5, width: 13, height: 5.5),
                                   cornerWidth: 2.7, cornerHeight: 2.7, transform: nil))
                ctx.fillPath()
                ctx.fillEllipse(in: CGRect(x: 23.2, y: 37.3, width: 3, height: 2.2))
            }
            if p.spots {
                ctx.setFillColor(p.spotLight)
                ctx.fillEllipse(in: CGRect(x: 13, y: 34, width: 5, height: 4))
                ctx.setFillColor(p.spotDark)
                ctx.fillEllipse(in: CGRect(x: 27, y: 31, width: 3.4, height: 2.6))
            }
            // mouth
            ctx.setStrokeColor(rgb(0.1, 0.06, 0.05, 0.8))
            ctx.setLineWidth(0.9)
            ctx.move(to: CGPoint(x: 36.5, y: 28.2))
            ctx.addQuadCurve(to: CGPoint(x: 30, y: 28), control: CGPoint(x: 33, y: 26.6))
            ctx.strokePath()
            if f.tongue {
                ctx.setFillColor(rgb(0.95, 0.45, 0.55))
                ctx.addPath(CGPath(roundedRect: CGRect(x: 30.5, y: 22.5, width: 4.4, height: 6.4),
                                   cornerWidth: 2.1, cornerHeight: 2.1, transform: nil))
                ctx.fillPath()
                ctx.setStrokeColor(rgb(0.8, 0.3, 0.4))
                ctx.setLineWidth(0.6)
                ctx.move(to: CGPoint(x: 32.7, y: 27.5))
                ctx.addLine(to: CGPoint(x: 32.7, y: 24.2))
                ctx.strokePath()
            }
            drawEye(f.eyes, ctx)
        }
        // nose
        ctx.setFillColor(p.nose)
        ctx.fillEllipse(in: CGRect(x: 35.3, y: 30.2, width: 5.2, height: 4.4))

        drawItem(f.item, ctx)

        if p.details {
            // collar and tag, tucked under the ear
            ctx.setStrokeColor(collarColor)
            ctx.setLineWidth(3.2)
            ctx.move(to: CGPoint(x: 8.8, y: 30.4))
            ctx.addQuadCurve(to: CGPoint(x: 16.4, y: 22.6), control: CGPoint(x: 14.8, y: 28.6))
            ctx.strokePath()
            ctx.setFillColor(tagColor)
            ctx.fillEllipse(in: CGRect(x: 15.4, y: 18.4, width: 3.8, height: 3.8))
            if o == .raincoat {
                // rolled-down hood around the neck
                ctx.setStrokeColor(rgb(0.86, 0.66, 0.06))
                ctx.setLineWidth(7.5)
                ctx.move(to: CGPoint(x: 7.6, y: 29.4))
                ctx.addQuadCurve(to: CGPoint(x: 15.4, y: 21.4), control: CGPoint(x: 13.6, y: 27.6))
                ctx.strokePath()
                ctx.setStrokeColor(rgb(0.99, 0.82, 0.16))
                ctx.setLineWidth(5.5)
                ctx.move(to: CGPoint(x: 7.6, y: 29.4))
                ctx.addQuadCurve(to: CGPoint(x: 15.4, y: 21.4), control: CGPoint(x: 13.6, y: 27.6))
                ctx.strokePath()
            }
        }

        // ear, swinging around its root
        ctx.saveGState()
        ctx.translateBy(x: 15.5, y: 37.5)
        ctx.rotate(by: f.ear)
        let ear = CGMutablePath()
        ear.move(to: CGPoint(x: 1.5, y: 1))
        ear.addCurve(to: CGPoint(x: -3.5, y: -15), control1: CGPoint(x: 4.5, y: -6), control2: CGPoint(x: 2, y: -14))
        ear.addCurve(to: CGPoint(x: -5.5, y: 0), control1: CGPoint(x: -8, y: -15), control2: CGPoint(x: -9, y: -5))
        ear.closeSubpath()
        ctx.setFillColor(p.ear)
        ctx.addPath(ear)
        ctx.fillPath()
        if p.spots {
            ctx.setFillColor(p.spotLight)
            ctx.fillEllipse(in: CGRect(x: -4.5, y: -9, width: 3.2, height: 3.6))
        }
        ctx.restoreGState()

        guard p.details else { return }

        if o == .bandana {
            let b = CGMutablePath()
            b.move(to: CGPoint(x: 7.4, y: 30.4))
            b.addLine(to: CGPoint(x: 17.6, y: 21.2))
            b.addLine(to: CGPoint(x: 8.5, y: 14.5))
            b.closeSubpath()
            ctx.setFillColor(rgb(0.2, 0.45, 0.85))
            ctx.addPath(b)
            ctx.fillPath()
            ctx.setFillColor(rgb(1, 1, 1))
            for c in [CGPoint(x: 10, y: 24), CGPoint(x: 13, y: 21), CGPoint(x: 10, y: 19)] {
                ctx.fillEllipse(in: CGRect(x: c.x, y: c.y, width: 1.6, height: 1.6))
            }
        }
        if o == .partyHat {
            let h = CGMutablePath()
            h.move(to: CGPoint(x: 12.5, y: 38.5))
            h.addLine(to: CGPoint(x: 24, y: 40.5))
            h.addLine(to: CGPoint(x: 20, y: 56))
            h.closeSubpath()
            ctx.saveGState()
            ctx.addPath(h)
            ctx.clip()
            ctx.setFillColor(rgb(0.95, 0.38, 0.62))
            ctx.fill(CGRect(x: 10, y: 36, width: 16, height: 22))
            ctx.setStrokeColor(rgb(1, 0.85, 0.25))
            ctx.setLineWidth(2)
            for y in stride(from: CGFloat(38), to: 58, by: 5) {
                ctx.move(to: CGPoint(x: 10, y: y))
                ctx.addLine(to: CGPoint(x: 26, y: y + 3))
            }
            ctx.strokePath()
            ctx.restoreGState()
            ctx.setFillColor(rgb(0.35, 0.75, 0.95))
            ctx.fillEllipse(in: CGRect(x: 17.6, y: 53.8, width: 5, height: 5))
        }
    }

    private static func drawEye(_ eyes: Eyes, _ ctx: CGContext) {
        let c = CGPoint(x: 25, y: 35.2)
        let ink = rgb(0.07, 0.05, 0.05)
        switch eyes {
        case .open, .big:
            let r: CGFloat = eyes == .big ? 2.7 : 1.9
            ctx.setFillColor(ink)
            ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            ctx.setFillColor(rgb(1, 1, 1))
            let g: CGFloat = eyes == .big ? 1.0 : 0.65
            ctx.fillEllipse(in: CGRect(x: c.x + 0.3, y: c.y + 0.3, width: g * 2, height: g * 2))
            if eyes == .big {
                ctx.fillEllipse(in: CGRect(x: c.x - 1.4, y: c.y - 1.4, width: 0.9, height: 0.9))
            }
        case .closed:
            ctx.setStrokeColor(ink)
            ctx.setLineWidth(1)
            ctx.move(to: CGPoint(x: c.x - 1.9, y: c.y))
            ctx.addQuadCurve(to: CGPoint(x: c.x + 1.9, y: c.y), control: CGPoint(x: c.x, y: c.y - 1.3))
            ctx.strokePath()
        case .happy:
            ctx.setStrokeColor(ink)
            ctx.setLineWidth(1.1)
            ctx.move(to: CGPoint(x: c.x - 1.9, y: c.y - 0.8))
            ctx.addQuadCurve(to: CGPoint(x: c.x + 1.9, y: c.y - 0.8), control: CGPoint(x: c.x, y: c.y + 1.6))
            ctx.strokePath()
        }
    }

    private static func drawItem(_ item: MouthItem, _ ctx: CGContext) {
        switch item {
        case .none:
            break
        case .ball:
            drawBall(ctx, at: CGPoint(x: 35, y: 25), r: 5.8)
        case .treat:
            drawTreat(ctx, at: CGPoint(x: 35, y: 26), size: 1)
        }
    }

    static func drawBall(_ ctx: CGContext, at c: CGPoint, r: CGFloat) {
        ctx.setFillColor(rgb(0.82, 0.93, 0.22))
        ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(rgb(1, 1, 1, 0.9))
        ctx.setLineWidth(max(0.8, r * 0.16))
        ctx.addArc(center: CGPoint(x: c.x - r * 1.15, y: c.y), radius: r * 0.8, startAngle: -0.9, endAngle: 0.9, clockwise: false)
        ctx.strokePath()
        ctx.addArc(center: CGPoint(x: c.x + r * 1.15, y: c.y), radius: r * 0.8, startAngle: .pi - 0.9, endAngle: .pi + 0.9, clockwise: false)
        ctx.strokePath()
    }

    static func drawTreat(_ ctx: CGContext, at c: CGPoint, size k: CGFloat) {
        ctx.setFillColor(rgb(0.86, 0.66, 0.42))
        ctx.fill(CGRect(x: c.x - 5 * k, y: c.y - 1.7 * k, width: 10 * k, height: 3.4 * k))
        for dx in [-5 * k, 5 * k] {
            for dy in [-1.6 * k, 1.6 * k] {
                ctx.fillEllipse(in: CGRect(x: c.x + dx - 2.1 * k, y: c.y + dy - 2.1 * k, width: 4.2 * k, height: 4.2 * k))
            }
        }
    }

    // MARK: belly up

    private static func drawBellyUp(_ f: DogFrame, _ p: Palette, _ o: Outfit, _ ctx: CGContext) {
        let L = f.length
        drawTail(f, p, ctx, base: CGPoint(x: -L - 10, y: 8), lying: true)
        if o == .bun { bunBack(L, ctx) }
        // legs up, kicking
        let legs: [(CGFloat, CGFloat)] = [(4, 0), (-3, 1.3), (-L + 4, 2.1), (-L - 3, 3.0)]
        for (i, (x, off)) in legs.enumerated() {
            let k = sin(f.kick * 3 + off) * (i >= 2 ? 3.5 : 2)
            let col = i % 2 == 0 ? p.coat : p.dark
            ctx.setStrokeColor(col)
            ctx.setLineWidth(6)
            ctx.move(to: CGPoint(x: x, y: 16))
            let foot = CGPoint(x: x + k, y: 30 + abs(k) * 0.3)
            ctx.addLine(to: foot)
            ctx.strokePath()
            ctx.setFillColor(p.tanPoints ? p.tan : col)
            ctx.fillEllipse(in: CGRect(x: foot.x - 3.6, y: foot.y - 1, width: 7.2, height: 4.4))
        }
        let rect = CGRect(x: -L - 12, y: 3, width: L + 26, height: 18)
        let path = CGPath(roundedRect: rect, cornerWidth: 8.9, cornerHeight: 8.9, transform: nil)
        ctx.setFillColor(p.coat)
        ctx.addPath(path)
        ctx.fillPath()
        if p.details {
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            ctx.setFillColor(p.tanPoints ? p.tan : p.belly)
            ctx.fillEllipse(in: CGRect(x: -L - 6, y: 12, width: L + 18, height: 14))
            ctx.restoreGState()
        }
        if o == .bun { bunFront(L, ctx, mustard: false) }
        // head tipped back, tongue out
        ctx.saveGState()
        ctx.translateBy(x: -2, y: -13)
        ctx.translateBy(x: neck.x, y: neck.y)
        ctx.rotate(by: 0.55)
        ctx.translateBy(x: -neck.x, y: -neck.y)
        drawHead(f, p, o, ctx)
        ctx.restoreGState()
    }

    // MARK: icons

    static func menuBarImage() -> NSImage {
        let img = NSImage(size: NSSize(width: 24, height: 16), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            var f = DogFrame()
            f.length = 30
            f.tail = 0.25
            let k: CGFloat = 0.245
            ctx.translateBy(x: 13.6, y: 1.2)
            ctx.scaleBy(x: k, y: k)
            draw(f, coat: .dapple, outfit: .none, silhouette: true, in: ctx)
            return true
        }
        img.isTemplate = true
        return img
    }

    /// Renders the app icon to a PNG (used by build.sh to make the .icns).
    static func renderIcon(to path: String, size: Int) {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let gc = NSGraphicsContext(bitmapImageRep: rep) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = gc
        let ctx = gc.cgContext
        let S = CGFloat(size)
        let inset = S * 0.098
        let rect = CGRect(x: inset, y: inset, width: S - 2 * inset, height: S - 2 * inset)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: rect.width * 0.225, cornerHeight: rect.width * 0.225, transform: nil))
        ctx.clip()
        let colors = [rgb(0.99, 0.88, 0.66), rgb(0.98, 0.66, 0.47)] as CFArray
        if let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: rect.maxY), end: CGPoint(x: 0, y: rect.minY), options: [])
        }
        var f = DogFrame()
        f.length = 40
        f.tail = 0.3
        f.tongue = true
        let k = rect.width * 0.84 / 105
        ctx.setFillColor(rgb(0.55, 0.28, 0.15, 0.18))
        ctx.fillEllipse(in: CGRect(x: rect.midX - 52 * k, y: rect.midY - 26 * k, width: 104 * k, height: 9 * k))
        ctx.translateBy(x: rect.midX + 11.5 * k, y: rect.midY - 22 * k)
        ctx.scaleBy(x: k, y: k)
        draw(f, coat: .dapple, outfit: .bun, in: ctx)
        NSGraphicsContext.restoreGraphicsState()
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }
}
