import AVFoundation
import Foundation

enum SoundPack: String, CaseIterable {
    case bowl
    case bell
    case wood
    case classic

    static func resolve(_ raw: String?) -> SoundPack {
        guard let raw, let pack = SoundPack(rawValue: raw) else { return .bowl }
        return pack
    }
}

@MainActor
final class SoundSynthesizer {
    private var cache: [SoundPack: Data] = [:]
    private var activePlayer: AVAudioPlayer?

    func wavData(for pack: SoundPack) -> Data {
        if let cached = cache[pack] { return cached }
        let data = Self.synthesize(pack)
        cache[pack] = data
        return data
    }

    func play(pack: SoundPack, volume: Float) {
        stop()
        guard volume > 0 else { return }
        let data = wavData(for: pack)
        guard let player = try? AVAudioPlayer(data: data) else { return }
        player.volume = min(1, max(0, volume))
        player.currentTime = 0
        player.play()
        activePlayer = player
    }

    func stop() {
        activePlayer?.stop()
        activePlayer = nil
    }

    var isPlaying: Bool { activePlayer?.isPlaying == true }
    var duration: TimeInterval { activePlayer?.duration ?? 0 }

    private static func synthesize(_ pack: SoundPack) -> Data {
        let rate = 48_000.0
        let seconds: Double
        switch pack {
        case .bowl:    seconds = 2.20
        case .bell:    seconds = 1.55
        case .wood:    seconds = 0.88
        case .classic: seconds = 1.36
        }
        let frames = Int((seconds * rate).rounded())
        var data = Data(count: 44 + frames * 2)

        func writeASCII(_ s: String, at offset: Int) {
            for (i, b) in s.utf8.enumerated() { data[offset + i] = b }
        }
        func writeU32(_ v: UInt32, at offset: Int) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.replaceSubrange(offset..<(offset + 4), with: $0) }
        }
        func writeU16(_ v: UInt16, at offset: Int) {
            var le = v.littleEndian
            withUnsafeBytes(of: &le) { data.replaceSubrange(offset..<(offset + 2), with: $0) }
        }

        writeASCII("RIFF", at: 0)
        writeU32(UInt32(data.count - 8), at: 4)
        writeASCII("WAVEfmt ", at: 8)
        writeU32(16, at: 16)
        writeU16(1, at: 20)
        writeU16(1, at: 22)
        writeU32(UInt32(rate), at: 24)
        writeU32(UInt32(rate * 2), at: 28)
        writeU16(2, at: 32)
        writeU16(16, at: 34)
        writeASCII("data", at: 36)
        writeU32(UInt32(frames * 2), at: 40)

        data.withUnsafeMutableBytes { raw in
            let samples = raw.baseAddress!.advanced(by: 44).assumingMemoryBound(to: Int16.self)
            for i in 0..<frames {
                let t = Double(i) / rate
                let fade = min(1.0, Double(frames - 1 - i) / (rate * 0.14))
                let s: Double
                switch pack {
                case .bowl:
                    let atk = 1.0 - exp(-t / 0.018)
                    let f0 = 293.66 // Warm D4 Tibetan bowl fundamental
                    let p1 = sin(2 * .pi * f0 * t) * exp(-t / 0.92)
                    let beat = 1.0 + 0.14 * sin(2 * .pi * 1.35 * t)
                    let p2 = 0.28 * beat * sin(2 * .pi * (f0 * 2.756) * t) * exp(-t / 0.56)
                    let p3 = 0.09 * sin(2 * .pi * (f0 * 5.404) * t) * exp(-t / 0.28)
                    s = 0.62 * atk * (p1 + p2 + p3)
                case .bell:
                    func chime(_ dt: Double, _ freq: Double, _ dec: Double) -> Double {
                        guard dt >= 0 else { return 0 }
                        let atk = 1.0 - exp(-dt / 0.007)
                        let w = 2 * .pi * freq * dt
                        let body = sin(w) + 0.24 * sin(w * 2.004) * exp(-dt / 0.22) + 0.08 * sin(w * 3.012) * exp(-dt / 0.11)
                        return atk * body * exp(-dt / dec)
                    }
                    s = 0.46 * chime(t, 523.25, 0.34) + 0.38 * chime(t - 0.17, 783.99, 0.42)
                case .wood:
                    func tap(_ dt: Double, _ freq: Double) -> Double {
                        guard dt >= 0 else { return 0 }
                        let atk = 1.0 - exp(-dt / 0.0025)
                        let sweep = freq * (0.74 + 0.26 * exp(-dt / 0.032))
                        let w = 2 * .pi * sweep * dt
                        return atk * (sin(w) + 0.22 * sin(w * 2.15) * exp(-dt / 0.025)) * exp(-dt / 0.075)
                    }
                    s = 0.58 * tap(t, 330) + 0.44 * tap(t - 0.22, 294)
                case .classic:
                    func classicNote(_ dt: Double, _ freq: Double, _ dec: Double) -> Double {
                        guard dt >= 0 else { return 0 }
                        let atk = 1.0 - exp(-dt / 0.006)
                        let w = 2 * .pi * freq * dt
                        let bell = sin(w) + 0.18 * sin(w * 2.003) * exp(-dt / 0.15) + 0.06 * sin(w * 3.01) * exp(-dt / 0.075)
                        return atk * bell * exp(-dt / dec)
                    }
                    s = 0.55 * classicNote(t, 587.33, 0.18) + 0.42 * classicNote(t - 0.19, 880, 0.225)
                }
                let clamped = max(-0.98, min(0.98, s * fade))
                samples[i] = Int16((clamped * 32767.0).rounded()).littleEndian
            }
        }
        return data
    }
}
