//
//  RoutinePresets.swift
//  Fantasy Fitness
//
//  Three starting routines per class, modelled on popular programs. Players pick one
//  during onboarding and can change anything. Weights start at 0 ("any weight counts")
//  because the app doesn't know the player's strength yet; players can set their own.
//  Exercise names must match what the Workout session logs, so reuse names from
//  ExerciseLibrary where possible.
//

import Foundation

struct RoutinePreset: Identifiable {
    let id: String
    let guildClass: GuildClass
    let name: String
    let level: String
    /// What it is and who it suits, in a sentence or two.
    let summary: String
    let days: [RoutineDay]

    var routine: Routine { Routine(presetID: id, name: name, days: days) }

    static func presets(for guildClass: GuildClass) -> [RoutinePreset] {
        all.filter { $0.guildClass == guildClass }
    }

    static func preset(id: String?) -> RoutinePreset? {
        all.first { $0.id == id }
    }

    static let all: [RoutinePreset] = warrior + ranger + monk + paladin
}

// MARK: - Warrior: barbell strength

extension RoutinePreset {
    private static let warrior: [RoutinePreset] = [
        RoutinePreset(
            id: "warrior-ppl", guildClass: .warrior, name: "Push Pull Legs", level: "Intermediate",
            summary: "Each muscle group twice a week over six days. Heavy compound lift first, then accessories.",
            days: [
                RoutineDay(name: "Push Day", exercises: [
                    .lift("Bench press", 4, 5), .lift("Overhead press", 3, 8), .lift("Incline dumbbell press", 3, 10),
                    .lift("Triceps pushdown", 3, 12), .lift("Lateral raise", 3, 15),
                ]),
                RoutineDay(name: "Pull Day", exercises: [
                    .lift("Deadlift", 3, 5), .lift("Lat pulldown", 3, 10), .lift("Seated cable row", 3, 10),
                    .lift("Face pull", 3, 15), .lift("Biceps curl", 3, 12),
                ]),
                RoutineDay(name: "Leg Day", exercises: [
                    .lift("Back squat", 4, 5), .lift("Romanian deadlift", 3, 8), .lift("Leg press", 3, 10),
                    .lift("Leg curl", 3, 12), .lift("Calf raise", 4, 12),
                ]),
                RoutineDay(name: "Push Day II", exercises: [
                    .lift("Overhead press", 4, 5), .lift("Bench press", 3, 8), .lift("Dips", 3, 10),
                    .lift("Lateral raise", 3, 15), .lift("Overhead triceps extension", 3, 12),
                ]),
                RoutineDay(name: "Pull Day II", exercises: [
                    .lift("Barbell row", 4, 5), .lift("Pull-ups", 3, 8), .lift("Dumbbell row", 3, 10),
                    .lift("Face pull", 3, 15), .lift("Hammer curl", 3, 12),
                ]),
                RoutineDay(name: "Leg Day II", exercises: [
                    .lift("Front squat", 3, 6), .lift("Hip thrust", 3, 10), .lift("Walking lunges", 3, 12),
                    .lift("Leg extension", 3, 12), .lift("Calf raise", 4, 12),
                ]),
                .rest(),
            ]),
        RoutinePreset(
            id: "warrior-upper-lower", guildClass: .warrior, name: "Upper Lower", level: "Beginner to intermediate",
            summary: "Four days: a heavy and a volume day for upper and lower body, with rest between pairs.",
            days: [
                RoutineDay(name: "Upper Power", exercises: [
                    .lift("Bench press", 4, 5), .lift("Barbell row", 4, 5), .lift("Overhead press", 3, 8),
                    .lift("Lat pulldown", 3, 10), .lift("Biceps curl", 2, 12), .lift("Triceps pushdown", 2, 12),
                ]),
                RoutineDay(name: "Lower Power", exercises: [
                    .lift("Back squat", 4, 5), .lift("Romanian deadlift", 3, 8), .lift("Leg press", 3, 10),
                    .lift("Leg curl", 3, 12), .lift("Calf raise", 4, 12),
                ]),
                .rest(),
                RoutineDay(name: "Upper Volume", exercises: [
                    .lift("Incline dumbbell press", 4, 10), .lift("Seated cable row", 4, 10),
                    .lift("Dumbbell shoulder press", 3, 10), .lift("Pull-ups", 3, 8),
                    .lift("Lateral raise", 3, 15), .lift("Hammer curl", 3, 12),
                ]),
                RoutineDay(name: "Lower Volume", exercises: [
                    .lift("Deadlift", 3, 5), .lift("Front squat", 3, 8), .lift("Walking lunges", 3, 12),
                    .lift("Leg extension", 3, 12), .lift("Calf raise", 4, 15),
                ]),
                .rest(),
                .rest(),
            ]),
        RoutinePreset(
            id: "warrior-5x5", guildClass: .warrior, name: "Full Body 5×5", level: "Beginner",
            summary: "Three full-body days a week alternating two workouts, built on the big barbell lifts.",
            days: [
                RoutineDay(name: "Workout A", exercises: [
                    .lift("Back squat", 5, 5), .lift("Bench press", 5, 5), .lift("Barbell row", 5, 5),
                ]),
                .rest(),
                RoutineDay(name: "Workout B", exercises: [
                    .lift("Back squat", 5, 5), .lift("Overhead press", 5, 5), .lift("Deadlift", 1, 5),
                ]),
                .rest(),
                RoutineDay(name: "Workout A", exercises: [
                    .lift("Back squat", 5, 5), .lift("Bench press", 5, 5), .lift("Barbell row", 5, 5),
                ]),
                .rest(),
                .rest(),
                RoutineDay(name: "Workout B", exercises: [
                    .lift("Back squat", 5, 5), .lift("Overhead press", 5, 5), .lift("Deadlift", 1, 5),
                ]),
                .rest(),
                RoutineDay(name: "Workout A", exercises: [
                    .lift("Back squat", 5, 5), .lift("Bench press", 5, 5), .lift("Barbell row", 5, 5),
                ]),
                .rest(),
                RoutineDay(name: "Workout B", exercises: [
                    .lift("Back squat", 5, 5), .lift("Overhead press", 5, 5), .lift("Deadlift", 1, 5),
                ]),
                .rest(),
                .rest(),
            ]),
    ]
}

