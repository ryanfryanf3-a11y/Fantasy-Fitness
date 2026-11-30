//
//  RankExamSession.swift
//  Fantasy Fitness
//
//  Created by Julian Mclean on 11/30/26.
//


import Foundation
import Observation

@Observable
final class RankExamSession {
    static let warmupExerciseName = "Warm-up"

    struct WarmupStep: Identifiable, Hashable {
        let id: Int
        let label: String
        let weightLb: Int
        let reps: Int
    }

    private(set) var exam: RankExam
    let startingRank: String
    let remainingTierExams: Int
    let workout: WorkoutSession

    var hasConfirmedBriefing = false
    var spotterConfirmed = false
    private(set) var warmupSteps: [WarmupStep] = []

    init(exam: RankExam, startingRank: String, remainingTierExams: Int) {
        self.exam = exam
        self.startingRank = startingRank
        self.remainingTierExams = max(remainingTierExams, 1)
        self.workout = WorkoutSession(quest: nil, isExam: true)
        configureProtocol()
    }

    var hasBodyweight: Bool {
        (exam.bodyweight ?? 0) > 0
    }

    var canBegin: Bool {
        hasBodyweight && (!exam.requiresSpotter || spotterConfirmed)
    }

    var hasOfficialAttempt: Bool {
        !workout.sets(for: exam.lift).isEmpty
    }

    var bestAttempt: LoggedSet? {
        workout.sets(for: exam.lift)
            .filter { $0.reps >= 1 }
            .max { $0.weightLb < $1.weightLb }
    }

    var passedLocally: Bool {
        guard let target = exam.targetWeight, let best = bestAttempt else { return false }
        return Int(best.weightLb.rounded()) >= target
    }

    /// Prefills each warm-up ramp step in sequence, or the exam target weight × 1 for the lift.
    func suggestedWeight(for exerciseName: String) -> Double {
        if exerciseName == Self.warmupExerciseName {
            let index = workout.sets(for: exerciseName).count
            if index < warmupSteps.count {
                return Double(warmupSteps[index].weightLb)
            }
        }
        return workout.suggestedWeight(for: exerciseName)
    }

    func suggestedReps(for exerciseName: String) -> Int {
        if exerciseName == Self.warmupExerciseName {
            let index = workout.sets(for: exerciseName).count
            if index < warmupSteps.count {
                return warmupSteps[index].reps
            }
        }
        if exerciseName.caseInsensitiveCompare(exam.lift) == .orderedSame {
            return workout.sets(for: exerciseName).last?.reps ?? 1
        }
        return workout.suggestedReps(for: exerciseName)
    }

    func updateBodyweight(_ bodyweight: Double) {
        exam = exam.withBodyweight(bodyweight)
        configureProtocol()
    }

    private func configureProtocol() {
        let target = exam.targetWeight ?? 0
        let bar = 45
        if target <= bar + 10 {
            warmupSteps = [
                WarmupStep(id: 1, label: "Empty bar groove", weightLb: bar, reps: 8),
                WarmupStep(id: 2, label: "Primer single", weightLb: bar, reps: 3)
            ]
        } else {
            warmupSteps = [
                WarmupStep(id: 1, label: "Empty bar", weightLb: bar, reps: 8),
                WarmupStep(id: 2, label: "50% ramp", weightLb: Self.roundTo5(Double(target) * 0.50, floor: bar), reps: 5),
                WarmupStep(id: 3, label: "70% ramp", weightLb: Self.roundTo5(Double(target) * 0.70, floor: bar), reps: 3),
                WarmupStep(id: 4, label: "85% primer", weightLb: Self.roundTo5(Double(target) * 0.85, floor: bar), reps: 1)
            ]
        }

        let warmupTarget = LiftTarget(
            exercise: Self.warmupExerciseName,
            sets: warmupSteps.count,
            minReps: 1,
            minWeightLb: 0,
            setsDone: 0
        )
        let examTarget = LiftTarget(
            exercise: exam.lift,
            sets: 1,
            minReps: 1,
            minWeightLb: Double(target),
            setsDone: 0
        )
        workout.configureExamExercises(warmup: warmupTarget, lift: examTarget)
    }

    private static func roundTo5(_ value: Double, floor: Int) -> Int {
        max(floor, Int((value / 5.0).rounded()) * 5)
    }
}
