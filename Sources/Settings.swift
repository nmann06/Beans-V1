import AppKit

enum Coat: String, CaseIterable {
    case dapple, red, blackTan

    var title: String {
        switch self {
        case .dapple: return "Dapple"
        case .red: return "Red"
        case .blackTan: return "Black & Tan"
        }
    }
}

enum Outfit: String, CaseIterable {
    case none, bun, sweater, raincoat, partyHat, bandana

    var title: String {
        switch self {
        case .none: return "None"
        case .bun: return "Hot Dog Bun"
        case .sweater: return "Holiday Sweater"
        case .raincoat: return "Raincoat"
        case .partyHat: return "Party Hat"
        case .bandana: return "Bandana"
        }
    }
}

enum Mischief: String, CaseIterable {
    case angel, cheeky, gremlin

    var title: String {
        switch self {
        case .angel: return "Angel (never touches the cursor)"
        case .cheeky: return "Cheeky"
        case .gremlin: return "Gremlin"
        }
    }

    var maxGifts: Int {
        switch self {
        case .angel: return 3
        case .cheeky: return 6
        case .gremlin: return 12
        }
    }
}

enum TimerStyle: String, CaseIterable {
    case cute, bomb

    var title: String {
        switch self {
        case .cute: return "Cute"
        case .bomb: return "Bomb (goes off at the end)"
        }
    }
}

enum DogSize: String, CaseIterable {
    case small, medium, large

    var title: String { rawValue.capitalized }

    var scale: CGFloat {
        switch self {
        case .small: return 1.0
        case .medium: return 1.35
        case .large: return 1.8
        }
    }
}

/// User preferences, cached in memory and written to UserDefaults on change.
final class Settings {
    static let shared = Settings()
    private let d = UserDefaults.standard

    var name: String { didSet { d.set(name, forKey: "name") } }
    var coat: Coat { didSet { d.set(coat.rawValue, forKey: "coat") } }
    var outfit: Outfit { didSet { d.set(outfit.rawValue, forKey: "outfit") } }
    var size: DogSize { didSet { d.set(size.rawValue, forKey: "size") } }
    var mischief: Mischief { didSet { d.set(mischief.rawValue, forKey: "mischief") } }
    var sounds: Bool { didSet { d.set(sounds, forKey: "sounds") } }
    var pawPrints: Bool { didSet { d.set(pawPrints, forKey: "pawPrints") } }
    var gifts: Bool { didSet { d.set(gifts, forKey: "gifts") } }
    var stealCursor: Bool { didSet { d.set(stealCursor, forKey: "stealCursor") } }
    var hasLaunched: Bool { didSet { d.set(hasLaunched, forKey: "hasLaunched") } }
    var timerStyle: TimerStyle { didSet { d.set(timerStyle.rawValue, forKey: "timerStyle") } }
    /// Every 20 minutes on the clock, a note: look at something far away for 20 seconds.
    var eyesight: Bool { didSet { d.set(eyesight, forKey: "eyesight") } }
    /// Where the owner last put the focus timer (window origin, screen coordinates).
    var timerOrigin: CGPoint? {
        didSet {
            if let o = timerOrigin {
                d.set(Double(o.x), forKey: "timerX")
                d.set(Double(o.y), forKey: "timerY")
            } else {
                d.removeObject(forKey: "timerX")
                d.removeObject(forKey: "timerY")
            }
        }
    }

    private init() {
        name = d.string(forKey: "name") ?? "Beans"
        coat = Coat(rawValue: d.string(forKey: "coat") ?? "") ?? .dapple
        outfit = Outfit(rawValue: d.string(forKey: "outfit") ?? "") ?? .none
        size = DogSize(rawValue: d.string(forKey: "size") ?? "") ?? .medium
        mischief = Mischief(rawValue: d.string(forKey: "mischief") ?? "") ?? .cheeky
        sounds = d.object(forKey: "sounds") as? Bool ?? true
        pawPrints = d.object(forKey: "pawPrints") as? Bool ?? true
        gifts = d.object(forKey: "gifts") as? Bool ?? true
        stealCursor = d.object(forKey: "stealCursor") as? Bool ?? true
        hasLaunched = d.bool(forKey: "hasLaunched")
        timerStyle = TimerStyle(rawValue: d.string(forKey: "timerStyle") ?? "") ?? .cute
        eyesight = d.bool(forKey: "eyesight")
        if let x = d.object(forKey: "timerX") as? Double, let y = d.object(forKey: "timerY") as? Double {
            timerOrigin = CGPoint(x: x, y: y)
        } else {
            timerOrigin = nil
        }
    }
}