// MARK: - Ranger: running with some strength work

extension RoutinePreset {
    private static let runnerStrength = RoutineDay(name: "Runner's Strength", exercises: [
        .lift("Goblet squat", 3, 10), .lift("Romanian deadlift", 3, 8), .lift("Step-ups", 3, 10),
        .lift("Calf raise", 3, 15), .lift("Dead bug", 3, 10),
    ])

    private static let ranger: [RoutinePreset] = [
        RoutinePreset(
            id: "ranger-first-5k", guildClass: .ranger, name: "First 5K", level: "Beginner",
            summary: "Couch-to-5K style: three run/walk sessions a week that build to running 30 minutes, plus two short strength days.",
            days: [
                RoutineDay(name: "Run/Walk Intervals", exercises: [.cardio("Run/walk intervals", minutes: 25)]),
                RoutineDay(name: "Trail Strength", exercises: [
                    .lift("Goblet squat", 3, 10), .lift("Step-ups", 3, 10), .lift("Glute bridge", 3, 12),
                    .lift("Calf raise", 3, 15),
                ]),
                RoutineDay(name: "Run/Walk Intervals", exercises: [.cardio("Run/walk intervals", minutes: 25)]),
                .rest(),
                RoutineDay(name: "Easy Run", exercises: [.cardio("Easy run", minutes: 30)]),
                RoutineDay(name: "Trail Strength", exercises: [
                    .lift("Goblet squat", 3, 10), .lift("Step-ups", 3, 10), .lift("Glute bridge", 3, 12),
                    .lift("Calf raise", 3, 15),
                ]),
                .rest(),
            ]),
        RoutinePreset(
            id: "ranger-10k", guildClass: .ranger, name: "10K Builder", level: "Intermediate",
            summary: "Four runs a week (easy, intervals, tempo and a long run) at about 25 km, with one strength day.",
            days: [
                RoutineDay(name: "Easy Run", exercises: [.run("Easy run", km: 5)]),
                RoutineDay(name: "Speed Intervals", exercises: [.cardio("Intervals (6 × 400 m)", minutes: 30)]),
                runnerStrength,
                RoutineDay(name: "Tempo Run", exercises: [.run("Tempo run", km: 6)]),
                .rest(),
                RoutineDay(name: "Long Run", exercises: [.run("Long run", km: 10)]),
                .rest(),
            ]),
        RoutinePreset(
            id: "ranger-half", guildClass: .ranger, name: "Half Marathon Base", level: "Advanced",
            summary: "Mostly easy miles, with one tempo run and a long run each week (about 40 km), plus strength to stay injury-free.",
            days: [
                RoutineDay(name: "Easy Run", exercises: [.run("Easy run", km: 6)]),
                RoutineDay(name: "Tempo Run", exercises: [.run("Tempo run", km: 8)]),
                runnerStrength,
                RoutineDay(name: "Easy Run", exercises: [.run("Easy run", km: 6)]),
                RoutineDay(name: "Recovery Run", exercises: [.cardio("Recovery jog", minutes: 30)]),
                RoutineDay(name: "Long Run", exercises: [.run("Long run", km: 14)]),
                .rest(),
            ]),
    ]
}

