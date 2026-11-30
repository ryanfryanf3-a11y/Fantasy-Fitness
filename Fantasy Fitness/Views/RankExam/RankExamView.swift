//
//  RankExamView.swift
//  Fantasy Fitness
//
//  Created by Julian Mclean on 11/30/26.
//


import SwiftUI

struct RankExamView: View {
    let exam: RankExam
    let onClose: () -> Void

    @Environment(GameStore.self) private var store
    @State private var session: RankExamSession
    @State private var weight: Double = 0
    @State private var reps: Int = 1
    @State private var bodyweightText = ""
    @State private var isSavingBodyweight = false
    @State private var confirmingDiscard = false
    @State private var isSubmitting = false
    @State private var outcome: WorkoutOutcome?
    @State private var showingLoot = false
    @FocusState private var bodyweightFocused: Bool

    init(exam: RankExam, startingRank: String, remainingTierExams: Int, onClose: @escaping () -> Void) {
        self.exam = exam
        self.onClose = onClose
        _session = State(initialValue: RankExamSession(
            exam: exam,
            startingRank: startingRank,
            remainingTierExams: remainingTierExams
        ))
    }

    var body: some View {
        Group {
            switch outcome {
            case .paid(let result) where showingLoot:
                LootRevealView(loot: store.lootDrop(for: result), onCollect: onClose)
            case .some(let outcome):
                ExamCompleteView(
                    exam: session.exam,
                    outcome: outcome,
                    bestAttempt: session.bestAttempt,
                    passed: session.passedLocally,
                    promoted: session.passedLocally && store.player.rank == session.exam.rank,
                    onOpenChest: { withAnimation(.snappy) { showingLoot = true } },
                    onDone: onClose
                )
            case nil:
                if !session.hasConfirmedBriefing {
                    briefingScreen
                } else {
                    loggerScreen
                }
            }
        }
        .background(WoodBackground())
        .confirmationDialog("Abandon this exam?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("Discard attempt", role: .destructive) {
                session.workout.restTimer.stop()
                store.discardWorkout(session.workout)
                onClose()
            }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("Logged exam sets won't be submitted if you leave now.")
        }
        .onChange(of: session.workout.currentName, initial: true) { _, name in
            syncSteppers(for: name)
        }
        .sensoryFeedback(.success, trigger: session.workout.sets.count) { old, new in new > old }
        .holdsRewardReveals()
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            WoodIconButton(systemImage: "xmark", accessibilityLabel: "Close exam") {
                if session.workout.hasSets {
                    confirmingDiscard = true
                } else {
                    session.workout.restTimer.stop()
                    onClose()
                }
            }
            VStack(spacing: 0) {
                let targetLabel = session.exam.targetWeight.map { "Target \($0) lb" } ?? "Bodyweight required"
                Text("\(session.exam.rank)-RANK EXAM · \(targetLabel)".uppercased())
                    .font(.alegreyaSans(12, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(Theme.cream.opacity(0.85))
                    .lineLimit(1)
                Text(session.hasConfirmedBriefing ? (session.workout.current?.name ?? session.exam.lift) : session.exam.lift)
                    .font(.pirata(34))
                    .foregroundStyle(Theme.gold)
                    .shadow(color: Theme.darkestWood, radius: 0, x: 0, y: 2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .id(session.hasConfirmedBriefing ? session.workout.currentName : "briefing")
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .leading).combined(with: .opacity)))
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity)
            .clipped()
            .animation(.snappy(duration: 0.3), value: session.workout.currentName)
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: - Step 1: Briefing & Safety Gate

