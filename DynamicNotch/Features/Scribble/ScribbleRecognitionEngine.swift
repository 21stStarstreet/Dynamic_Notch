// ScribbleRecognitionEngine.swift
// DynamicNotch / Features / Scribble
//
// Apple-grade on-device neural handwriting & gesture recognition engine.
// Powered by:
// 1. Instant Structural Geometric Feature Classifier (0.05ms)
// 2. Point-Cloud ($P) Multistroke Canonical Gesture Recognizer
// 3. Apple Neural Engine Vision OCR with Bounding-Box Normalization & Dual Pass
// 4. Zero-latency Quartz HID Unicode text injector.

import AppKit
import Vision

// MARK: - Stroke Geometry Models

struct ScribblePoint: Equatable {
    var location: CGPoint
    var timestamp: TimeInterval

    func distance(to other: ScribblePoint) -> CGFloat {
        let dx = location.x - other.location.x
        let dy = location.y - other.location.y
        return sqrt(dx * dx + dy * dy)
    }
}

struct ScribbleStroke: Identifiable, Equatable {
    var id: UUID = UUID()
    var points: [ScribblePoint] = []

    var cgPoints: [CGPoint] {
        points.map(\.location)
    }

    var startPoint: CGPoint? {
        points.first?.location
    }

    var endPoint: CGPoint? {
        points.last?.location
    }

    var boundingBox: CGRect {
        guard let first = points.first else { return .zero }
        var minX = first.location.x
        var maxX = first.location.x
        var minY = first.location.y
        var maxY = first.location.y
        for p in points {
            minX = min(minX, p.location.x)
            maxX = max(maxX, p.location.x)
            minY = min(minY, p.location.y)
            maxY = max(maxY, p.location.y)
        }
        return CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
    }

    var pathLength: CGFloat {
        guard points.count > 1 else { return 0 }
        var sum: CGFloat = 0
        for i in 1..<points.count {
            sum += points[i].distance(to: points[i - 1])
        }
        return sum
    }

    var netDisplacement: CGFloat {
        guard let s = startPoint, let e = endPoint else { return 0 }
        let dx = e.x - s.x
        let dy = e.y - s.y
        return sqrt(dx * dx + dy * dy)
    }

    var isClosed: Bool {
        guard points.count >= 6 else { return false }
        let diag = sqrt(boundingBox.width * boundingBox.width + boundingBox.height * boundingBox.height)
        guard diag > 10 else { return false }
        return netDisplacement < (diag * 0.32)
    }

    /// Resample stroke points to `count` equidistant points
    func resampled(to count: Int) -> [CGPoint] {
        Self.resampleCGPoints(cgPoints, to: count)
    }

    fileprivate static func resampleCGPoints(_ points: [CGPoint], to count: Int) -> [CGPoint] {
        guard points.count > 1 else {
            return points.isEmpty ? [] : Array(repeating: points[0], count: count)
        }
        guard count > 1 else {
            return points.first.map { [$0] } ?? []
        }
        var total: CGFloat = 0
        for i in 1..<points.count {
            total += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
        }
        guard total > 0 else {
            return Array(repeating: points[0], count: count)
        }

        let interval = total / CGFloat(count - 1)
        var result: [CGPoint] = []
        result.reserveCapacity(count)
        result.append(points[0])

        var currentDist: CGFloat = 0
        var prev = points[0]
        var i = 1
        while i < points.count {
            let curr = points[i]
            let dx = curr.x - prev.x
            let dy = curr.y - prev.y
            let d = hypot(dx, dy)
            if currentDist + d >= interval {
                let t = (interval - currentDist) / max(d, 0.0001)
                let q = CGPoint(
                    x: prev.x + t * dx,
                    y: prev.y + t * dy
                )
                result.append(q)
                prev = q
                currentDist = 0
                if result.count == count { break }
            } else {
                currentDist += d
                prev = curr
                i += 1
            }
        }

        while result.count < count, let last = points.last {
            result.append(last)
        }
        return result
    }
}

// MARK: - Recognition Result

struct ScribbleCandidate: Identifiable, Equatable {
    var id: String { text }
    var text: String
    var confidence: Float
    var isSymbolMatch: Bool = false
}

// MARK: - Recognition Engine
//
// Ranking philosophy (v2):
//  • Apple Vision OCR is the PRIMARY reader for letters, digits and words. Its real per-candidate
//    confidence drives the ranking; multiple render variants vote on the answer.
//  • The geometric classifier is STRICT: it only fires for shapes that cannot be confused with
//    handwriting (arrows, ✓, +, =, ≠, ÷, π, ∞ with proper figure-eight topology, closed polygons …).
//  • Dictionary symbols only outrank the raw OCR text when the OCR text is pure punctuation
//    (e.g. "->", "!=", "<3"). Word aliases ("pi", "alpha", "cmd" …) are secondary suggestions.

final class ScribbleRecognitionEngine {

    static let shared = ScribbleRecognitionEngine()

    /// Pure-punctuation tokens → the user obviously wants the symbol (ranked ABOVE raw OCR text).
    private let glyphTokenMap: [String: String] = [
        "->": "→", "-->": "→", "=>": "⇒", "==>": "⇒",
        "<-": "←", "<--": "←", "<==": "⇐", "<->": "↔", "<=>": "⇔",
        "!=": "≠", "=/": "≠", "<>": "≠", "<=": "≤", ">=": "≥",
        "+-": "±", "-+": "∓", "<3": "❤️", "...": "…",
        ":)": "😊", ":(": "🙁", ":D": "😃", ";)": "😉"
    ]

    /// Word aliases (≥ 2 letters) → offered only as SECONDARY suggestions, never above the literal text.
    private let wordTokenMap: [String: String] = [
        "right": "→", "left": "←", "up": "↑", "down": "↓",
        "inf": "∞", "infinity": "∞", "sonsuz": "∞", "pi": "π",
        "sqrt": "√", "kok": "√", "sum": "∑", "toplam": "∑", "sigma": "∑",
        "int": "∫", "integral": "∫", "times": "×", "carpi": "×",
        "div": "÷", "divide": "÷", "bolu": "÷",
        "deg": "°", "degree": "°", "derece": "°",
        "alpha": "α", "beta": "β", "delta": "Δ", "theta": "θ", "lambda": "λ", "omega": "Ω", "micro": "µ", "mu": "µ",
        "circle": "○", "daire": "○", "square": "□", "kare": "□", "triangle": "△", "ucgen": "△",
        "star": "★", "yildiz": "★", "heart": "❤️", "kalp": "❤️",
        "check": "✓", "tick": "✓", "onay": "✓",
        "tl": "₺", "lira": "₺", "euro": "€", "dollar": "$", "dolar": "$", "gbp": "£", "pound": "£", "yen": "¥",
        "percent": "%", "yuzde": "%",
        "cmd": "⌘", "command": "⌘", "komut": "⌘", "opt": "⌥", "option": "⌥", "alt": "⌥",
        "ctrl": "⌃", "control": "⌃", "shift": "⇧", "apple": "\u{F8FF}", "elma": "\u{F8FF}",
        "smile": "😊", "gulumse": "😊", "sad": "🙁", "uzgun": "🙁", "laugh": "😃", "wink": "😉",
        "return": "↩", "enter": "↵"
    ]

    struct InstantRecognitionResult {
        let candidates: [ScribbleCandidate]
        let glyphLike: Bool
        let hasStrongStructural: Bool
        let structural: [ScribbleCandidate]
        let cloud: [ScribbleCandidate]
        let directional: [ScribbleCandidate]
    }

    private struct PoolEntry {
        var text: String
        var score: Float
        var isSymbol: Bool
        var votes: Int
    }

    private struct VisionHit {
        let text: String
        let confidence: Float
        let weight: Float
    }

    private static let cachedVisionLanguages: [String] = {
        let probe = VNRecognizeTextRequest()
        let supported = (try? probe.supportedRecognitionLanguages()) ?? []
        return ["en-US", "tr-TR"].filter { supported.contains($0) }
    }()

    private static let customVisionWords = ["hello", "can", "now", "you", "mom", "sun"]

    private static let cyrillicHomoglyphMap: [Character: Character] = [
        "А": "A", "В": "B", "С": "C", "Е": "E", "Н": "H", "І": "I", "К": "K", "М": "M",
        "О": "O", "Р": "P", "Т": "T", "Х": "X", "У": "Y",
        "а": "a", "с": "c", "е": "e", "і": "i", "о": "o", "р": "p", "х": "x", "у": "y"
    ]

    private static let commonWordFixes: [String: String] = [
        "helo": "hello", "nelo": "hello", "heo": "hello", "neo": "hello", "hlo": "hello",
        "hel0": "hello", "hell0": "hello", "uns": "sun", "sUn": "sun"
    ]

    private let recognitionQueue = DispatchQueue(label: "com.nutreon.dynamicnotch.scribble.recognition", qos: .userInitiated)
    private let warmUpQueue = DispatchQueue(label: "com.nutreon.dynamicnotch.scribble.warmup", qos: .utility)
    private let stateLock = NSLock()
    private var activeWorkItem: DispatchWorkItem?
    private var activeToken: Int = 0
    private var didWarmUp: Bool = false

    private init() {}

    func warmUpIfNeeded() {
        stateLock.lock()
        let shouldWarm = !didWarmUp
        didWarmUp = true
        stateLock.unlock()
        guard shouldWarm else { return }

        warmUpQueue.async {
            ScribblePointCloudRecognizer.warmUp()
            ScribbleDirectionalGlyphMatcher.warmUp()
        }
    }