// MARK: - Monk: bodyweight

extension RoutinePreset {
    private static let monk: [RoutinePreset] = [
        RoutinePreset(
            id: "monk-full-body", guildClass: .monk, name: "Bodyweight Full Body", level: "Beginner",
            summary: "Three full-body days a week: pull, dip, squat, row, push and hinge, with core work. Like the popular bodyweight Recommended Routine.",
            days: [
                RoutineDay(name: "Full Body", exercises: [
                    .lift("Pull-ups", 3, 6), .lift("Dips", 3, 8), .lift("Bulgarian split squat", 3, 10),
                    .lift("Inverted rows", 3, 10), .lift("Push-ups", 3, 12), .lift("Single-leg Romanian deadlift", 3, 10),
                    .lift("Hanging knee raises", 3, 10),
                ]),
                .rest(),
                RoutineDay(name: "Full Body", exercises: [
                    .lift("Pull-ups", 3, 6), .lift("Dips", 3, 8), .lift("Bulgarian split squat", 3, 10),
                    .lift("Inverted rows", 3, 10), .lift("Push-ups", 3, 12), .lift("Single-leg Romanian deadlift", 3, 10),
                    .lift("Hanging knee raises", 3, 10),
                ]),
                .rest(),
                RoutineDay(name: "Full Body", exercises: [
                    .lift("Pull-ups", 3, 6), .lift("Dips", 3, 8), .lift("Bulgarian split squat", 3, 10),
                    .lift("Inverted rows", 3, 10), .lift("Push-ups", 3, 12), .lift("Single-leg Romanian deadlift", 3, 10),
                    .lift("Hanging knee raises", 3, 10),
                ]),
                .rest(),
                .rest(),
            ]),
        RoutinePreset(
            id: "monk-ppl", guildClass: .monk, name: "Calisthenics Push Pull Legs", level: "Intermediate",
            summary: "Push, pull and legs twice a week with bodyweight only. Needs a pull-up bar and dip bars or two sturdy chairs.",
            days: [
                RoutineDay(name: "Bodyweight Push", exercises: [
                    .lift("Push-ups", 4, 15), .lift("Pike push-ups", 3, 8), .lift("Dips", 3, 10),
                    .lift("Diamond push-ups", 3, 10),
                ]),
                RoutineDay(name: "Bodyweight Pull", exercises: [
                    .lift("Pull-ups", 4, 6), .lift("Inverted rows", 3, 10), .lift("Chin-ups", 3, 6),
                    .lift("Hanging knee raises", 3, 12),
                ]),
                RoutineDay(name: "Bodyweight Legs", exercises: [
                    .lift("Bulgarian split squat", 3, 10), .lift("Jump squats", 3, 12),
                    .lift("Single-leg glute bridge", 3, 12), .lift("Nordic curl negatives", 3, 5),
                    .lift("Calf raise", 3, 20),
                ]),
                RoutineDay(name: "Bodyweight Push", exercises: [
                    .lift("Push-ups", 4, 15), .lift("Pike push-ups", 3, 8), .lift("Dips", 3, 10),
                    .lift("Diamond push-ups", 3, 10),
                ]),
                RoutineDay(name: "Bodyweight Pull", exercises: [
                    .lift("Pull-ups", 4, 6), .lift("Inverted rows", 3, 10), .lift("Chin-ups", 3, 6),
                    .lift("Hanging knee raises", 3, 12),
                ]),
                RoutineDay(name: "Bodyweight Legs", exercises: [
                    .lift("Bulgarian split squat", 3, 10), .lift("Jump squats", 3, 12),
                    .lift("Single-leg glute bridge", 3, 12), .lift("Nordic curl negatives", 3, 5),
                    .lift("Calf raise", 3, 20),
                ]),
                .rest(),
            ]),
        RoutinePreset(
            id: "monk-upper-lower", guildClass: .monk, name: "Calisthenics Upper Lower", level: "Beginner to intermediate",
            summary: "Four bodyweight days: two upper-body days for push and pull, two leg and core days.",
            days: [
                RoutineDay(name: "Upper Body", exercises: [
                    .lift("Pull-ups", 4, 6), .lift("Push-ups", 4, 15), .lift("Inverted rows", 3, 10),
                    .lift("Pike push-ups", 3, 8), .lift("Dips", 3, 10),
                ]),
                RoutineDay(name: "Lower Body", exercises: [
                    .lift("Bulgarian split squat", 3, 10), .lift("Assisted pistol squats", 3, 6),
                    .lift("Single-leg glute bridge", 3, 12), .lift("Calf raise", 3, 20),
                    .lift("Hollow body rocks", 3, 15),
                ]),
                .rest(),
                RoutineDay(name: "Upper Body II", exercises: [
                    .lift("Chin-ups", 4, 6), .lift("Diamond push-ups", 3, 10), .lift("Archer push-ups", 3, 6),
                    .lift("Inverted rows", 3, 12), .lift("Hanging knee raises", 3, 12),
                ]),
                RoutineDay(name: "Lower Body II", exercises: [
                    .lift("Jump squats", 3, 12), .lift("Walking lunges", 3, 12), .lift("Nordic curl negatives", 3, 5),
                    .lift("Calf raise", 3, 20), .lift("Mountain climbers", 3, 20),
                ]),
                .rest(),
                .rest(),
            ]),
    ]
}

