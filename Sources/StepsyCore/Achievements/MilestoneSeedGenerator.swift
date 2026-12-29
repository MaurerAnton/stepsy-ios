// SPDX-License-Identifier: GPL-3.0-only
// Achievements/MilestoneSeedGenerator.swift - Deterministic/seeded generator matching MockData.kt.

import Foundation

public enum WalkEffort: String, CaseIterable, Sendable {
    case beginner
    case average
    case heavy

    public var label: String {
        switch self {
        case .beginner: return "Beginner"
        case .average: return "Average"
        case .heavy: return "Heavy walker"
        }
    }
}

public enum WalkFocus: String, CaseIterable, Sendable {
    case balanced
    case night
    case morning
    case afternoon
    case evening

    public var label: String {
        switch self {
        case .balanced: return "Balanced"
        case .night: return "Night"
        case .morning: return "Morning"
        case .afternoon: return "Afternoon"
        case .evening: return "Evening"
        }
    }
}

/// Deterministic SplitMix64 PRNG so seed generation is reproducible in tests.
public struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    public mutating func nextInt(in range: Range<Int>) -> Int {
        let span = UInt64(max(1, range.upperBound - range.lowerBound))
        return range.lowerBound + Int(next() % span)
    }

    public mutating func nextInt(in range: ClosedRange<Int>) -> Int {
        nextInt(in: range.lowerBound..<(range.upperBound + 1))
    }

    public mutating func nextBool() -> Bool {
        (next() & 1) == 1
    }

    public mutating func nextFloat() -> Float {
        Float(next() >> 40) / Float(1 << 24)
    }
}

public enum MilestoneSeedGenerator {
    public static func generateAndStore(
        database: StepDatabaseProtocol,
        preferences: AppPreferences,
        days: Int,
        hourly: Bool,
        effort: WalkEffort,
        focus: WalkFocus,
        now: Date = Date(),
        seed: UInt64 = 0x5354455053593031
    ) -> Int {
        var rng = SeededGenerator(seed: seed)
        let todayDate = StepFormatters.startOfDayUTC(now)
        let today = StepFormatters.dateString(from: todayDate)
        let cal = Calendar(identifier: .gregorian)
        let nowComps = cal.dateComponents([.hour, .minute], from: now)
        let nowMinute = (nowComps.hour ?? 12) * 60 + (nowComps.minute ?? 0)

        var history: [(String, Int)] = []
        var slots: [String: [Int]] = [:]
        var adjustments: [(String, Int, Int)] = []
        var todaySteps = 0
        var factor: Float = 1.0

        for offset in -days...0 {
            let date = StepFormatters.addDays(todayDate, offset)
            let dateStr = StepFormatters.dateString(from: date)
            let isToday = dateStr == today
            let dow = StepFormatters.utcDayOfWeek(date)
            let weekend = dow == .saturday || dow == .sunday
            let total = Int(Float(daySteps(effort: effort, weekend: weekend, rng: &rng)) * factor)
            let jitter = 0.9 + rng.nextFloat() * 0.25
            factor = min(1.5, max(0.6, factor * jitter))

            if !hourly {
                history.append((dateStr, total))
                if isToday { todaySteps = total }
                continue
            }

            var daySlots = [Int](repeating: 0, count: StepsDatabase.slotCount)
            let sleepMinute: Int
            switch focus {
            case .morning: sleepMinute = rng.nextInt(in: 1320...1380)
            case .afternoon: sleepMinute = rng.nextInt(in: 1320...1420)
            case .evening: sleepMinute = rng.nextInt(in: 1360...1439)
            default: sleepMinute = rng.nextInt(in: 1290...1439)
            }

            let wakeMinute: Int
            switch focus {
            case .night: wakeMinute = 0
            case .morning: wakeMinute = rng.nextInt(in: 270...360)
            case .afternoon: wakeMinute = rng.nextInt(in: 450...600)
            case .evening: wakeMinute = rng.nextInt(in: 480...570)
            case .balanced: wakeMinute = rng.nextInt(in: 330...480)
            }

            let startMinute: Int
            var untimed = 0
            if focus == .night {
                startMinute = 0
            } else {
                let lateStart = !isToday && rng.nextInt(in: 0..<100) < 12
                if lateStart {
                    startMinute = rng.nextInt(in: 540...660)
                    untimed = total * rng.nextInt(in: 8..<16) / 100
                } else if isToday {
                    startMinute = 0
                } else {
                    startMinute = wakeMinute
                }
            }

            let tracked = max(0, total - untimed)
            let endMinute = isToday ? min(nowMinute, 1439) : sleepMinute
            distribute(
                tracked: tracked,
                startSlot: startMinute / StepsDatabase.slotMinutes,
                endSlot: endMinute / StepsDatabase.slotMinutes,
                slots: &daySlots,
                focus: focus,
                rng: &rng
            )

            var dayAdjust = 0
            if !isToday && total >= 1500 && rng.nextInt(in: 0..<100) < 8 {
                let magnitude = min(rng.nextInt(in: 100...1500), total / 7)
                let delta = rng.nextBool() ? -magnitude : magnitude
                let minute = rng.nextBool() ? 1440 : rng.nextInt(in: wakeMinute...min(sleepMinute, 1439))
                adjustments.append((dateStr, minute, delta))
                dayAdjust += delta
            }

            let storedTotal = isToday ? daySlots.reduce(0, +) : total + dayAdjust
            history.append((dateStr, storedTotal))
            if isToday { todaySteps = storedTotal }
            if daySlots.contains(where: { $0 > 0 }) {
                slots[dateStr] = daySlots
            }
        }

        database.clearAllAndInsert(entries: history, slots: slots, adjustments: adjustments)
        preferences.steps = todaySteps
        preferences.date = today
        let total = Int64(clamping: database.getSumSteps("2000-01-01", "9999-12-31"))
        preferences.lastNotifiedMilestone = StepFormatters.milestones.last(where: { $0 <= total }) ?? 0
        preferences.baseTotalSteps = max(0, total - Int64(todaySteps))
        return todaySteps
    }