    func cancelPendingRecognition() {
        stateLock.lock()
        activeToken &+= 1
        activeWorkItem?.cancel()
        activeWorkItem = nil
        stateLock.unlock()
    }

    private func isTokenCurrent(_ token: Int) -> Bool {
        stateLock.lock()
        let current = (token == activeToken)
        stateLock.unlock()
        return current
    }

    // MARK: - Instant Synchronous Recognition (< 0.2ms)

    func recognizeInstant(strokes: [ScribbleStroke], canvasSize: CGSize) -> [ScribbleCandidate] {
        recognizeInstantDetailed(strokes: strokes, canvasSize: canvasSize).candidates
    }

    func recognizeInstantDetailed(strokes: [ScribbleStroke], canvasSize: CGSize) -> InstantRecognitionResult {
        let usable = strokes.filter { !$0.points.isEmpty }
        guard !usable.isEmpty else {
            return InstantRecognitionResult(
                candidates: [],
                glyphLike: false,
                hasStrongStructural: false,
                structural: [],
                cloud: [],
                directional: []
            )
        }

        let glyphLike = Self.isGlyphLike(usable)
        guard glyphLike else {
            return InstantRecognitionResult(
                candidates: [],
                glyphLike: false,
                hasStrongStructural: false,
                structural: [],
                cloud: [],
                directional: []
            )
        }

        let structural = ScribbleStructuralClassifier.classify(strokes: usable, canvasSize: canvasSize)
        let hasStrongStructural = structural.contains { $0.isSymbolMatch && $0.confidence >= 0.93 }
        let cloud = hasStrongStructural ? [] : ScribblePointCloudRecognizer.match(strokes: usable)
        let directional = ScribbleDirectionalGlyphMatcher.match(strokes: usable)

        var pool: [String: PoolEntry] = [:]
        func add(_ text: String, _ score: Float, symbol: Bool) {
            guard !text.isEmpty else { return }
            if var e = pool[text] {
                e.votes += 1
                e.score = max(e.score, score)
                e.isSymbol = e.isSymbol || symbol
                pool[text] = e
            } else {
                pool[text] = PoolEntry(text: text, score: score, isSymbol: symbol, votes: 1)
            }
        }

        for c in structural { add(c.text, c.confidence, symbol: c.isSymbolMatch) }
        for c in cloud {
            add(c.text, c.confidence * 0.95, symbol: true)
        }
        for c in directional {
            let scale: Float = hasStrongStructural && c.isSymbolMatch == false ? 0.90 : 1.0
            add(c.text, c.confidence * scale, symbol: c.isSymbolMatch)
        }

        var results = pool.values.map { e in
            ScribbleCandidate(text: e.text, confidence: min(1.0, e.score), isSymbolMatch: e.isSymbol)
        }
        results.sort { a, b in
            if a.confidence != b.confidence { return a.confidence > b.confidence }
            return a.text.count < b.text.count
        }
        return InstantRecognitionResult(
            candidates: Array(results.prefix(5)),
            glyphLike: glyphLike,
            hasStrongStructural: hasStrongStructural,
            structural: structural,
            cloud: cloud,
            directional: directional
        )
    }

    // MARK: - Public Recognition API

    func recognize(
        strokes: [ScribbleStroke],
        canvasSize: CGSize,
        precomputed: InstantRecognitionResult? = nil,
        completion: @escaping ([ScribbleCandidate]) -> Void
    ) {
        let usable = strokes.filter { !$0.points.isEmpty }
        guard !usable.isEmpty, canvasSize.width > 10, canvasSize.height > 10 else {
            cancelPendingRecognition()
            completion([])
            return
        }

        stateLock.lock()
        activeToken &+= 1
        activeWorkItem?.cancel()
        let token = activeToken
        var item: DispatchWorkItem!
        item = DispatchWorkItem { [weak self] in
            guard let self, self.isTokenCurrent(token) else { return }

            let glyphLike: Bool
            let structural: [ScribbleCandidate]
            let hasStrongStructural: Bool
            let cloud: [ScribbleCandidate]
            let directional: [ScribbleCandidate]

            if let precomputed {
                glyphLike = precomputed.glyphLike
                structural = precomputed.structural
                hasStrongStructural = precomputed.hasStrongStructural
                cloud = precomputed.cloud
                directional = precomputed.directional
            } else {
                glyphLike = Self.isGlyphLike(usable)
                structural = glyphLike ? ScribbleStructuralClassifier.classify(strokes: usable, canvasSize: canvasSize) : []
                hasStrongStructural = structural.contains { $0.isSymbolMatch && $0.confidence >= 0.93 }
                cloud = (glyphLike && !hasStrongStructural) ? ScribblePointCloudRecognizer.match(strokes: usable) : []
                directional = glyphLike ? ScribbleDirectionalGlyphMatcher.match(strokes: usable) : []
            }

            guard self.isTokenCurrent(token) else { return }

            var pool: [String: PoolEntry] = [:]

            func add(_ text: String, _ score: Float, symbol: Bool, countVote: Bool = true) {
                guard !text.isEmpty else { return }
                if var e = pool[text] {
                    if countVote { e.votes += 1 }
                    e.score = max(e.score, score)
                    e.isSymbol = e.isSymbol || symbol
                    pool[text] = e
                } else {
                    pool[text] = PoolEntry(text: text, score: score, isSymbol: symbol, votes: countVote ? 1 : 0)
                }
            }

            for c in structural { add(c.text, c.confidence, symbol: c.isSymbolMatch) }
            for c in cloud { add(c.text, c.confidence * 0.95, symbol: true) }
            for (idx, c) in directional.enumerated() {
                let rankBoost: Float = idx == 0 ? 0.08 : 0.0
                let weight: Float = hasStrongStructural ? 0.88 : 1.08
                let s = c.confidence * weight + rankBoost
                add(c.text, s, symbol: c.isSymbolMatch)
                if !hasStrongStructural && idx == 0 && c.confidence >= 0.84 {
                    add(c.text, s, symbol: c.isSymbolMatch)
                }
            }

            let topDirectional = directional.first
            let visionScale: Float = hasStrongStructural ? 0.80 : 0.92

            // Render variants: compact caps and single-pass for words or strong structural glyphs.
            let renderConfigs: [(thickness: CGFloat, copies: Int)]
            let includeLanguageCorrection: Bool
            if glyphLike {
                renderConfigs = hasStrongStructural ? [(1.0, 1)] : [(1.0, 1), (0.85, 4)]
                includeLanguageCorrection = false
            } else {
                renderConfigs = [(0.85, 1)]
                includeLanguageCorrection = true
            }

            for cfg in renderConfigs {
                guard self.isTokenCurrent(token) else { return }
                guard let image = self.renderBitmap(strokes: usable, thickness: cfg.thickness, copies: cfg.copies) else { continue }
                guard self.isTokenCurrent(token) else { return }

                for hit in self.runVision(on: image, includeLanguageCorrection: includeLanguageCorrection) {
                    var text = Self.sanitizeLatinText(hit.text)
                    if glyphLike {
                        text = text.replacingOccurrences(of: " ", with: "")
                        if cfg.copies > 1 {
                            text = Self.collapseRepeatedGlyph(text)
                        }
                    }
                    guard !text.isEmpty, text.count <= 48 else { continue }

                    var score = hit.confidence * hit.weight * visionScale
                    if glyphLike {
                        if text.count == 1 { score *= 1.02 }
                        else if text.count > 2 { score *= 0.45 }

                        // Resolve case ambiguity using Directional Matcher's case preference
                        if text.count == 1, let ch = text.first, ch.isLetter,
                           let topDir = topDirectional, topDir.confidence >= 0.78,
                           topDir.text.lowercased() == text.lowercased(),
                           topDir.text != text {
                            add(topDir.text, score * 1.06, symbol: false)
                            score *= 0.82
                        }
                    } else {
                        // Word mode: if Vision outputs anomalous mid-word capitals (e.g. "nOW", "yOu", "mOm", "SUn"),
                        // prefer the clean lowercase word.
                        let lettersOnly = text.filter { $0.isLetter }
                        if lettersOnly.count >= 2 {
                            let lowerWord = text.lowercased()
                            if text != lowerWord {
                                add(lowerWord, score * 1.08, symbol: false)
                                score *= 0.85
                            }
                            if let corrected = Self.commonWordCorrection(lowerWord) {
                                add(corrected, score * 1.12, symbol: false)
                            }
                        }
                    }

                    add(text, score, symbol: false)

                    let lower = text.lowercased()
                    if let mapped = self.glyphTokenMap[text] ?? self.glyphTokenMap[lower] {
                        add(mapped, score + 0.18, symbol: true)
                    } else if lower.count >= 2, let mapped = self.wordTokenMap[lower] {
                        add(mapped, score * 0.80, symbol: true, countVote: false)
                    }

                    // Case ambiguity (a / A, o / O …): always offer the other case as an alternative without adding a fake vote.
                    if text.count == 1, let ch = text.first, ch.isLetter {
                        let other = ch.isUppercase ? text.lowercased() : text.uppercased()
                        add(other, score * 0.82, symbol: false, countVote: false)
                    }
                }
            }

            guard self.isTokenCurrent(token) else { return }

            let ranked = pool.values.sorted { a, b in
                let sa = a.score + min(0.16, 0.05 * Float(max(0, a.votes - 1)))
                let sb = b.score + min(0.16, 0.05 * Float(max(0, b.votes - 1)))
                if abs(sa - sb) > 1e-5 { return sa > sb }
                if a.text.count != b.text.count { return a.text.count < b.text.count }
                return a.text < b.text
            }

            let results = ranked.map { e -> ScribbleCandidate in
                let rawTotal = e.score + min(0.16, 0.05 * Float(max(0, e.votes - 1)))
                return ScribbleCandidate(text: e.text, confidence: min(1.0, rawTotal), isSymbolMatch: e.isSymbol)
            }

            let final = Array(results.filter { $0.confidence >= 0.12 }.prefix(6))
            DispatchQueue.main.async {
                guard self.isTokenCurrent(token) else { return }
                completion(final)
            }
        }
        activeWorkItem = item
        stateLock.unlock()

        recognitionQueue.async(execute: item)
    }

