import AppKit

/// Dog noises synthesised at runtime, so the app ships no audio files.
final class Sounds {
    static let shared = Sounds()
    private let rate = 22050.0
    private var cache: [String: Data] = [:]
    private var playing: [NSSound] = []

    func play(_ name: String, volume: Float = 0.3) {
        guard Settings.shared.sounds else { return }
        let data: Data
        if let cached = cache[name] {
            data = cached
        } else {
            data = wav(make(name))
            cache[name] = data
        }
        guard let sound = NSSound(data: data) else { return }
        sound.volume = volume
        playing.removeAll { !$0.isPlaying }
        playing.append(sound)
        sound.play()
    }

    private func make(_ name: String) -> [Float] {
        switch name {
        case "bark": return bark(f0: 430, dur: 0.17)
        case "woofwoof": return bark(f0: 450, dur: 0.15) + silence(0.09) + bark(f0: 410, dur: 0.17)
        case "yip": return bark(f0: 900, dur: 0.08) + silence(0.06) + bark(f0: 1000, dur: 0.07)
        case "whine": return whine()
        case "crunch": return crunch()
        case "squeak": return squeak()
        case "tick": return tick()
        case "click": return thunk(0.55) + silence(0.07) + thunk(0.35)
        case "ding": return ding()
        case "beep": return beep()
        case "boom": return boom()
        default: return silence(0.05)
        }
    }

    private func silence(_ dur: Double) -> [Float] {
        [Float](repeating: 0, count: Int(rate * dur))
    }

    private func bark(f0: Double, dur: Double) -> [Float] {
        let n = Int(rate * dur)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        var low = 0.0
        for i in 0..<n {
            let t = Double(i) / rate
            let x = t / dur
            // quick rise in pitch, then a fall: the "wo-of" contour
            let f = f0 * (0.85 + 0.45 * sin(Double.pi * min(1, x * 1.6)) - 0.25 * x)
            phase += 2 * Double.pi * f / rate
            var v = 0.0
            for k in 1...8 {
                let boost = (k == 2 || k == 3) ? 1.5 : 1.0
                v += sin(phase * Double(k)) / Double(k) * boost
            }
            let rough = 1 + 0.35 * sin(2 * Double.pi * 55 * t)
            v = v * 0.55 * rough + Double.random(in: -1...1) * 0.3
            let env = min(1, t / 0.006) * exp(-x * 3.0)
            low += (v - low) * 0.45
            out[i] = Float(low * env * 0.55)
        }
        return out
    }

    private func whine() -> [Float] {
        let dur = 0.55
        let n = Int(rate * dur)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<n {
            let t = Double(i) / rate
            let x = t / dur
            let f = 820 + 380 * sin(Double.pi * x) + 25 * sin(2 * Double.pi * 7 * t)
            phase += 2 * Double.pi * f / rate
            let v = sin(phase) + 0.25 * sin(2 * phase)
            let env = min(1, t / 0.04) * min(1, (dur - t) / 0.12)
            out[i] = Float(v * env * 0.22)
        }
        return out
    }

    private func crunch() -> [Float] {
        var out: [Float] = []
        for _ in 0..<3 {
            let n = Int(rate * 0.045)
            var low = 0.0
            for i in 0..<n {
                let x = Double(i) / Double(n)
                low += (Double.random(in: -1...1) - low) * 0.5
                out.append(Float(low * exp(-x * 4) * 0.6))
            }
            out += silence(0.05)
        }
        return out
    }

    private func squeak() -> [Float] {
        let dur = 0.13
        let n = Int(rate * dur)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<n {
            let t = Double(i) / rate
            let x = t / dur
            let f = 1700 + 900 * x
            phase += 2 * Double.pi * f / rate
            let env = min(1, t / 0.01) * (1 - x)
            out[i] = Float((sin(phase) + 0.3 * sin(3 * phase)) * env * 0.2)
        }
        return out
    }

    /// A tiny dry click, for the knob's minute detents.
    private func tick() -> [Float] {
        let n = Int(rate * 0.012)
        var out = [Float](repeating: 0, count: n)
        var prev = 0.0
        for i in 0..<n {
            let x = Double(i) / Double(n)
            let r = Double.random(in: -1...1)
            out[i] = Float((r - prev) * exp(-x * 6) * 0.35)
            prev = r
        }
        return out
    }

    /// A plasticky button press: a knock with a little low body.
    private func thunk(_ amp: Double) -> [Float] {
        let dur = 0.03
        let n = Int(rate * dur)
        var out = [Float](repeating: 0, count: n)
        var low = 0.0
        for i in 0..<n {
            let t = Double(i) / rate
            let x = t / dur
            low += (Double.random(in: -1...1) - low) * 0.6
            let body = sin(2 * Double.pi * 190 * t)
            out[i] = Float((low * 0.6 + body * 0.5) * exp(-x * 5) * amp)
        }
        return out
    }

    /// A small bell, for when the timer runs out.
    private func ding() -> [Float] {
        let dur = 1.1
        let f0 = 1318.5
        let n = Int(rate * dur)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / rate
            let w = 2 * Double.pi * f0 * t
            let v = sin(w) + 0.45 * sin(w * 2.76) * exp(-t * 6) + 0.2 * sin(w * 5.4) * exp(-t * 10)
            let env = min(1, t / 0.002) * exp(-t * 3.2)
            out[i] = Float(v * env * 0.25)
        }
        return out
    }

    /// The bomb timer's countdown beep.
    private func beep() -> [Float] {
        let dur = 0.09
        let n = Int(rate * dur)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / rate
            let env = min(1, t / 0.004) * min(1, (dur - t) / 0.01)
            out[i] = Float(sin(2 * Double.pi * 2400 * t) * env * 0.3)
        }
        return out
    }

    /// A cartoon explosion: a crack of noise that darkens as it fades, over a low thump.
    private func boom() -> [Float] {
        let dur = 1.6
        let n = Int(rate * dur)
        var out = [Float](repeating: 0, count: n)
        var low = 0.0
        var phase = 0.0
        for i in 0..<n {
            let t = Double(i) / rate
            let coef = 0.5 * exp(-t * 3) + 0.02
            low += (Double.random(in: -1...1) - low) * coef
            phase += 2 * Double.pi * (60 * exp(-t * 2) + 30) / rate
            let env = min(1, t / 0.004) * exp(-t * 2.2)
            out[i] = Float((low * 1.6 + sin(phase) * 0.8) * env * 0.6)
        }
        return out
    }

    /// 16-bit mono PCM WAV.
    private func wav(_ samples: [Float]) -> Data {
        var d = Data()
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let sr = UInt32(rate)
        let size = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + size); d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); u32(16); u16(1); u16(1); u32(sr); u32(sr * 2); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(size)
        for s in samples {
            let c = Int16(max(-1, min(1, s)) * 32767)
            u16(UInt16(bitPattern: c))
        }
        return d
    }
}