    private var briefingScreen: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 18) {
                    ParchmentCard(padding: 18) {
                        KickerText("Guild promotion exam")
                        Text(session.exam.standard)
                            .font(.alegreya(22, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                            .padding(.top, 2)

                        if let target = session.exam.targetWeight {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("\(target) lb")
                                    .font(.alegreyaSans(32, weight: .bold))
                                    .foregroundStyle(Theme.waxRed)
                                Text("× 1 clean rep")
                                    .font(.alegreyaSans(17, weight: .bold))
                                    .foregroundStyle(Theme.inkSecondary)
                            }
                            .padding(.top, 8)
                        }

                        DashedDivider().padding(.vertical, 12)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("• Gear bonuses do not apply — exams test raw strength.")
                            Text("• Includes a warm-up ramp with rest timer before your top set.")
                            Text(session.remainingTierExams > 1
                                 ? "• Pass all \(session.remainingTierExams) \(session.exam.rank)-rank exams to promote from \(session.startingRank) to \(session.exam.rank)."
                                 : "• Final exam for \(session.exam.rank)-rank — passing promotes you immediately.")
                        }
                        .font(.alegreyaSans(15))
                        .foregroundStyle(Theme.inkSecondary)
                    }

                    if !session.hasBodyweight {
                        bodyweightCard
                    }

                    if session.exam.requiresSpotter {
                        spotterCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            Button {
                withAnimation(.snappy) {
                    session.hasConfirmedBriefing = true
                    syncSteppers(for: session.workout.currentName)
                }
            } label: {
                Label("Begin warm-up", systemImage: "flame.fill")
            }
            .buttonStyle(.chunky(.wax, minHeight: 58))
            .disabled(!session.canBegin)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 4)
        }
    }

    private var bodyweightCard: some View {
        ParchmentCard(padding: 16) {
            NoteHeading(title: "Bodyweight required",
                        subtitle: "Rank standards scale to your bodyweight.")
            HStack(spacing: 12) {
                TextField("Bodyweight (lb)", text: $bodyweightText)
                    .keyboardType(.decimalPad)
                    .focused($bodyweightFocused)
                    .font(.alegreyaSans(18, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 12)
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Theme.checkboxFill))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.outline, lineWidth: 2))

                Button(isSavingBodyweight ? "Saving…" : "Save") {
                    Task { await saveBodyweight() }
                }
                .buttonStyle(.chunky(.emerald, minHeight: 46, fullWidth: false, fontSize: 16))
                .disabled(isSavingBodyweight || (Double(bodyweightText) ?? 0) < 50)
            }
            .padding(.top, 10)
        }
    }

    private var spotterCard: some View {
        ParchmentCard(padding: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Theme.waxRed)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Don't max without a spotter")
                        .font(.alegreyaSans(18, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Text("Make sure you have an attentive spotter or safety pins set at chest height before attempting a heavy bench press.")
                        .font(.alegreyaSans(15))
                        .foregroundStyle(Theme.inkSecondary)
                }
            }

            Button {
                withAnimation(.snappy(duration: 0.2)) { session.spotterConfirmed.toggle() }
            } label: {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(session.spotterConfirmed ? Theme.progressGreen : Theme.checkboxFill)
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(Theme.outline, lineWidth: 2)
                        if session.spotterConfirmed {
                            Image(systemName: "checkmark")
                                .font(.system(size: 13, weight: .heavy))
                                .foregroundStyle(Theme.cream)
                        }
                    }
                    .frame(width: 24, height: 24)

                    Text("I have a spotter or safety bars ready")
                        .font(.alegreyaSans(16, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                }
                .padding(.top, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Step 2: Workout Logger in Exam Mode

    private var loggerScreen: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 18) {
                    stagePicker
                    RestTimerCard(timer: session.workout.restTimer)
                    if let exercise = session.workout.current {
                        setEntry(for: exercise)
                        loggedSets(for: exercise)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            finishBar
        }
    }

    private var stagePicker: some View {
        HStack(spacing: 10) {
            ForEach(session.workout.exercises) { exercise in
                let isCurrent = exercise.name == session.workout.currentName
                let done = session.workout.isDone(exercise)
                Button {
                    session.workout.select(exercise.name)
                } label: {
                    HStack(spacing: 6) {
                        if done {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(isCurrent ? Theme.positiveText : Theme.progressGreen)
                        }
                        Text(exercise.name)
                            .font(.alegreyaSans(16, weight: .bold))
                        if let target = exercise.target {
                            Text("\(min(session.workout.countingSets(for: exercise), target.sets))/\(target.sets)")
                                .font(.alegreyaSans(14, weight: .bold))
                                .monospacedDigit()
                                .opacity(0.8)
                        }
                    }
                    .foregroundStyle(isCurrent ? Theme.ink : Theme.cream)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .cartoonBackground(Capsule(), fill: isCurrent ? Theme.gold : Theme.darkWood,
                                       outline: Theme.darkestWood, shadowOffset: 3)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isCurrent ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
    }

    private func setEntry(for exercise: WorkoutSession.Exercise) -> some View {
        let isWarmup = exercise.name == RankExamSession.warmupExerciseName
        let counts = exercise.target?.counts(reps: reps, weightLb: weight) ?? true

        return ParchmentCard(padding: 16) {
            if isWarmup {
                KickerText("Warm-up protocol · Tap \(session.exam.lift) anytime to skip")
                let nextIndex = session.workout.sets(for: exercise.name).count
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(session.warmupSteps.enumerated()), id: \.element.id) { idx, step in
                        HStack(spacing: 6) {
                            Image(systemName: idx < nextIndex ? "checkmark.circle.fill" : (idx == nextIndex ? "arrow.right.circle.fill" : "circle"))
                                .foregroundStyle(idx < nextIndex ? Theme.progressGreen : (idx == nextIndex ? Theme.waxRed : Theme.inkSecondary))
                            Text("Set \(idx + 1): \(step.weightLb) lb × \(step.reps) (\(step.label))")
                                .font(.alegreyaSans(14, weight: idx == nextIndex ? .bold : .medium))
                                .foregroundStyle(idx < nextIndex ? Theme.inkSecondary : Theme.ink)
                        }
                    }
                }
                .padding(.top, 6)
            } else if let target = exercise.target {
                KickerText("Exam standard: \(target.minWeightLb.formatted()) lb × 1+ rep")
            }

            HStack(spacing: 12) {
                ValueStepper(title: "Weight (lb)",
                             value: weight.formatted(.number.precision(.fractionLength(0...1))),
                             step: "5") {
                    weight = max(weight - 5, 0)
                } onIncrement: {
                    weight = min(weight + 5, 2000)
                }
                ValueStepper(title: "Reps", value: "\(reps)", step: "1") {
                    reps = max(reps - 1, 1)
                } onIncrement: {
                    reps = min(reps + 1, 100)
                }
            }
            .padding(.top, 10)

            if !isWarmup && !counts, let target = exercise.target {
                Text("Below the \(target.minWeightLb.formatted()) lb passing weight — still logged as an attempt.")
                    .font(.alegreyaSans(14, weight: .medium))
                    .foregroundStyle(Theme.waxRed)
                    .padding(.top, 8)
            }

            Button {
                withAnimation(.snappy) {
                    if let set = session.workout.logSet(weightLb: weight, reps: reps) {
                        store.saveSet(set, in: session.workout)
                        syncSteppers(for: session.workout.currentName)
                    }
                }
            } label: {
                Label("Log set \(session.workout.sets(for: exercise.name).count + 1)", systemImage: "checkmark")
            }
            .buttonStyle(.chunky(.wax))
            .padding(.top, 14)
        }
    }

    private func loggedSets(for exercise: WorkoutSession.Exercise) -> some View {
        let logged = session.workout.sets(for: exercise.name)
        return Group {
            if !logged.isEmpty {
                ParchmentCard(padding: 16) {
                    NoteHeading(title: "Logged sets")
                    ForEach(Array(logged.enumerated()), id: \.element.id) { index, set in
                        HStack {
                            Text("Set \(index + 1)")
                                .font(.alegreyaSans(16, weight: .bold))
                                .foregroundStyle(Theme.inkSecondary)
                                .frame(width: 56, alignment: .leading)
                            Text("\(set.weightLb.formatted()) lb × \(set.reps)")
                                .font(.alegreyaSans(18, weight: .bold))
                                .foregroundStyle(Theme.ink)
                                .monospacedDigit()
                            if let target = exercise.target, target.counts(reps: set.reps, weightLb: set.weightLb) {
                                Image(systemName: "checkmark.seal.fill")
                                    .foregroundStyle(Theme.progressGreen)
                            }
                            Spacer()
                            Button {
                                withAnimation(.snappy) { session.workout.removeSet(set) }
                                store.removeSet(set, in: session.workout)
                                syncSteppers(for: session.workout.currentName)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(Theme.waxRed)
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Delete set \(index + 1)")
                        }
                        if index < logged.count - 1 { DashedDivider() }
                    }
                    .padding(.top, 4)
                }
            }
        }
    }

    private var finishBar: some View {
        Button {
            Task { await finish() }
        } label: {
            if isSubmitting {
                ProgressView().tint(Theme.cream)
            } else {
                Label(session.hasOfficialAttempt
                      ? "Submit \(session.exam.lift.lowercased()) exam"
                      : "Log a \(session.exam.lift.lowercased()) set to finish",
                      systemImage: "seal.fill")
            }
        }
        .buttonStyle(.chunky(.emerald, minHeight: 58))
        .disabled(!session.hasOfficialAttempt || isSubmitting)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    // MARK: - Actions

    private func syncSteppers(for exerciseName: String) {
        weight = session.suggestedWeight(for: exerciseName)
        reps = session.suggestedReps(for: exerciseName)
    }

    private func saveBodyweight() async {
        guard let bw = Double(bodyweightText), bw >= 50 else { return }
        isSavingBodyweight = true
        defer { isSavingBodyweight = false }
        bodyweightFocused = false
        if await store.updateBodyweight(bw) {
            session.updateBodyweight(bw)
            syncSteppers(for: session.workout.currentName)
        }
    }

    private func finish() async {
        isSubmitting = true
        defer { isSubmitting = false }
        session.workout.restTimer.stop()
        let finished = await store.finishWorkout(session.workout)
        withAnimation(.snappy) { outcome = finished }
    }
}

/// Summary after submitting a rank exam.
private struct ExamCompleteView: View {
    let exam: RankExam
    let outcome: WorkoutOutcome
    let bestAttempt: LoggedSet?
    let passed: Bool
    let promoted: Bool
    let onOpenChest: () -> Void
    let onDone: () -> Void

    private var result: WorkoutResult? {
        if case .paid(let result) = outcome { result } else { nil }
    }

    var body: some View {
        let didPass = passed && result != nil
        VStack(spacing: 22) {
            Spacer()
            Text(didPass ? (promoted ? "\(exam.rank)-Rank Achieved!" : "Exam Passed!") : "Attempt Logged")
                .font(.pirata(42))
                .foregroundStyle(Theme.gold)
                .shadow(color: Theme.darkestWood, radius: 0, x: 0, y: 3)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)

            ParchmentCard(padding: 18) {
                if let result {
                    HStack {
                        let liftSummary = bestAttempt.map {
                            "\(exam.lift) · \($0.weightLb.formatted()) lb × \($0.reps)"
                        } ?? exam.lift
                        NoteHeading(
                            title: liftSummary,
                            subtitle: didPass
                                ? (promoted
                                   ? "All \(exam.rank)-rank exams cleared. New dungeon tier unlocked!"
                                   : "Exam cleared! Pass the remaining \(exam.rank)-rank exam to promote.")
                                : "Keep training and retake the exam when ready."
                        )
                        Spacer()
                        TagChip(label: "+\(result.xpGained) XP", systemImage: "star.fill")
                    }
                } else {
                    NoteHeading(
                        title: "Saved on this device",
                        subtitle: "Your exam attempt is queued and will be graded when you're back online."
                    )
                }
            }

            if let result, !result.itemIDs.isEmpty {
                Button("Open exam chest", action: onOpenChest)
                    .buttonStyle(.chunky(.gold))
            } else {
                Button("Back to the guild", action: onDone)
                    .buttonStyle(.chunky(.emerald))
            }
            Spacer()
        }
        .padding(.horizontal, 24)
    }
}

extension View {
    func rankExamCover(_ exam: Binding<RankExam?>, store: GameStore) -> some View {
        fullScreenCover(item: exam) { active in
            RankExamView(
                exam: active,
                startingRank: store.player.rank,
                remainingTierExams: store.unlockedExams.count
            ) {
                exam.wrappedValue = nil
            }
        }
    }
}