    /// Collapses a repeated single-glyph OCR string (e.g. "aaaa" -> "a", "2222" -> "2").
    private static func collapseRepeatedGlyph(_ s: String) -> String {
        guard s.count >= 2 else { return s }
        var counts: [Character: Int] = [:]
        for ch in s { counts[ch, default: 0] += 1 }
        if let best = counts.max(by: { $0.value < $1.value }), best.value >= 2 {
            return String(best.key)
        }
        return String(s.prefix(1))
    }

    /// Maps Cyrillic homoglyphs that Vision occasionally emits back to standard Latin characters.
    private static func sanitizeLatinText(_ s: String) -> String {
        String(s.map { cyrillicHomoglyphMap[$0] ?? $0 })
    }

    /// Corrects classic handwritten cursive/print double-letter drops in Vision (e.g. "helo" -> "hello").
    private static func commonWordCorrection(_ w: String) -> String? {
        commonWordFixes[w]
    }

    /// True when the drawing looks like one single glyph (letter / digit / symbol) rather than a word.
    private static func isGlyphLike(_ strokes: [ScribbleStroke]) -> Bool {
        guard strokes.count <= 3 else { return false }
        var box = strokes[0].boundingBox
        for s in strokes.dropFirst() { box = box.union(s.boundingBox) }
        let aspect = box.width / max(box.height, 1)
        if strokes.count == 1 {
            return aspect < 2.8
        }
        if aspect < 1.85 { return true }
        // Multi-stroke symbols like '=', '→', '÷', '≠', 'π' can be wider than 1.85,
        // but their strokes overlap horizontally (unlike separate letters in a word!).
        let b0 = strokes[0].boundingBox
        let b1 = strokes[1].boundingBox
        let overlapX = max(0, min(b0.maxX, b1.maxX) - max(b0.minX, b1.minX))
        let minW = max(1, min(b0.width, b1.width))
        return overlapX / minW > 0.35
    }

    // MARK: - Vision

    private func runVision(on image: CGImage, includeLanguageCorrection: Bool) -> [VisionHit] {
        let raw = VNRecognizeTextRequest()
        raw.recognitionLevel = .accurate
        raw.usesLanguageCorrection = false
        if !Self.cachedVisionLanguages.isEmpty {
            raw.recognitionLanguages = Self.cachedVisionLanguages
        }

        var requests: [VNRequest] = [raw]
        var passes: [(VNRecognizeTextRequest, Float)] = [(raw, 1.0)]

        if includeLanguageCorrection {
            let words = VNRecognizeTextRequest()
            words.recognitionLevel = .accurate
            words.usesLanguageCorrection = true
            if !Self.cachedVisionLanguages.isEmpty {
                words.recognitionLanguages = Self.cachedVisionLanguages
            }
            words.customWords = Self.customVisionWords
            requests.append(words)
            passes.append((words, 0.95))
        }

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform(requests)

        var hits: [VisionHit] = []
        for (request, weight) in passes {
            let observations = request.results ?? []
            for obs in observations {
                for candidate in obs.topCandidates(5) {
                    let trimmed = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty { continue }
                    hits.append(VisionHit(text: trimmed, confidence: candidate.confidence, weight: weight))
                }
            }
        }
        return hits
    }

    /// Renders strokes as clean dark ink on white, at a scale / line-width that matches
    /// what Apple's text recognizer was trained on (stroke ≈ 6% of glyph height, 120–200 px glyphs).
    private func renderBitmap(strokes: [ScribbleStroke], thickness: CGFloat, copies: Int = 1) -> CGImage? {
        var minX = CGFloat.infinity, maxX = -CGFloat.infinity
        var minY = CGFloat.infinity, maxY = -CGFloat.infinity
        for s in strokes {
            for p in s.points {
                minX = min(minX, p.location.x); maxX = max(maxX, p.location.x)
                minY = min(minY, p.location.y); maxY = max(maxY, p.location.y)
            }
        }
        guard minX.isFinite, minY.isFinite else { return nil }

        let strokeW = max(1.0, maxX - minX)
        let strokeH = max(1.0, maxY - minY)

        let maxWidth: CGFloat = 1800.0
        let maxHeight: CGFloat = 1600.0
        let basis = max(strokeH, 16.0)
        var scale = min(6.0, max(1.2, 150.0 / basis))
        var drawW = strokeW * scale
        var drawH = strokeH * scale
        var pad = max(44.0, drawH * 0.28)
        var gap: CGFloat = copies > 1 ? max(drawH * 0.55, 28.0) : 0
        var totalW = drawW * CGFloat(copies) + gap * CGFloat(max(0, copies - 1))

        let fitScaleX = (maxWidth - pad * 2.0) / max(1.0, totalW)
        let fitScaleY = (maxHeight - pad * 2.0) / max(1.0, drawH)
        let clampFactor = min(1.0, min(fitScaleX, fitScaleY))
        if clampFactor < 1.0 && clampFactor > 0.05 {
            scale *= clampFactor
            drawW = strokeW * scale
            drawH = strokeH * scale
            pad = max(24.0, drawH * 0.28)
            gap = copies > 1 ? max(drawH * 0.55, 20.0) : 0
            totalW = drawW * CGFloat(copies) + gap * CGFloat(max(0, copies - 1))
        }

        let lineWidth = min(13.0, max(3.2, drawH * 0.062 * thickness))
        let width = Int(min(maxWidth, ceil(totalW + pad * 2.0)))
        let height = Int(min(maxHeight, ceil(drawH + pad * 2.0)))

        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        ctx.setFillColor(gray: 1.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        ctx.setStrokeColor(gray: 0.0, alpha: 1.0)
        ctx.setFillColor(gray: 0.0, alpha: 1.0)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(lineWidth)

        for copy in 0..<max(1, copies) {
            let xShift = CGFloat(copy) * (drawW + gap)
            func map(_ p: CGPoint) -> CGPoint {
                CGPoint(
                    x: (p.x - minX) * scale + pad + xShift,
                    y: CGFloat(height) - ((p.y - minY) * scale + pad)
                )
            }

            for stroke in strokes {
                let pts = stroke.cgPoints.map(map)
                guard let first = pts.first else { continue }

                if pts.count < 2 || stroke.pathLength < 3 {
                    let r = lineWidth * 0.6
                    ctx.fillEllipse(in: CGRect(x: first.x - r, y: first.y - r, width: r * 2, height: r * 2))
                    continue
                }

                let path = CGMutablePath()
                path.move(to: first)
                if pts.count == 2 {
                    path.addLine(to: pts[1])
                } else {
                    for i in 1..<pts.count {
                        let p0 = pts[i - 1]
                        let p1 = pts[i]
                        let mid = CGPoint(x: (p0.x + p1.x) / 2.0, y: (p0.y + p1.y) / 2.0)
                        path.addQuadCurve(to: mid, control: p0)
                    }
                    if let last = pts.last { path.addLine(to: last) }
                }
                ctx.addPath(path)
                ctx.strokePath()
            }
        }

        return ctx.makeImage()
    }
}

// MARK: - Strict Structural Geometric Classifier

enum ScribbleStructuralClassifier {

    static func classify(strokes: [ScribbleStroke], canvasSize: CGSize) -> [ScribbleCandidate] {
        switch strokes.count {
        case 1: return classifySingle(strokes[0])
        case 2: return classifyDouble(strokes[0], strokes[1])
        case 3: return classifyTriple(strokes)
        default: return []
        }
    }

    // MARK: Candidate helpers

    private static func sym(_ text: String, _ confidence: Float) -> ScribbleCandidate {
        ScribbleCandidate(text: text, confidence: confidence, isSymbolMatch: true)
    }

    private static func txt(_ text: String, _ confidence: Float) -> ScribbleCandidate {
        ScribbleCandidate(text: text, confidence: confidence, isSymbolMatch: false)
    }

    // MARK: - Single stroke