// MARK: - Paladin: hybrid strength, cardio and bodyweight

extension RoutinePreset {
    private static let paladin: [RoutinePreset] = [
        RoutinePreset(
            id: "paladin-hybrid-athlete", guildClass: .paladin, name: "Hybrid Athlete", level: "Intermediate",
            summary: "Lift three days and run three: upper and lower strength, intervals, a conditioning circuit and a weekend long run.",
            days: [
                RoutineDay(name: "Upper Strength", exercises: [
                    .lift("Bench press", 4, 6), .lift("Pull-ups", 4, 8), .lift("Overhead press", 3, 8),
                    .lift("Dumbbell row", 3, 10),
                ]),
                RoutineDay(name: "Easy Run", exercises: [.run("Easy run", km: 5)]),
                RoutineDay(name: "Lower Strength", exercises: [
                    .lift("Back squat", 4, 6), .lift("Romanian deadlift", 3, 8), .lift("Walking lunges", 3, 12),
                    .lift("Calf raise", 3, 15),
                ]),
                RoutineDay(name: "Intervals", exercises: [.cardio("Intervals (8 × 1 min hard)", minutes: 25)]),
                RoutineDay(name: "Conditioning Circuit", exercises: [
                    .lift("Kettlebell swings", 4, 15), .lift("Burpees", 4, 10), .lift("Push-ups", 4, 15),
                    .lift("Goblet squat", 4, 12),
                ]),
                RoutineDay(name: "Long Run", exercises: [.run("Long run", km: 8)]),
                .rest(),
            ]),
        RoutinePreset(
            id: "paladin-tactical", guildClass: .paladin, name: "Strength & Conditioning", level: "Intermediate",
            summary: "Tactical-style training: three heavy barbell days alternated with runs and a bodyweight circuit.",
            days: [
                RoutineDay(name: "Oath of Iron", exercises: [
                    .lift("Back squat", 5, 5), .lift("Bench press", 5, 5), .lift("Pull-ups", 3, 8),
                ]),
                RoutineDay(name: "Oath of the Road", exercises: [.run("Steady run", km: 5)]),
                RoutineDay(name: "Oath of Iron II", exercises: [
                    .lift("Deadlift", 3, 5), .lift("Overhead press", 5, 5), .lift("Barbell row", 3, 8),
                ]),
                RoutineDay(name: "Bodyweight Circuit", exercises: [
                    .lift("Push-ups", 4, 20), .lift("Inverted rows", 4, 12), .lift("Jump squats", 4, 15),
                    .lift("Mountain climbers", 4, 20),
                ]),
                RoutineDay(name: "Oath of Iron III", exercises: [
                    .lift("Back squat", 5, 5), .lift("Bench press", 5, 5), .lift("Chin-ups", 3, 8),
                ]),
                RoutineDay(name: "Ruck or Run", exercises: [.cardio("Long run, ruck or hike", minutes: 45)]),
                .rest(),
            ]),
        RoutinePreset(
            id: "paladin-concurrent", guildClass: .paladin, name: "Balanced Starter", level: "Beginner",
            summary: "Three full-body days that each pair strength with a short run, plus one easy cardio day.",
            days: [
                RoutineDay(name: "Strength & Stride", exercises: [
                    .lift("Goblet squat", 3, 10), .lift("Push-ups", 3, 12), .lift("Dumbbell row", 3, 10),
                    .run("Run", km: 2),
                ]),
                .rest(),
                RoutineDay(name: "Strength & Stride II", exercises: [
                    .lift("Romanian deadlift", 3, 10), .lift("Dumbbell shoulder press", 3, 10),
                    .lift("Inverted rows", 3, 10), .run("Run", km: 2),
                ]),
                .rest(),
                RoutineDay(name: "Strength & Stride III", exercises: [
                    .lift("Walking lunges", 3, 12), .lift("Dips", 3, 8), .lift("Lat pulldown", 3, 10),
                    .run("Run", km: 2),
                ]),
                RoutineDay(name: "Easy Cardio", exercises: [.cardio("Run, row or cycle", minutes: 30)]),
                .rest(),
            ]),
    ]
}