    private static func daySteps(effort: WalkEffort, weekend: Bool, rng: inout SeededGenerator) -> Int {
        let roll = rng.nextInt(in: 0..<100)
        switch effort {
        case .beginner:
            if roll < (weekend ? 10 : 20) { return rng.nextInt(in: 100...900) }
            if roll < 93 { return rng.nextInt(in: 2000...6000) }
            if roll < 99 { return rng.nextInt(in: 5000...9000) }
            return rng.nextInt(in: 10000...14000)
        case .average:
            if roll < (weekend ? 8 : 15) { return rng.nextInt(in: 100...900) }
            if roll < (weekend ? 55 : 90) { return rng.nextInt(in: 3000...9500) }
            if roll < (weekend ? 97 : 98) { return rng.nextInt(in: 8000...12000) }
            return rng.nextInt(in: 12000...18000)
        case .heavy:
            if roll < (weekend ? 6 : 10) { return rng.nextInt(in: 100...900) }
            if roll < (weekend ? 45 : 75) { return rng.nextInt(in: 6000...11000) }
            if roll < (weekend ? 95 : 98) { return rng.nextInt(in: 10000...16000) }
            return rng.nextInt(in: 16000...28000)
        }
    }

    private static func distribute(
        tracked: Int,
        startSlot: Int,
        endSlot: Int,
        slots: inout [Int],
        focus: WalkFocus,
        rng: inout SeededGenerator
    ) {
        guard endSlot >= startSlot else { return }
        let count = endSlot - startSlot + 1
        var candidates = (0..<count).map { slotWeight(slot: startSlot + $0, focus: focus, rng: &rng) }
        if candidates.reduce(0, +) == 0 { candidates[count - 1] = 1 }

        var weights = [Int](repeating: 0, count: count)
        let bursts = min(4, max(1, tracked / 2500))
        for _ in 0..<bursts {
            let index = pickWeighted(weights: candidates, rng: &rng)
            if index < 0 { continue }
            let length = rng.nextInt(in: 1..<3)
            for i in index..<min(index + length, count) {
                weights[i] += rng.nextInt(in: 80...160)
            }
            candidates[index] = 0
        }
        for i in weights.indices where weights[i] == 0 && rng.nextInt(in: 0..<100) < 20 {
            weights[i] = rng.nextInt(in: 1..<6)
        }

        let weightSum = max(1, weights.reduce(0, +))
        var previous = 0
        var cumulative = 0
        for i in 0..<count {
            cumulative += weights[i]
            let bound = Int(Int64(tracked) * Int64(cumulative) / Int64(weightSum))
            slots[startSlot + i] = bound - previous
            previous = bound
        }
        slots[endSlot] += max(0, tracked - previous)
    }

    private static func pickWeighted(weights: [Int], rng: inout SeededGenerator) -> Int {
        let sum = weights.reduce(0, +)
        if sum <= 0 { return -1 }
        var roll = rng.nextInt(in: 0..<sum)
        for i in weights.indices {
            roll -= weights[i]
            if roll < 0 { return i }
        }
        return weights.count - 1
    }

    private static func slotWeight(slot: Int, focus: WalkFocus, rng: inout SeededGenerator) -> Int {
        switch focus {
        case .balanced:
            switch rng.nextInt(in: 0..<12) {
            case 0: return rng.nextInt(in: 20...60)
            case 1: return 0
            default: return rng.nextInt(in: 1...16)
            }
        case .night:
            if slot <= 4 || slot >= 22 { return rng.nextInt(in: 25...64) }
            if slot <= 5 || slot == 21 { return rng.nextInt(in: 8...20) }
            return rng.nextInt(in: 1...6)
        case .morning:
            if (5...12).contains(slot) { return rng.nextInt(in: 25...64) }
            if slot <= 4 || slot == 13 { return rng.nextInt(in: 8...20) }
            return rng.nextInt(in: 1...6)
        case .afternoon:
            if (12...18).contains(slot) { return rng.nextInt(in: 25...64) }
            if slot == 11 || slot == 19 { return rng.nextInt(in: 8...20) }
            return rng.nextInt(in: 1...6)
        case .evening:
            if (18...23).contains(slot) { return rng.nextInt(in: 25...64) }
            if (16...17).contains(slot) { return rng.nextInt(in: 8...20) }
            return rng.nextInt(in: 1...6)
        }
    }
}