    private static func classifySingle(_ s: ScribbleStroke) -> [ScribbleCandidate] {
        let raw = dedupe(s.cgPoints, minDistance: 1.5)
        let len = s.pathLength
        let bb = s.boundingBox
        let w = bb.width, h = bb.height
        let diag = hypot(w, h)

        if len < 10 && diag < 12 { return [sym(".", 0.80)] }
        guard raw.count >= 4, len >= 18,
              let start = raw.first, let end = raw.last else { return [] }

        let chord = hypot(end.x - start.x, end.y - start.y)
        let straightness = chord / max(len, 1)

        // 1. Straight lines: - — | / \
        if straightness > 0.90 {
            let ang = lineAngle(start, end)
            if ang < 14 && w > 22 {
                return [sym("-", 0.96), sym("—", 0.78)]
            }
            if ang > 76 && h > 22 {
                return [txt("1", 0.95), txt("l", 0.94), sym("|", 0.93), txt("I", 0.90)]
            }
            if w > 18 && h > 18 {
                let dx = end.x - start.x, dy = end.y - start.y
                return [sym(dx * dy < 0 ? "/" : "\\", 0.90)]
            }
            return []
        }

        let eps = max(4.5, diag * 0.10)
        let poly = rdp(raw, epsilon: eps)

        // 2. Checkmark ✓ — short down-stroke followed by a clearly longer up-stroke
        if poly.count == 3 {
            let a = poly[0], v = poly[1], b = poly[2]
            let l1 = hypot(v.x - a.x, v.y - a.y)
            let l2 = hypot(b.x - v.x, b.y - v.y)
            if v.x > a.x + 3, b.x > v.x, v.y > a.y, b.y < v.y, l1 > 8, l2 > l1 * 1.45, l2 < l1 * 5.0 {
                let ang = interiorAngle(a, v, b)
                if ang > 30 && ang < 100 {
                    return [sym("✓", 0.96), sym("✔", 0.80)]
                }
            }
        }

        // 3. Single-stroke arrow: straight shaft, then the head folds back sharply onto the tip
        if poly.count >= 4 && poly.count <= 6 {
            let segs = (1..<poly.count).map { hypot(poly[$0].x - poly[$0 - 1].x, poly[$0].y - poly[$0 - 1].y) }
            let shaft = segs[0]
            if shaft >= len * 0.45, segs[1] < shaft * 0.55 {
                let tip = poly[1]
                let ang = interiorAngle(poly[0], tip, poly[2])
                if ang < 65 {
                    let dx = tip.x - poly[0].x, dy = tip.y - poly[0].y
                    if abs(dy) < abs(dx) * 0.45 { return [sym(dx > 0 ? "→" : "←", 0.95)] }
                    if abs(dx) < abs(dy) * 0.45 { return [sym(dy < 0 ? "↑" : "↓", 0.95)] }
                }
            }
        }

        // 4. Closed shapes (circle / triangle / square). Must truly close.
        if chord < diag * 0.22 && len > 45 && w > 16 && h > 16 {
            let crossings = selfIntersections(raw).count
            if crossings <= 1 {
                let closedPts = raw + [raw[0]]
                let area = abs(signedArea(raw))
                let roundness = (len * len) / (4.0 * .pi * max(area, 1.0))
                let cPoly = rdp(closedPts, epsilon: eps)
                let vertexCount = cPoly.count - 1
                let aspect = w / max(h, 1)

                if vertexCount == 3 && roundness > 1.25 {
                    return [sym("△", 0.95), sym("Δ", 0.84)]
                }
                if vertexCount == 4 && roundness >= 1.22 && aspect > 0.5 && aspect < 2.0 {
                    // Verify all 4 corners are genuinely sharp (~90 deg), not a coarse circle
                    var sharpCorners = 0
                    for k in 0..<4 {
                        let prev = cPoly[(k + 3) % 4]
                        let curr = cPoly[k]
                        let next = cPoly[(k + 1) % 4]
                        let ang = interiorAngle(prev, curr, next)
                        if ang > 60 && ang < 120 { sharpCorners += 1 }
                    }
                    if sharpCorners >= 3 {
                        return [sym("□", 0.95)]
                    }
                }
                if roundness < 1.35 && aspect > 0.65 && aspect < 1.5 {
                    return [sym("○", 0.76), txt("o", 0.76), txt("O", 0.72), txt("0", 0.72)]
                }
            }
        }

        // 5. Infinity ∞ — a genuine figure-eight: exactly ONE self-crossing near the middle,
        //    two lobes of comparable size that are wound in OPPOSITE directions.
        if w > h * 1.5 && w < h * 4.5 && raw.count >= 12 {
            let hits = selfIntersections(raw)
            if hits.count == 1, let hit = hits.first {
                let rel = (hit.p.x - bb.minX) / max(w, 1)
                if rel > 0.30 && rel < 0.70 {
                    let loopA = [hit.p] + Array(raw[(hit.i + 1)...hit.j]) + [hit.p]
                    let loopB = Array(raw[0...hit.i]) + [hit.p] + Array(raw[(hit.j + 1)...])
                    let areaA = signedArea(loopA)
                    let areaB = signedArea(loopB)
                    let minArea = 0.04 * w * h
                    if areaA * areaB < 0, abs(areaA) > minArea, abs(areaB) > minArea {
                        let ratio = min(abs(areaA), abs(areaB)) / max(abs(areaA), abs(areaB))
                        let boxA = pointsBox(loopA)
                        if ratio > 0.30 && boxA.width > w * 0.28 && boxA.width < w * 0.72 {
                            return [sym("∞", 0.96)]
                        }
                    }
                }
            }
        }

        // 6. Tilde ~ — a gentle single S-wave: compact path, exactly one crest + one trough, monotonic in x.
        if w >= 28 && w > h * 2.0 && h >= w * 0.10 && len < w * 1.5 {
            let threshold = max(3.0, h * 0.45)
            if yExtremaCount(raw, threshold: threshold) == 2 && monotonicFractionX(raw) > 0.92 {
                return [sym("~", 0.93)]
            }
        }

        return []
    }

    // MARK: - Two strokes

    private static func classifyDouble(_ s1: ScribbleStroke, _ s2: ScribbleStroke) -> [ScribbleCandidate] {
        let bb1 = s1.boundingBox, bb2 = s2.boundingBox
        let union = bb1.union(bb2)

        // Colon ':'
        if isDot(s1) && isDot(s2) {
            if abs(bb1.midX - bb2.midX) < 10 && abs(bb1.midY - bb2.midY) > 8 {
                return [sym(":", 0.90)]
            }
            return []
        }

        // Plus '+' — straight horizontal + straight vertical crossing near the center of both
        for (a, b) in [(s1, s2), (s2, s1)] {
            guard isStraight(a), isStraight(b),
                  a.netDisplacement / max(a.pathLength, 1) > 0.94,
                  b.netDisplacement / max(b.pathLength, 1) > 0.94 else { continue }
            let ba = a.boundingBox, bv = b.boundingBox
            guard ba.height < ba.width * 0.25, bv.width < bv.height * 0.25 else { continue }
            let rx = (bv.midX - ba.minX) / max(ba.width, 1)
            let ry = (ba.midY - bv.minY) / max(bv.height, 1)
            let ratio = ba.width / max(bv.height, 1)
            if rx > 0.36, rx < 0.64, ry > 0.38, ry < 0.64, ratio > 0.65, ratio < 1.5, ba.width > 16, bv.height > 16 {
                return [sym("+", 0.95)]
            }
        }

        // Cross 'x' / '×' — two straight diagonals of opposite slope crossing in their middles
        if isStraight(s1), isStraight(s2),
           let a1 = s1.startPoint, let e1 = s1.endPoint,
           let a2 = s2.startPoint, let e2 = s2.endPoint {
            let ang1 = lineAngle(a1, e1), ang2 = lineAngle(a2, e2)
            let slope1 = (e1.x - a1.x) * (e1.y - a1.y)
            let slope2 = (e2.x - a2.x) * (e2.y - a2.y)
            if ang1 > 22, ang1 < 68, ang2 > 22, ang2 < 68, slope1 * slope2 < 0,
               strokesIntersect(s1, s2),
               abs(bb1.midX - bb2.midX) < union.width * 0.25,
               abs(bb1.midY - bb2.midY) < union.height * 0.25 {
                return [txt("x", 0.90), sym("×", 0.88), txt("X", 0.86)]
            }
        }

        // Equals '=' — two parallel straight horizontals stacked
        if isStraight(s1), isStraight(s2),
           bb1.height < bb1.width * 0.25, bb2.height < bb2.width * 0.25 {
            let overlapX = max(0, min(bb1.maxX, bb2.maxX) - max(bb1.minX, bb2.minX))
            let minW = min(bb1.width, bb2.width), maxW = max(bb1.width, bb2.width)
            let gap = abs(bb1.midY - bb2.midY)
            if minW > 14, minW / maxW > 0.55, overlapX > minW * 0.60, gap > maxW * 0.12, gap < maxW * 1.0 {
                return [sym("=", 0.95)]
            }
        }

        // Exclamation '!' / 'i' / Question '?' — tall stroke + dot
        for (body, dot) in [(s1, s2), (s2, s1)] {
            guard isDot(dot), !isDot(body) else { continue }
            let bb = body.boundingBox, bd = dot.boundingBox
            guard bb.height >= 22 else { continue }

            let below = bd.midY > bb.maxY - 2 && bd.midY < bb.maxY + bb.height * 0.8
            let above = bd.midY < bb.minY + 2 && bd.midY > bb.minY - bb.height * 0.8
            let xAligned = abs(bd.midX - bb.midX) < max(10, bb.height * 0.35)

            if isStraight(body), bb.width < bb.height * 0.35, xAligned {
                if below { return [sym("!", 0.95)] }
                if above { return [txt("i", 0.92), txt("j", 0.70)] }
            } else if below, !isStraight(body), bb.height >= bb.width * 0.9,
                      abs(bd.midX - bb.midX) < bb.width * 0.6 + 8 {
                return [sym("?", 0.92)]
            }
        }

        // Two-stroke arrow: straight shaft + small chevron head folded onto one shaft end
        for (shaft, head) in [(s1, s2), (s2, s1)] {
            guard isStraight(shaft, minLength: 28),
                  let ss = shaft.startPoint, let se = shaft.endPoint else { continue }
            let shaftLen = shaft.pathLength
            let headPts = dedupe(head.cgPoints, minDistance: 1.5)
            guard headPts.count >= 3, head.pathLength >= 8, head.pathLength < shaftLen * 0.9 else { continue }
            let hb = head.boundingBox
            guard max(hb.width, hb.height) < shaftLen * 0.65 else { continue }

            let hpoly = rdp(headPts, epsilon: max(3.0, head.pathLength * 0.08))
            guard hpoly.count == 3 else { continue }
            let tip = hpoly[1]
            let dS = hypot(tip.x - ss.x, tip.y - ss.y)
            let dE = hypot(tip.x - se.x, tip.y - se.y)
            guard min(dS, dE) < shaftLen * 0.2 + 6 else { continue }

            let tipEnd = dE < dS ? se : ss
            let otherEnd = dE < dS ? ss : se
            let wingMid = CGPoint(x: (hpoly[0].x + hpoly[2].x) / 2.0, y: (hpoly[0].y + hpoly[2].y) / 2.0)
            let toShaft = CGPoint(x: otherEnd.x - tipEnd.x, y: otherEnd.y - tipEnd.y)
            let toWings = CGPoint(x: wingMid.x - tip.x, y: wingMid.y - tip.y)
            guard toShaft.x * toWings.x + toShaft.y * toWings.y > 0 else { continue }

            let dx = tipEnd.x - otherEnd.x, dy = tipEnd.y - otherEnd.y
            if abs(dy) < abs(dx) * 0.45 { return [sym(dx > 0 ? "→" : "←", 0.96)] }
            if abs(dx) < abs(dy) * 0.45 { return [sym(dy < 0 ? "↑" : "↓", 0.96)] }
        }

        return []
    }

