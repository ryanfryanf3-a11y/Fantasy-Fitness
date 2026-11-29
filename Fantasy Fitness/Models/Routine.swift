//
//  Routine.swift
//  Fantasy Fitness
//
//  The player's training routine: a cycle of days that the server turns into daily
//  quests (supabase/migrations/20261128000100_routines.sql). Weeks 1–3 run as written
//  and week 4 is a deload. Presets per class are in RoutinePresets.swift.
//

import Foundation

struct Routine: Equatable {
    /// The preset it started from; picking a different preset restarts the cycle.
    var presetID: String?
    var name: String
    var days: [RoutineDay]
    /// Local date (yyyy-MM-dd) of week 1, day 1. Nil until the server has saved it.
    var cycleStart: String?

    var trainingDays: Int { days.filter { !$0.isRest }.count }

    /// "4 days a week" for seven-day cycles, "8 workouts every 14 days" otherwise.
    var frequency: String {
        if days.count == 7 {
            return "\(trainingDays) \(trainingDays == 1 ? "day" : "days") a week"
        }
        return "\(trainingDays) \(trainingDays == 1 ? "workout" : "workouts") every \(days.count) days"
    }
}

struct RoutineDay: Identifiable, Equatable {
    var id = UUID()
    var name: String
    var isRest = false
    var exercises: [RoutineExercise] = []

    static func rest(_ name: String = "Rest at the Inn") -> RoutineDay {
        RoutineDay(name: name, isRest: true)
    }

    var summary: String {
        if isRest { return "Rest · sleep 7+ hours" }
        return exercises.map(\.name).formatted(.list(type: .and))
    }
}

struct RoutineExercise: Identifiable, Equatable {
    enum Kind: String, CaseIterable {
        /// Sets × reps, optionally at a weight. Bodyweight moves are lifts at 0 lb.
        case lift
        /// Cardio distance in km.
        case distance
        /// Cardio time in minutes.
        case duration
    }

    var id = UUID()
    var kind: Kind
    var name: String
    var sets = 3
    var reps = 10
    /// 0 means any weight counts (bodyweight, or "pick your own").
    var weightLb: Double = 0
    var km: Double = 5
    var minutes = 30

    static func lift(_ name: String, _ sets: Int, _ reps: Int, lb: Double = 0) -> RoutineExercise {
        RoutineExercise(kind: .lift, name: name, sets: sets, reps: reps, weightLb: lb)
    }

    static func run(_ name: String, km: Double) -> RoutineExercise {
        RoutineExercise(kind: .distance, name: name, km: km)
    }

    static func cardio(_ name: String, minutes: Int) -> RoutineExercise {
        RoutineExercise(kind: .duration, name: name, minutes: minutes)
    }

    /// "4 × 6", "4 × 6 @ 135 lb", "5 km", "25 min".
    var target: String {
        switch kind {
        case .lift:
            let base = "\(sets) × \(reps)"
            return weightLb > 0 ? "\(base) @ \(weightLb.formatted()) lb" : base
        case .distance: return "\(km.formatted()) km"
        case .duration: return "\(minutes) min"
        }
    }
}

// MARK: - Cycle

extension Routine {
    static let weeksPerCycle = 4

    /// Where `date` falls in the cycle; mirrors `instantiate_routine_day`.
    func position(on date: Date = .now) -> (dayIndex: Int, week: Int)? {
        guard !days.isEmpty else { return nil }
        let start = cycleStart.flatMap { LocalDate.date(from: $0) } ?? Calendar.current.startOfDay(for: date)
        let offset = Calendar.current.dateComponents([.day], from: start, to: Calendar.current.startOfDay(for: date)).day ?? 0
        let dayIndex = ((offset % days.count) + days.count) % days.count
        let weekOffset = Int((Double(offset) / 7).rounded(.down))
        let week = ((weekOffset % Self.weeksPerCycle) + Self.weeksPerCycle) % Self.weeksPerCycle + 1
        return (dayIndex, week)
    }

    /// "Week 2 of 4", or "Deload week".
    func weekLabel(on date: Date = .now) -> String {
        guard let week = position(on: date)?.week else { return "" }
        return week == Self.weeksPerCycle ? "Deload week" : "Week \(week) of \(Self.weeksPerCycle)"
    }

    /// Today's quest as the server would post it. Used by demo mode, which has no server.
    func demoQuest(on date: Date = .now) -> Quest? {
        guard let position = position(on: date) else { return nil }
        let day = days[position.dayIndex]
        let deload = position.week == Self.weeksPerCycle
        let arc = "\(name) · \(weekLabel(on: date))"
        if day.isRest {
            return Quest(kind: .daily, arc: arc, title: day.name,
                         objectives: [QuestObjective(name: "Sleep 7+ hours", detail: "Earns the Well-Rested buff",
                                                     isComplete: false)],
                         rewards: ["+60 XP", "+ Vitality", "Well-Rested"])
        }
        let objectives = day.exercises.map { exercise in
            let planned = deload ? exercise.deloaded : exercise
            let prefix = deload ? "Deload · " : ""
            switch planned.kind {
            case .lift:
                return QuestObjective(name: planned.name, detail: prefix + planned.target, isComplete: false,
                                      lift: LiftTarget(exercise: planned.name, sets: planned.sets,
                                                       minReps: planned.reps, minWeightLb: planned.weightLb))
            case .distance, .duration:
                return QuestObjective(name: planned.name, detail: prefix + planned.target, isComplete: false)
            }
        }
        let hasLift = day.exercises.contains { $0.kind == .lift }
        let hasCardio = day.exercises.contains { $0.kind != .lift }
        return Quest(kind: .daily, arc: arc, title: day.name, objectives: objectives,
                     rewards: ["+120 XP"] + (hasLift ? ["+ Strength"] : []) + (hasCardio ? ["+ Endurance"] : [])
                        + ["Common chest"])
    }
}