// MARK: - Exercise library (the replace picker)

enum ExerciseLibrary {
    struct Group: Identifiable {
        let name: String
        let kind: RoutineExercise.Kind
        let exercises: [String]
        var id: String { name }
    }

    static let groups: [Group] = [
        Group(name: "Barbell", kind: .lift, exercises: [
            "Back squat", "Front squat", "Bench press", "Incline bench press", "Overhead press", "Deadlift",
            "Romanian deadlift", "Barbell row", "Hip thrust",
        ]),
        Group(name: "Dumbbell, kettlebell & machine", kind: .lift, exercises: [
            "Incline dumbbell press", "Dumbbell shoulder press", "Dumbbell row", "Goblet squat", "Walking lunges",
            "Step-ups", "Kettlebell swings", "Lat pulldown", "Seated cable row", "Leg press", "Leg curl",
            "Leg extension", "Calf raise", "Lateral raise", "Face pull", "Biceps curl", "Hammer curl",
            "Triceps pushdown", "Overhead triceps extension",
        ]),
        Group(name: "Bodyweight", kind: .lift, exercises: [
            "Push-ups", "Diamond push-ups", "Archer push-ups", "Pike push-ups", "Dips", "Pull-ups", "Chin-ups",
            "Inverted rows", "Bulgarian split squat", "Assisted pistol squats", "Jump squats", "Glute bridge",
            "Single-leg glute bridge", "Single-leg Romanian deadlift", "Nordic curl negatives", "Burpees",
            "Mountain climbers", "Hanging knee raises", "Hollow body rocks", "Dead bug",
        ]),
        Group(name: "Cardio by distance", kind: .distance, exercises: [
            "Easy run", "Tempo run", "Long run", "Steady run", "Run", "Walk", "Row", "Cycle", "Swim",
        ]),
        Group(name: "Cardio by time", kind: .duration, exercises: [
            "Run/walk intervals", "Intervals", "Easy run", "Recovery jog", "Run, row or cycle", "Cycle", "Row",
            "Swim", "Jump rope", "Long run, ruck or hike",
        ]),
    ]
}