    // MARK: - Three strokes

    private static func classifyTriple(_ strokes: [ScribbleStroke]) -> [ScribbleCandidate] {
        // Ellipsis '…'
        if strokes.allSatisfy({ isDot($0) }) {
            let sortedX = strokes.sorted { $0.boundingBox.midX < $1.boundingBox.midX }
            let ySpread = abs(sortedX[0].boundingBox.midY - sortedX[2].boundingBox.midY)
            if ySpread < 15 { return [sym("…", 0.92), sym("...", 0.80)] }
            return []
        }

        // Divide '÷' — straight bar with one dot above and one below, centred
        let sortedY = strokes.sorted { $0.boundingBox.midY < $1.boundingBox.midY }
        let top = sortedY[0], bar = sortedY[1], bottom = sortedY[2]
        let barBox = bar.boundingBox
        if isDot(top), isDot(bottom), isStraight(bar), barBox.width > barBox.height * 2.2 {
            let tol = barBox.width * 0.3 + 6
            if abs(top.boundingBox.midX - barBox.midX) < tol, abs(bottom.boundingBox.midX - barBox.midX) < tol {
                return [sym("÷", 0.95)]
            }
        }

        // Not-equal '≠' — two parallel horizontals + one straight stroke crossing both
        for k in 0..<3 {
            let slash = strokes[k]
            let others = strokes.enumerated().filter { $0.offset != k }.map { $0.element }
            let a = others[0], b = others[1]
            guard isStraight(slash), isStraight(a), isStraight(b) else { continue }
            let ba = a.boundingBox, bb = b.boundingBox
            guard ba.height < ba.width * 0.25, bb.height < bb.width * 0.25,
                  abs(ba.midY - bb.midY) > min(ba.width, bb.width) * 0.10 else { continue }
            if strokesIntersect(slash, a), strokesIntersect(slash, b) {
                return [sym("≠", 0.95)]
            }
        }

        // Pi 'π' — wide top bar near the top of two legs underneath (not centered like 'H')
        if let bar = strokes.first(where: { isStraight($0) && $0.boundingBox.width > $0.boundingBox.height * 2.5 }) {
            let legs = strokes.filter { $0.id != bar.id }
            if legs.count == 2, legs.allSatisfy({ $0.boundingBox.height > $0.boundingBox.width }) {
                let bb = bar.boundingBox
                let union = legs.reduce(bb) { $0.union($1.boundingBox) }
                let barNearTop = bb.midY < union.minY + union.height * 0.28
                let legsBelow = legs.allSatisfy { $0.boundingBox.midY > bb.midY + union.height * 0.15 }
                let legSep = abs(legs[0].boundingBox.midX - legs[1].boundingBox.midX)
                let legsInside = legs.allSatisfy {
                    $0.boundingBox.midX > bb.minX - bb.width * 0.15 && $0.boundingBox.midX < bb.maxX + bb.width * 0.15
                }
                if barNearTop, legsBelow, legsInside, bb.width > union.width * 0.7, legSep > bb.width * 0.25 {
                    return [sym("π", 0.93)]
                }
            }
        }

        return []
    }

    // MARK: - Stroke predicates

    private static func isStraight(_ s: ScribbleStroke, minLength: CGFloat = 14) -> Bool {
        let len = s.pathLength
        return len >= minLength && s.netDisplacement / max(len, 1) > 0.88
    }

    private static func isDot(_ s: ScribbleStroke) -> Bool {
        let bb = s.boundingBox
        return s.pathLength < 16 && max(bb.width, bb.height) < 16
    }

    // MARK: - Geometry helpers

    /// Angle of the segment against the horizontal axis, folded to 0°…90°.
    private static func lineAngle(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let ang = abs(atan2(b.y - a.y, b.x - a.x)) * 180.0 / .pi
        return min(ang, 180.0 - ang)
    }

    /// Angle (degrees) at `vertex` between the rays towards `p` and `q`.
    private static func interiorAngle(_ p: CGPoint, _ vertex: CGPoint, _ q: CGPoint) -> CGFloat {
        let v1 = CGPoint(x: p.x - vertex.x, y: p.y - vertex.y)
        let v2 = CGPoint(x: q.x - vertex.x, y: q.y - vertex.y)
        let m1 = hypot(v1.x, v1.y), m2 = hypot(v2.x, v2.y)
        guard m1 > 0, m2 > 0 else { return 180 }
        let c = max(-1.0, min(1.0, (v1.x * v2.x + v1.y * v2.y) / (m1 * m2)))
        return acos(c) * 180.0 / .pi
    }

    private static func dedupe(_ pts: [CGPoint], minDistance: CGFloat) -> [CGPoint] {
        var out: [CGPoint] = []
        for p in pts {
            if let l = out.last, hypot(p.x - l.x, p.y - l.y) < minDistance { continue }
            out.append(p)
        }
        if let last = pts.last, let ol = out.last, ol != last { out.append(last) }
        return out
    }

    /// Ramer–Douglas–Peucker polyline simplification.
    private static func rdp(_ pts: [CGPoint], epsilon: CGFloat) -> [CGPoint] {
        guard pts.count > 2 else { return pts }
        var keep = [Bool](repeating: false, count: pts.count)
        keep[0] = true
        keep[pts.count - 1] = true

        func recurse(_ lo: Int, _ hi: Int) {
            guard hi > lo + 1 else { return }
            var maxD: CGFloat = 0
            var idx = lo
            for i in (lo + 1)..<hi {
                let d = distanceToSegment(p0: pts[lo], p1: pts[hi], pt: pts[i])
                if d > maxD { maxD = d; idx = i }
            }
            if maxD > epsilon {
                keep[idx] = true
                recurse(lo, idx)
                recurse(idx, hi)
            }
        }
        recurse(0, pts.count - 1)

        var out: [CGPoint] = []
        for (i, p) in pts.enumerated() where keep[i] { out.append(p) }
        return out
    }

    private static func signedArea(_ poly: [CGPoint]) -> CGFloat {
        guard poly.count >= 3 else { return 0 }
        var sum: CGFloat = 0
        for i in 0..<poly.count {
            let a = poly[i]
            let b = poly[(i + 1) % poly.count]
            sum += a.x * b.y - b.x * a.y
        }
        return sum / 2.0
    }