extension RoutineExercise {
    /// The deload-week version: half the sets, 85% of the weight, 60% of distance and time.
    var deloaded: RoutineExercise {
        var copy = self
        copy.sets = Int((Double(sets) / 2).rounded(.up))
        copy.weightLb = (weightLb * 0.85 / 5).rounded(.down) * 5
        copy.km = max((km * 0.6 * 10).rounded() / 10, 0.1)
        copy.minutes = max(Int((Double(minutes) * 0.6).rounded()), 1)
        return copy
    }
}

// MARK: - Rules (mirror validate_routine_days on the server; keep them equal)

enum RoutineRules {
    static let days = 1...14
    static let exercisesPerDay = 1...12
    static let dayNameLength = 40
    static let routineNameLength = 40
    static let exerciseNameLength = 80
    static let sets = 1...10
    static let reps = 1...100
    static let weightLb = 0.0...2000.0
    static let km = 0.5...100.0
    static let minutes = 5...300

    /// Why the server would refuse this routine, worded for the player; nil if it's fine.
    static func problem(with routine: Routine) -> String? {
        let name = routine.name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty || name.count > routineNameLength {
            return "Give your routine a name of up to \(routineNameLength) characters."
        }
        if !days.contains(routine.days.count) { return "A routine needs between 1 and 14 days." }
        for day in routine.days {
            if let problem = problem(with: day) { return problem }
        }
        if routine.trainingDays == 0 { return "A routine needs at least one workout day." }
        return nil
    }

    static func problem(with day: RoutineDay) -> String? {
        let dayName = day.name.trimmingCharacters(in: .whitespaces)
        if dayName.isEmpty || dayName.count > dayNameLength {
            return "Every day needs a name of up to \(dayNameLength) characters."
        }
        if day.isRest { return nil }
        if !exercisesPerDay.contains(day.exercises.count) {
            return "\(dayName) needs between 1 and 12 exercises."
        }
        var lifts = Set<String>()
        for exercise in day.exercises where exercise.kind == .lift {
            let key = exercise.name.trimmingCharacters(in: .whitespaces).lowercased()
            if !lifts.insert(key).inserted {
                return "\(dayName) lists \(exercise.name) twice. Combine them into one exercise."
            }
        }
        if day.exercises.filter({ $0.kind == .distance }).count > 1
            || day.exercises.filter({ $0.kind == .duration }).count > 1 {
            return "\(dayName) can have one distance goal and one time goal at most."
        }
        let sets = day.exercises.filter { $0.kind == .lift }.reduce(0) { $0 + $1.sets }
        let km = day.exercises.first { $0.kind == .distance }?.km ?? 0
        let minutes = day.exercises.first { $0.kind == .duration }?.minutes ?? 0
        if Double(sets) / 6 + km / 2 + Double(minutes) / 15 < 1 {
            return "\(dayName) is too light for a quest. Give it at least 6 sets, 2 km or 15 minutes of cardio."
        }
        return nil
    }
}

// MARK: - Server format

/// `routines.days` JSON: [{name, rest, exercises: [{type, name, sets, reps, weight_lb, km, minutes}]}].
nonisolated struct RoutineDayPayload: Codable, Sendable {
    struct Exercise: Codable, Sendable {
        let type: String
        let name: String
        var sets: Int?
        var reps: Int?
        var weight_lb: Double?
        var km: Double?
        var minutes: Int?
    }

    let name: String
    let rest: Bool
    let exercises: [Exercise]
}

extension RoutineDayPayload {
    init(_ day: RoutineDay) {
        name = day.name.trimmingCharacters(in: .whitespaces)
        rest = day.isRest
        exercises = day.isRest ? [] : day.exercises.map { exercise in
            let name = exercise.name.trimmingCharacters(in: .whitespaces)
            switch exercise.kind {
            case .lift:
                return Exercise(type: "lift", name: name, sets: exercise.sets, reps: exercise.reps,
                                weight_lb: exercise.weightLb)
            case .distance:
                return Exercise(type: "distance", name: name, km: exercise.km)
            case .duration:
                return Exercise(type: "duration", name: name, minutes: exercise.minutes)
            }
        }
    }

    var day: RoutineDay {
        RoutineDay(name: name, isRest: rest, exercises: exercises.compactMap { item in
            switch item.type {
            case "lift":
                return .lift(item.name, item.sets ?? 3, item.reps ?? 10, lb: item.weight_lb ?? 0)
            case "distance":
                return .run(item.name, km: item.km ?? 5)
            case "duration":
                return .cardio(item.name, minutes: item.minutes ?? 30)
            default:
                return nil
            }
        })
    }
}