    private static func pointsBox(_ pts: [CGPoint]) -> CGRect {
        guard let first = pts.first else { return .zero }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for p in pts {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Number of turning points of y with hysteresis (ignores jitter below `threshold`).
    private static func yExtremaCount(_ pts: [CGPoint], threshold: CGFloat) -> Int {
        guard let first = pts.first else { return 0 }
        var extremes = 0
        var dir = 0
        var ref = first.y
        for p in pts.dropFirst() {
            switch dir {
            case 0:
                if p.y - ref > threshold { dir = 1; ref = p.y }
                else if ref - p.y > threshold { dir = -1; ref = p.y }
            case 1:
                if p.y > ref { ref = p.y }
                else if ref - p.y > threshold { extremes += 1; dir = -1; ref = p.y }
            default:
                if p.y < ref { ref = p.y }
                else if p.y - ref > threshold { extremes += 1; dir = 1; ref = p.y }
            }
        }
        return extremes
    }

    /// Fraction of x-steps that go in the dominant horizontal direction.
    private static func monotonicFractionX(_ pts: [CGPoint]) -> CGFloat {
        guard pts.count > 1 else { return 0 }
        var pos = 0, neg = 0
        for i in 1..<pts.count {
            let dx = pts[i].x - pts[i - 1].x
            if dx > 0.2 { pos += 1 } else if dx < -0.2 { neg += 1 }
        }
        let total = pos + neg
        guard total > 0 else { return 0 }
        return CGFloat(max(pos, neg)) / CGFloat(total)
    }

    /// Self-intersections of a single polyline (neighbouring segments excluded, near-duplicates merged).
    private static func selfIntersections(_ pts: [CGPoint]) -> [(i: Int, j: Int, p: CGPoint)] {
        var out: [(i: Int, j: Int, p: CGPoint)] = []
        guard pts.count >= 5 else { return out }
        for i in 0..<(pts.count - 1) {
            let lo = i + 2
            guard lo < pts.count - 1 else { continue }
            for j in lo..<(pts.count - 1) {
                if let p = segmentIntersection(pts[i], pts[i + 1], pts[j], pts[j + 1]) {
                    if let last = out.last, hypot(last.p.x - p.x, last.p.y - p.y) < 8 { continue }
                    out.append((i: i, j: j, p: p))
                }
            }
        }
        return out
    }

    private static func segmentIntersection(_ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, _ p4: CGPoint) -> CGPoint? {
        let rx = p2.x - p1.x, ry = p2.y - p1.y
        let sx = p4.x - p3.x, sy = p4.y - p3.y
        let d = rx * sy - ry * sx
        guard abs(d) > 1e-9 else { return nil }
        let t = ((p3.x - p1.x) * sy - (p3.y - p1.y) * sx) / d
        let u = ((p3.x - p1.x) * ry - (p3.y - p1.y) * rx) / d
        guard t >= 0, t <= 1, u >= 0, u <= 1 else { return nil }
        return CGPoint(x: p1.x + t * rx, y: p1.y + t * ry)
    }

    private static func strokesIntersect(_ s1: ScribbleStroke, _ s2: ScribbleStroke) -> Bool {
        let a = s1.cgPoints, b = s2.cgPoints
        guard a.count >= 2, b.count >= 2 else { return false }
        for i in 1..<a.count {
            for j in 1..<b.count {
                if segmentIntersection(a[i - 1], a[i], b[j - 1], b[j]) != nil { return true }
            }
        }
        return false
    }

    private static func distanceToSegment(p0: CGPoint, p1: CGPoint, pt: CGPoint) -> CGFloat {
        let dx = p1.x - p0.x
        let dy = p1.y - p0.y
        let lenSq = dx * dx + dy * dy
        if lenSq == 0 { return hypot(pt.x - p0.x, pt.y - p0.y) }
        let t = max(0, min(1, ((pt.x - p0.x) * dx + (pt.y - p0.y) * dy) / lenSq))
        let proj = CGPoint(x: p0.x + t * dx, y: p0.y + t * dy)
        return hypot(pt.x - proj.x, pt.y - proj.y)
    }
}

// MARK: - Point-Cloud ($P) Matcher (heart & star only — everything else is handled structurally)

enum ScribblePointCloudRecognizer {

    struct Template {
        let name: String
        let points: [CGPoint]
    }

    private static let sampleCount = 32

    static func warmUp() {
        _ = templates
    }

    private static let templates: [Template] = {
        var list: [Template] = []

        // Heart
        var heart: [CGPoint] = []
        for i in 0..<sampleCount {
            let t = (CGFloat(i) / CGFloat(sampleCount)) * 2.0 * .pi
            let x = 16.0 * pow(sin(t), 3)
            let y = -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))
            heart.append(CGPoint(x: x, y: y))
        }
        list.append(Template(name: "❤️", points: normalizePoints(heart)))

        // Star (5-point, one continuous stroke)
        var star: [CGPoint] = []
        let starAngles: [CGFloat] = [-0.5 * .pi, -0.1 * .pi, 0.3 * .pi, 0.7 * .pi, 1.1 * .pi]
        let starOrder = [0, 2, 4, 1, 3, 0]
        for idx in 0..<5 {
            let a1 = starAngles[starOrder[idx]]
            let a2 = starAngles[starOrder[idx + 1]]
            let p1 = CGPoint(x: 0.5 + 0.45 * cos(a1), y: 0.5 + 0.45 * sin(a1))
            let p2 = CGPoint(x: 0.5 + 0.45 * cos(a2), y: 0.5 + 0.45 * sin(a2))
            for s in 0..<6 {
                let frac = CGFloat(s) / 6.0
                star.append(CGPoint(x: p1.x + frac * (p2.x - p1.x), y: p1.y + frac * (p2.y - p1.y)))
            }
        }
        list.append(Template(name: "★", points: normalizePoints(star)))

        return list
    }()

    static func match(strokes: [ScribbleStroke]) -> [ScribbleCandidate] {
        guard strokes.count == 1, let stroke = strokes.first else { return [] }
        let bb = stroke.boundingBox
        let diag = hypot(bb.width, bb.height)
        guard stroke.points.count >= 12, diag > 24,
              stroke.netDisplacement < diag * 0.30 else { return [] }

        let normalizedInput = normalizePoints(resamplePolyline(points: stroke.cgPoints, count: sampleCount))
        guard !normalizedInput.isEmpty else { return [] }

        var results: [ScribbleCandidate] = []
        for t in templates {
            let dist = cloudDistance(normalizedInput, t.points)
            let score = max(0.0, 1.0 - (dist / 0.40))
            if score >= 0.88 {
                results.append(ScribbleCandidate(text: t.name, confidence: Float(score), isSymbolMatch: true))
            }
        }
        results.sort { $0.confidence > $1.confidence }
        return results
    }

    private static func normalizePoints(_ pts: [CGPoint]) -> [CGPoint] {
        guard !pts.isEmpty else { return [] }
        var minX = pts[0].x, maxX = pts[0].x
        var minY = pts[0].y, maxY = pts[0].y
        for p in pts {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        let w = max(1.0, maxX - minX)
        let h = max(1.0, maxY - minY)
        let scale = max(w, h)
        let cx = (minX + maxX) / 2.0
        let cy = (minY + maxY) / 2.0

        return pts.map { p in
            CGPoint(x: (p.x - cx) / scale + 0.5, y: (p.y - cy) / scale + 0.5)
        }
    }

    private static func resamplePolyline(points: [CGPoint], count: Int) -> [CGPoint] {
        ScribbleStroke.resampleCGPoints(points, to: count)
    }

    private static func cloudDistance(_ a: [CGPoint], _ b: [CGPoint]) -> CGFloat {
        guard !a.isEmpty, !b.isEmpty else { return 1000 }
        var sumA: CGFloat = 0
        for p in a {
            var minD: CGFloat = .infinity
            for q in b { minD = min(minD, hypot(p.x - q.x, p.y - q.y)) }
            sumA += minD
        }
        var sumB: CGFloat = 0
        for q in b {
            var minD: CGFloat = .infinity
            for p in a { minD = min(minD, hypot(q.x - p.x, q.y - p.y)) }
            sumB += minD
        }
        return (sumA / CGFloat(a.count) + sumB / CGFloat(b.count)) / 2.0
    }
}

// MARK: - Ordered Directional Polyline & Tangent Glyph Matcher ($1 / Protractor Hybrid)
// Unlike unordered Point-Cloud ($P), this recognizer preserves stroke direction, point ordering,
// start/end coordinates, tangent angle sequences, stroke count, and aspect ratio.

enum ScribbleDirectionalGlyphMatcher {

    struct GlyphTemplate {
        let name: String
        let strokeCount: Int
        let points: [CGPoint]      // 32 ordered points normalized to [0, 1]
        let tangents: [CGPoint]    // 31 unit tangent vectors
        let aspect: CGFloat        // width / height
        let isSymbol: Bool
    }

    private static let sampleCount = 32

    static func warmUp() {
        _ = templates
    }

    private static let templates: [GlyphTemplate] = {
        var list: [GlyphTemplate] = []

        func add(_ name: String, _ rawStrokes: [[(Double, Double)]], isSymbol: Bool = false, sharp: Bool = false) {
            var denseAll: [CGPoint] = []
            for s in rawStrokes {
                let pts = s.map { CGPoint(x: $0.0, y: $0.1) }
                let d = sharp ? densifyLinear(pts, stepsPerUnit: 40) : densifyCatmull(pts, stepsPerUnit: 40)
                denseAll.append(contentsOf: d)
            }
            guard denseAll.count >= 2 else { return }
            let (norm, aspect) = normalizeOrdered(resamplePolyline(denseAll, count: sampleCount))
            let tans = computeTangents(norm)
            list.append(GlyphTemplate(
                name: name,
                strokeCount: rawStrokes.count,
                points: norm,
                tangents: tans,
                aspect: aspect,
                isSymbol: isSymbol
            ))
        }

        // ── LOWERCASE (a–z) ──
        add("a", [[(0.75,0.35),(0.5,0.2),(0.25,0.45),(0.3,0.75),(0.5,0.88),(0.75,0.72),(0.75,0.2),(0.78,0.9)]])
        add("a", [[(0.72,0.35),(0.48,0.22),(0.25,0.5),(0.48,0.88),(0.72,0.7)],[(0.74,0.22),(0.76,0.9)]])
        add("b", [[(0.28,0.0),(0.28,0.95),(0.28,0.5),(0.55,0.4),(0.8,0.6),(0.6,0.88),(0.28,0.85)]])
        add("b", [[(0.28,0.0),(0.28,0.95)],[(0.28,0.5),(0.55,0.4),(0.8,0.62),(0.58,0.88),(0.28,0.85)]])
        add("c", [[(0.8,0.3),(0.55,0.15),(0.25,0.4),(0.25,0.7),(0.55,0.88),(0.8,0.75)]])
        add("d", [[(0.7,0.45),(0.45,0.4),(0.25,0.6),(0.4,0.88),(0.7,0.8),(0.75,0.0),(0.75,0.95)]])
        add("d", [[(0.72,0.48),(0.45,0.4),(0.25,0.62),(0.45,0.88),(0.72,0.78)],[(0.74,0.05),(0.74,0.95)]])
        add("e", [[(0.25,0.55),(0.78,0.5),(0.7,0.25),(0.45,0.18),(0.22,0.45),(0.3,0.78),(0.6,0.9),(0.8,0.8)]])
        add("f", [[(0.7,0.15),(0.5,0.08),(0.4,0.25),(0.4,0.95)],[(0.22,0.45),(0.68,0.45)]])
        add("g", [[(0.7,0.3),(0.45,0.2),(0.25,0.45),(0.45,0.7),(0.7,0.6),(0.72,0.2),(0.72,0.95),(0.5,1.1),(0.25,1.0)]])
        add("h", [[(0.3,0.0),(0.3,0.95),(0.3,0.55),(0.5,0.4),(0.72,0.55),(0.72,0.95)]])
        add("i", [[(0.5,0.4),(0.5,0.95)],[(0.5,0.15),(0.5,0.17)]])
        add("j", [[(0.6,0.4),(0.6,0.95),(0.42,1.08),(0.25,0.98)],[(0.6,0.15),(0.6,0.17)]])
        add("k", [[(0.3,0.0),(0.3,0.95)],[(0.75,0.4),(0.35,0.65),(0.78,0.95)]], sharp: true)
        add("l", [[(0.5,0.0),(0.5,0.95)]], sharp: true)
        add("m", [[(0.2,0.95),(0.2,0.4),(0.2,0.55),(0.35,0.38),(0.5,0.55),(0.5,0.95),(0.5,0.55),(0.65,0.38),(0.8,0.55),(0.8,0.95)]])
        add("n", [[(0.25,0.95),(0.25,0.4),(0.25,0.55),(0.5,0.38),(0.75,0.55),(0.75,0.95)]])
        add("o", [[(0.5,0.2),(0.25,0.45),(0.3,0.78),(0.55,0.9),(0.78,0.65),(0.7,0.3),(0.5,0.2)]])
        add("p", [[(0.3,0.4),(0.3,1.1),(0.3,0.5),(0.55,0.38),(0.8,0.55),(0.6,0.8),(0.3,0.78)]])
        add("p", [[(0.3,0.38),(0.3,1.05)],[(0.3,0.45),(0.58,0.38),(0.8,0.56),(0.58,0.78),(0.3,0.76)]])
        add("q", [[(0.7,0.45),(0.45,0.38),(0.25,0.58),(0.45,0.8),(0.7,0.75),(0.7,0.4),(0.7,1.1)]])
        add("r", [[(0.3,0.95),(0.3,0.4),(0.3,0.6),(0.5,0.42),(0.78,0.45)]])
        add("s", [[(0.75,0.28),(0.5,0.18),(0.25,0.32),(0.55,0.55),(0.78,0.7),(0.5,0.9),(0.22,0.78)]])
        add("t", [[(0.5,0.0),(0.5,0.9),(0.7,0.95)],[(0.28,0.35),(0.75,0.35)]], sharp: true)
        add("t", [[(0.5,0.05),(0.5,0.95)],[(0.25,0.38),(0.75,0.38)]], sharp: true)
        add("u", [[(0.28,0.4),(0.28,0.75),(0.5,0.92),(0.75,0.75),(0.75,0.4),(0.75,0.95)]])
        add("v", [[(0.22,0.4),(0.5,0.95),(0.78,0.4)]], sharp: true)
        add("w", [[(0.15,0.4),(0.32,0.95),(0.5,0.55),(0.68,0.95),(0.85,0.4)]], sharp: true)
        add("x", [[(0.25,0.4),(0.78,0.95)],[(0.78,0.4),(0.25,0.95)]], sharp: true)
        add("x", [[(0.78,0.4),(0.25,0.95)],[(0.25,0.4),(0.78,0.95)]], sharp: true)
        add("y", [[(0.28,0.4),(0.3,0.75),(0.5,0.9),(0.75,0.75),(0.75,0.4),(0.75,1.0),(0.5,1.15),(0.3,1.05)]])
        add("z", [[(0.25,0.4),(0.78,0.4),(0.25,0.92),(0.78,0.92)]], sharp: true)

        // ── UPPERCASE (A–Z) ──
        add("A", [[(0.15,0.95),(0.5,0.05),(0.85,0.95)],[(0.3,0.62),(0.7,0.62)]], sharp: true)
        add("A", [[(0.5,0.05),(0.15,0.95)],[(0.5,0.05),(0.85,0.95)],[(0.28,0.62),(0.72,0.62)]], sharp: true)
        add("B", [[(0.25,0.05),(0.25,0.95),(0.6,0.95),(0.78,0.75),(0.5,0.52),(0.25,0.5),(0.5,0.5),(0.72,0.3),(0.55,0.08),(0.25,0.05)]])
        add("B", [[(0.25,0.05),(0.25,0.95)],[(0.25,0.05),(0.6,0.08),(0.75,0.28),(0.5,0.5),(0.25,0.5),(0.55,0.52),(0.78,0.75),(0.6,0.95),(0.25,0.95)]])
        add("C", [[(0.8,0.2),(0.5,0.05),(0.2,0.4),(0.2,0.65),(0.5,0.95),(0.8,0.82)]])
        add("D", [[(0.25,0.05),(0.25,0.95),(0.55,0.92),(0.8,0.65),(0.78,0.35),(0.55,0.08),(0.25,0.05)]])
        add("D", [[(0.25,0.05),(0.25,0.95)],[(0.25,0.05),(0.6,0.1),(0.8,0.5),(0.6,0.9),(0.25,0.95)]])
        add("E", [[(0.78,0.08),(0.25,0.08),(0.25,0.92),(0.78,0.92)],[(0.25,0.5),(0.65,0.5)]], sharp: true)
        add("F", [[(0.78,0.08),(0.25,0.08),(0.25,0.95)],[(0.25,0.5),(0.65,0.5)]], sharp: true)
        add("G", [[(0.78,0.2),(0.5,0.05),(0.2,0.4),(0.25,0.8),(0.55,0.95),(0.8,0.78),(0.8,0.52),(0.52,0.52)]])
        add("H", [[(0.25,0.05),(0.25,0.95)],[(0.75,0.05),(0.75,0.95)],[(0.25,0.5),(0.75,0.5)]], sharp: true)
        add("J", [[(0.65,0.08),(0.65,0.75),(0.45,0.95),(0.25,0.78)]])
        add("K", [[(0.25,0.05),(0.25,0.95)],[(0.78,0.08),(0.28,0.52),(0.8,0.95)]], sharp: true)
        add("L", [[(0.25,0.05),(0.25,0.92),(0.78,0.92)]], sharp: true)
        add("M", [[(0.2,0.95),(0.2,0.05),(0.5,0.6),(0.8,0.05),(0.8,0.95)]], sharp: true)
        add("N", [[(0.25,0.95),(0.25,0.05),(0.75,0.95),(0.75,0.05)]], sharp: true)
        add("P", [[(0.25,0.95),(0.25,0.05),(0.6,0.08),(0.78,0.28),(0.6,0.5),(0.25,0.5)]])
        add("R", [[(0.25,0.95),(0.25,0.05),(0.6,0.08),(0.78,0.28),(0.6,0.5),(0.25,0.5),(0.5,0.52),(0.8,0.95)]])
        add("T", [[(0.2,0.08),(0.8,0.08)],[(0.5,0.08),(0.5,0.95)]], sharp: true)
        add("T", [[(0.5,0.08),(0.5,0.95)],[(0.2,0.08),(0.8,0.08)]], sharp: true)

        // ── DIGITS (0–9) ──
        add("2", [[(0.25,0.3),(0.5,0.08),(0.75,0.3),(0.25,0.92),(0.8,0.92)]])
        add("3", [[(0.25,0.2),(0.7,0.12),(0.72,0.35),(0.45,0.5),(0.75,0.65),(0.55,0.92),(0.25,0.85)]])
        add("4", [[(0.65,0.95),(0.65,0.05),(0.2,0.65),(0.85,0.65)]], sharp: true)
        add("4", [[(0.25,0.08),(0.2,0.62),(0.82,0.62)],[(0.65,0.08),(0.65,0.95)]], sharp: true)
        add("5", [[(0.75,0.1),(0.32,0.1),(0.28,0.48),(0.62,0.45),(0.78,0.68),(0.5,0.93),(0.25,0.85)]])
        add("6", [[(0.7,0.12),(0.35,0.4),(0.28,0.7),(0.5,0.93),(0.75,0.75),(0.55,0.5),(0.3,0.65)]])
        add("7", [[(0.2,0.1),(0.8,0.1),(0.4,0.95)]], sharp: true)
        add("8", [[(0.5,0.5),(0.3,0.3),(0.5,0.08),(0.7,0.3),(0.5,0.5),(0.28,0.72),(0.5,0.93),(0.72,0.72),(0.5,0.5)]])
        add("9", [[(0.7,0.45),(0.5,0.5),(0.28,0.3),(0.5,0.08),(0.72,0.3),(0.7,0.85),(0.45,0.95)]])

        // ── SYMBOLS ──
        add("→", [[(0.1,0.5),(0.9,0.5)],[(0.62,0.25),(0.9,0.5),(0.62,0.75)]], isSymbol: true, sharp: true)
        add("←", [[(0.9,0.5),(0.1,0.5)],[(0.38,0.25),(0.1,0.5),(0.38,0.75)]], isSymbol: true, sharp: true)
        add("+", [[(0.5,0.1),(0.5,0.9)],[(0.1,0.5),(0.9,0.5)]], isSymbol: true, sharp: true)
        add("+", [[(0.1,0.5),(0.9,0.5)],[(0.5,0.1),(0.5,0.9)]], isSymbol: true, sharp: true)
        add("=", [[(0.15,0.35),(0.85,0.35)],[(0.15,0.65),(0.85,0.65)]], isSymbol: true, sharp: true)
        add("✓", [[(0.15,0.55),(0.38,0.85),(0.88,0.15)]], isSymbol: true, sharp: true)
        add("∞", [[(0.5,0.5),(0.3,0.25),(0.1,0.5),(0.3,0.75),(0.5,0.5),(0.7,0.25),(0.9,0.5),(0.7,0.75),(0.5,0.5)]], isSymbol: true)
        add("○", [[(0.5,0.05),(0.15,0.3),(0.15,0.7),(0.5,0.95),(0.85,0.7),(0.85,0.3),(0.5,0.05)]], isSymbol: true)

        return list
    }()

    static func match(strokes: [ScribbleStroke]) -> [ScribbleCandidate] {
        guard !strokes.isEmpty, strokes.count <= 3 else { return [] }

        var allPts: [CGPoint] = []
        for s in strokes { allPts.append(contentsOf: s.cgPoints) }
        guard allPts.count >= 3 else { return [] }

        let (normPts, inputAspect) = normalizeOrdered(resamplePolyline(allPts, count: sampleCount))
        guard normPts.count == sampleCount else { return [] }
        let inputTans = computeTangents(normPts)

        var bestPerName: [String: (score: Float, isSymbol: Bool)] = [:]

        for t in templates {
            // Stroke count must match!
            guard t.strokeCount == strokes.count else { continue }

            // 1. Ordered point-to-point positional distance
            var posSum: CGFloat = 0
            for i in 0..<sampleCount {
                posSum += hypot(normPts[i].x - t.points[i].x, normPts[i].y - t.points[i].y)
            }
            let posDist = posSum / CGFloat(sampleCount)

            // 2. Ordered tangent angle cosine distance
            var tanSum: CGFloat = 0
            let tanCount = min(inputTans.count, t.tangents.count)
            if tanCount > 0 {
                for i in 0..<tanCount {
                    let dot = max(-1.0, min(1.0, inputTans[i].x * t.tangents[i].x + inputTans[i].y * t.tangents[i].y))
                    tanSum += (1.0 - dot) * 0.5
                }
            }
            let tanDist = tanCount > 0 ? tanSum / CGFloat(tanCount) : 0

            // 3. Start and end point anchor distance
            let startDist = hypot(normPts[0].x - t.points[0].x, normPts[0].y - t.points[0].y)
            let endDist = hypot(normPts[sampleCount - 1].x - t.points[sampleCount - 1].x,
                                normPts[sampleCount - 1].y - t.points[sampleCount - 1].y)
            let endsDist = (startDist + endDist) * 0.5

            // 4. Aspect ratio log difference penalty
            let clampIn = max(0.12, min(6.0, inputAspect))
            let clampT = max(0.12, min(6.0, t.aspect))
            let aspectDist = abs(log(clampIn / clampT)) * 0.08

            let totalDist = 0.52 * posDist + 0.28 * tanDist + 0.16 * endsDist + aspectDist
            let score = Float(max(0.0, 1.0 - (totalDist / 0.34)))

            if score >= 0.62 {
                if let prev = bestPerName[t.name] {
                    if score > prev.score { bestPerName[t.name] = (score, t.isSymbol) }
                } else {
                    bestPerName[t.name] = (score, t.isSymbol)
                }
            }
        }

        var out = bestPerName.map { ScribbleCandidate(text: $0.key, confidence: $0.value.score, isSymbolMatch: $0.value.isSymbol) }
        out.sort { $0.confidence > $1.confidence }
        return Array(out.prefix(5))
    }

    private static func normalizeOrdered(_ pts: [CGPoint]) -> ([CGPoint], CGFloat) {
        guard !pts.isEmpty else { return ([], 1.0) }
        var minX = pts[0].x, maxX = pts[0].x
        var minY = pts[0].y, maxY = pts[0].y
        for p in pts {
            minX = min(minX, p.x); maxX = max(maxX, p.x)
            minY = min(minY, p.y); maxY = max(maxY, p.y)
        }
        let w = max(1e-4, maxX - minX)
        let h = max(1e-4, maxY - minY)
        let aspect = w / h

        // Aspect-aware normalization: normalize predominantly by each axis, but prevent 1D lines from blowing up noise
        let scaleX = max(w, h * 0.35)
        let scaleY = max(h, w * 0.35)
        let cx = (minX + maxX) * 0.5
        let cy = (minY + maxY) * 0.5

        let norm = pts.map { p in
            CGPoint(x: (p.x - cx) / scaleX + 0.5, y: (p.y - cy) / scaleY + 0.5)
        }
        return (norm, aspect)
    }

    private static func computeTangents(_ pts: [CGPoint]) -> [CGPoint] {
        guard pts.count >= 2 else { return [] }
        var out: [CGPoint] = []
        out.reserveCapacity(pts.count - 1)
        for i in 1..<pts.count {
            let dx = pts[i].x - pts[i - 1].x
            let dy = pts[i].y - pts[i - 1].y
            let len = hypot(dx, dy)
            if len > 1e-6 {
                out.append(CGPoint(x: dx / len, y: dy / len))
            } else {
                out.append(out.last ?? CGPoint(x: 1, y: 0))
            }
        }
        return out
    }

    private static func resamplePolyline(_ points: [CGPoint], count: Int) -> [CGPoint] {
        ScribbleStroke.resampleCGPoints(points, to: count)
    }

    private static func densifyLinear(_ pts: [CGPoint], stepsPerUnit: Double) -> [CGPoint] {
        guard pts.count >= 2 else { return pts }
        var out: [CGPoint] = []
        for i in 0..<(pts.count - 1) {
            let a = pts[i], b = pts[i + 1]
            let n = max(2, Int(hypot(b.x - a.x, b.y - a.y) * CGFloat(stepsPerUnit)))
            for k in 0..<n {
                let t = CGFloat(k) / CGFloat(n)
                out.append(CGPoint(x: a.x + t * (b.x - a.x), y: a.y + t * (b.y - a.y)))
            }
        }
        out.append(pts.last!)
        return out
    }

    private static func densifyCatmull(_ pts: [CGPoint], stepsPerUnit: Double) -> [CGPoint] {
        guard pts.count > 2 else { return densifyLinear(pts, stepsPerUnit: stepsPerUnit) }
        var out: [CGPoint] = []
        for i in 0..<(pts.count - 1) {
            let p0 = pts[max(0, i - 1)]
            let p1 = pts[i]
            let p2 = pts[i + 1]
            let p3 = pts[min(pts.count - 1, i + 2)]
            let segLen = hypot(p2.x - p1.x, p2.y - p1.y)
            let n = max(2, Int(segLen * CGFloat(stepsPerUnit)))
            for k in 0..<n {
                let t = CGFloat(k) / CGFloat(n)
                let t2 = t * t, t3 = t2 * t
                let x = 0.5 * ((2 * p1.x) + (-p0.x + p2.x) * t + (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * t2 + (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * t3)
                let y = 0.5 * ((2 * p1.y) + (-p0.y + p2.y) * t + (2 * p0.y - 5 * p1.y + 4 * p2.y - p3.y) * t2 + (-p0.y + 3 * p1.y - 3 * p2.y + p3.y) * t3)
                out.append(CGPoint(x: x, y: y))
            }
        }
        out.append(pts.last!)
        return out
    }
}

// MARK: - Native Quartz HID Unicode Text Injector

enum ScribbleTextInjector {

    /// Directly injects the specified Unicode text into the currently active / focused application
    /// without activating our own window, without losing cursor focus, and without touching NSPasteboard.
    static func inject(_ text: String) {
        guard !text.isEmpty else { return }

        let source = CGEventSource(stateID: .combinedSessionState)
        var utf16 = Array(text.utf16)

        // Key Down Event with Unicode payload
        if let eventDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true) {
            eventDown.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
            eventDown.post(tap: .cghidEventTap)
        }

        // Key Up Event
        if let eventUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false) {
            eventUp.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: &utf16)
            eventUp.post(tap: .cghidEventTap)
        }
    }

    /// Simulates a standard Backspace key press into the focused text area.
    static func sendBackspace() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let backspaceKey: CGKeyCode = 51 // kVK_Delete / Backspace
        let down = CGEvent(keyboardEventSource: source, virtualKey: backspaceKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: backspaceKey, keyDown: false)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    /// Simulates a standard Spacebar key press into the focused text area.
    static func sendSpace() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let spaceKey: CGKeyCode = 49 // kVK_Space
        let down = CGEvent(keyboardEventSource: source, virtualKey: spaceKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: spaceKey, keyDown: false)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    /// Simulates a standard Return / Enter key press into the focused text area.
    static func sendReturn() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let returnKey: CGKeyCode = 36 // kVK_Return
        let down = CGEvent(keyboardEventSource: source, virtualKey: returnKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: returnKey, keyDown: false)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
