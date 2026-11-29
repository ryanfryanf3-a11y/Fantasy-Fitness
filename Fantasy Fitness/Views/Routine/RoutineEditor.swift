//
//  RoutineEditor.swift
//  Fantasy Fitness
//
//  The pieces shared by onboarding and the Routine sheet: preset cards, the day-by-day
//  routine editor and the exercise editor sheet. Limits come from RoutineRules, which
//  mirrors the server's checks.
//

import SwiftUI

// MARK: - Presets

/// The class's presets as tappable parchment cards.
struct RoutinePresetList: View {
    let guildClass: GuildClass
    var selectedID: String? = nil
    let onPick: (RoutinePreset) -> Void

    var body: some View {
        VStack(spacing: 16) {
            ForEach(RoutinePreset.presets(for: guildClass)) { preset in
                RoutinePresetCard(preset: preset, isSelected: preset.id == selectedID) { onPick(preset) }
            }
        }
    }
}

private struct RoutinePresetCard: View {
    let preset: RoutinePreset
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ParchmentCard(padding: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        KickerText("\(preset.level) · \(preset.routine.frequency)")
                        Text(preset.name)
                            .font(.alegreya(23, weight: .heavy))
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "chevron.right.circle")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(isSelected ? preset.guildClass.palette.fill : Theme.outline.opacity(0.6))
                }
                Text(preset.summary)
                    .font(.alegreyaSans(16))
                    .foregroundStyle(Theme.inkSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                FlowLayout(spacing: 8) {
                    ForEach(Array(uniqueWorkoutDays.enumerated()), id: \.offset) { _, name in
                        TagChip(label: name, fontSize: 14)
                    }
                }
                .padding(.top, 12)
            }
            .overlay(RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isSelected ? preset.guildClass.palette.border : .clear, lineWidth: 3))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }

    /// Each workout's name once, in order ("Workout A", "Workout B").
    private var uniqueWorkoutDays: [String] {
        var seen = Set<String>()
        return preset.days.filter { !$0.isRest }.map(\.name).filter { seen.insert($0).inserted }
    }
}

// MARK: - Routine editor

/// Edits a routine in place: name, then one card per day of the cycle.
struct RoutineEditor: View {
    @Binding var routine: Routine
    /// Highlights today's day (only for a saved routine).
    var showsToday = false

    @State private var editing: ExerciseEdit?

    var body: some View {
        VStack(spacing: 16) {
            ParchmentCard(padding: 18) {
                ParchmentField(title: "Routine name", text: $routine.name, prompt: "My routine")
                    .onChange(of: routine.name) { _, name in
                        if name.count > RoutineRules.routineNameLength {
                            routine.name = String(name.prefix(RoutineRules.routineNameLength))
                        }
                    }
                Text("\(routine.frequency). Days repeat in order. Weeks 1 to 3 run as written; week 4 is a deload with half the sets, lighter weights and shorter cardio, so you recover and come back stronger.")
                    .font(.alegreyaSans(15))
                    .foregroundStyle(Theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }

            ForEach($routine.days) { $day in
                let index = routine.days.firstIndex { $0.id == day.id } ?? 0
                RoutineDayCard(day: $day, number: index + 1,
                               isToday: showsToday && routine.position()?.dayIndex == index,
                               menu: dayMenu(index: index),
                               onEdit: { exercise in editing = ExerciseEdit(dayID: day.id, exercise: exercise) },
                               onAdd: { editing = ExerciseEdit(dayID: day.id, exercise: nil) })
            }

            if routine.days.count < RoutineRules.days.upperBound {
                Button {
                    withAnimation(.snappy) {
                        routine.days.append(RoutineDay(name: "Day \(routine.days.count + 1)", exercises: []))
                    }
                } label: {
                    Label("Add a day", systemImage: "plus")
                }
                .buttonStyle(.chunky(.wood, minHeight: 50, fontSize: 18))
            }
        }
        .sheet(item: $editing) { edit in
            ExerciseEditorSheet(exercise: edit.exercise) { saved in
                update(dayID: edit.dayID) { day in
                    if let index = day.exercises.firstIndex(where: { $0.id == saved.id }) {
                        day.exercises[index] = saved
                    } else {
                        day.exercises.append(saved)
                    }
                }
            } onRemove: {
                update(dayID: edit.dayID) { day in day.exercises.removeAll { $0.id == edit.exercise?.id } }
            }
        }
    }

    private func update(dayID: RoutineDay.ID, _ change: (inout RoutineDay) -> Void) {
        guard let index = routine.days.firstIndex(where: { $0.id == dayID }) else { return }
        withAnimation(.snappy) { change(&routine.days[index]) }
    }

    private func dayMenu(index: Int) -> DayMenu {
        DayMenu(
            canMoveUp: index > 0,
            canMoveDown: index < routine.days.count - 1,
            canDuplicate: routine.days.count < RoutineRules.days.upperBound,
            canRemove: routine.days.count > RoutineRules.days.lowerBound,
            moveUp: { withAnimation(.snappy) { routine.days.swapAt(index, index - 1) } },
            moveDown: { withAnimation(.snappy) { routine.days.swapAt(index, index + 1) } },
            duplicate: {
                var copy = routine.days[index]
                copy.id = UUID()
                copy.exercises = copy.exercises.map { var e = $0; e.id = UUID(); return e }
                withAnimation(.snappy) { routine.days.insert(copy, at: index + 1) }
            },
            remove: { withAnimation(.snappy) { _ = routine.days.remove(at: index) } }
        )
    }
}

private struct ExerciseEdit: Identifiable {
    let id = UUID()
    let dayID: RoutineDay.ID
    /// Nil when adding a new exercise.
    let exercise: RoutineExercise?
}

private struct DayMenu {
    let canMoveUp: Bool
    let canMoveDown: Bool
    let canDuplicate: Bool
    let canRemove: Bool
    let moveUp: () -> Void
    let moveDown: () -> Void
    let duplicate: () -> Void
    let remove: () -> Void
}

private struct RoutineDayCard: View {
    @Binding var day: RoutineDay
    let number: Int
    let isToday: Bool
    let menu: DayMenu
    let onEdit: (RoutineExercise) -> Void
    let onAdd: () -> Void

    var body: some View {
        ParchmentCard(padding: 18) {
            HStack(alignment: .center) {
                KickerText(isToday ? "Day \(number) · Today" : "Day \(number)")
                Spacer()
                Menu {
                    Button {
                        withAnimation(.snappy) {
                            day.isRest.toggle()
                            if day.isRest { day.name = "Rest at the Inn" }
                        }
                    } label: {
                        if day.isRest {
                            Label("Make it a workout day", systemImage: "dumbbell")
                        } else {
                            Label("Make it a rest day", systemImage: "bed.double")
                        }
                    }
                    if menu.canMoveUp { Button("Move up", systemImage: "arrow.up", action: menu.moveUp) }
                    if menu.canMoveDown { Button("Move down", systemImage: "arrow.down", action: menu.moveDown) }
                    if menu.canDuplicate { Button("Duplicate day", systemImage: "plus.square.on.square", action: menu.duplicate) }
                    if menu.canRemove {
                        Button("Remove day", systemImage: "trash", role: .destructive, action: menu.remove)
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Theme.outline)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Options for day \(number)")
            }
            .padding(.top, -10)

            TextField("Day name", text: $day.name, prompt: Text("Day name"))
                .font(.alegreya(22, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .tint(Theme.waxRed)
                .submitLabel(.done)
                .onChange(of: day.name) { _, name in
                    if name.count > RoutineRules.dayNameLength {
                        day.name = String(name.prefix(RoutineRules.dayNameLength))
                    }
                }

            if day.isRest {
                HStack(spacing: 10) {
                    Image(systemName: "bed.double.fill")
                        .foregroundStyle(Theme.kicker)
                    Text("Rest day: sleep 7+ hours to earn Well-Rested.")
                        .font(.alegreyaSans(16))
                        .foregroundStyle(Theme.inkSecondary)
                }
                .padding(.top, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(day.exercises) { exercise in
                        Button { onEdit(exercise) } label: {
                            ExerciseRow(exercise: exercise)
                        }
                        .buttonStyle(.plain)
                        DashedDivider()
                    }
                }
                .padding(.top, 6)

                if day.exercises.count < RoutineRules.exercisesPerDay.upperBound {
                    Button(action: onAdd) {
                        Label("Add exercise", systemImage: "plus")
                            .font(.alegreyaSans(17, weight: .bold))
                            .foregroundStyle(Theme.waxRed)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }
            }

            if let problem = RoutineRules.problem(with: day) {
                Text(problem)
                    .font(.alegreyaSans(14, weight: .medium))
                    .foregroundStyle(Theme.waxRed)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
        }
    }
}

private struct ExerciseRow: View {
    let exercise: RoutineExercise

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: exercise.kind.systemImage)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Theme.kicker)
                .frame(width: 22)
            Text(exercise.name)
                .font(.alegreyaSans(18, weight: .bold))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Text(exercise.target)
                .font(.alegreyaSans(16, weight: .medium))
                .foregroundStyle(Theme.inkSecondary)
                .monospacedDigit()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .heavy))
                .foregroundStyle(Theme.outline.opacity(0.6))
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(exercise.name), \(exercise.target)")
        .accessibilityHint("Edit or replace this exercise")
    }
}

extension RoutineExercise.Kind {
    var title: String {
        switch self {
        case .lift: "Sets & reps"
        case .distance: "Distance"
        case .duration: "Time"
        }
    }

    var systemImage: String {
        switch self {
        case .lift: "dumbbell.fill"
        case .distance: "figure.run"
        case .duration: "stopwatch.fill"
        }
    }
}

// MARK: - Exercise editor

/// Replace, retune or remove one exercise, or add a new one.
struct ExerciseEditorSheet: View {
    let isNew: Bool
    let onSave: (RoutineExercise) -> Void
    let onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: RoutineExercise

    init(exercise: RoutineExercise?, onSave: @escaping (RoutineExercise) -> Void, onRemove: @escaping () -> Void) {
        isNew = exercise == nil
        self.onSave = onSave
        self.onRemove = onRemove
        _draft = State(initialValue: exercise ?? RoutineExercise(kind: .lift, name: ""))
    }

    private var trimmedName: String { draft.name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        SheetScaffold(title: isNew ? "Add exercise" : "Edit exercise", closeLabel: "Cancel") {
            KickerText("Goal")
                .padding(.bottom, 8)
            WoodSegmentedPicker(options: RoutineExercise.Kind.allCases, selection: $draft.kind) { $0.title }

            ParchmentField(title: draft.kind == .lift ? "Exercise" : "Activity", text: $draft.name,
                           prompt: "Pick below or type your own")
                .padding(.top, 20)
                .onChange(of: draft.name) { _, name in
                    if name.count > RoutineRules.exerciseNameLength {
                        draft.name = String(name.prefix(RoutineRules.exerciseNameLength))
                    }
                }

            values
                .padding(.top, 18)

            KickerText(suggestionsTitle)
                .padding(.top, 24)
                .padding(.bottom, 6)
            VStack(spacing: 0) {
                ForEach(suggestions, id: \.self) { name in
                    Button {
                        withAnimation(.snappy) { draft.name = name }
                    } label: {
                        HStack {
                            Text(name)
                                .font(.alegreyaSans(18, weight: .medium))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            if name == trimmedName {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 15, weight: .heavy))
                                    .foregroundStyle(Theme.positiveText)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    DashedDivider()
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { saveBar }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private var values: some View {
        switch draft.kind {
        case .lift:
            HStack(spacing: 12) {
                ValueStepper(title: "Sets", value: "\(draft.sets)", step: "1") {
                    draft.sets = max(draft.sets - 1, RoutineRules.sets.lowerBound)
                } onIncrement: {
                    draft.sets = min(draft.sets + 1, RoutineRules.sets.upperBound)
                }
                ValueStepper(title: "Reps", value: "\(draft.reps)", step: "1") {
                    draft.reps = max(draft.reps - 1, RoutineRules.reps.lowerBound)
                } onIncrement: {
                    draft.reps = min(draft.reps + 1, RoutineRules.reps.upperBound)
                }
            }
            ValueStepper(title: "Weight (lb)", value: draft.weightLb > 0 ? draft.weightLb.formatted() : "Any",
                         step: "5") {
                draft.weightLb = max(draft.weightLb - 5, RoutineRules.weightLb.lowerBound)
            } onIncrement: {
                draft.weightLb = min(draft.weightLb + 5, RoutineRules.weightLb.upperBound)
            }
            .padding(.top, 12)
            Text("Sets count toward the quest at \(draft.reps)+ reps"
                 + (draft.weightLb > 0 ? " and \(draft.weightLb.formatted())+ lb." : ", at any weight (or bodyweight)."))
                .font(.alegreyaSans(14))
                .foregroundStyle(Theme.inkSecondary)
                .padding(.top, 6)
        case .distance:
            ValueStepper(title: "Distance (km)", value: draft.km.formatted(), step: "0.5") {
                draft.km = max(draft.km - 0.5, RoutineRules.km.lowerBound)
            } onIncrement: {
                draft.km = min(draft.km + 0.5, RoutineRules.km.upperBound)
            }
            cardioNote
        case .duration:
            ValueStepper(title: "Minutes", value: "\(draft.minutes)", step: "5") {
                draft.minutes = max(draft.minutes - 5, RoutineRules.minutes.lowerBound)
            } onIncrement: {
                draft.minutes = min(draft.minutes + 5, RoutineRules.minutes.upperBound)
            }
            cardioNote
        }
    }

    private var cardioNote: some View {
        Text("Counts all cardio you log that day, from Apple Health.")
            .font(.alegreyaSans(14))
            .foregroundStyle(Theme.inkSecondary)
            .padding(.top, 6)
    }

    private var group: [String] {
        let names = ExerciseLibrary.groups.filter { $0.kind == draft.kind }.flatMap(\.exercises)
        var seen = Set<String>()
        return names.filter { seen.insert($0).inserted }
    }

    /// Everything of this kind, narrowed by what's typed unless it's already a library name.
    private var suggestions: [String] {
        let query = trimmedName.lowercased()
        if query.isEmpty || group.contains(trimmedName) { return group }
        let matches = group.filter { $0.lowercased().contains(query) }
        return matches.isEmpty ? group : matches
    }

    private var suggestionsTitle: String {
        if isNew { return "Choose an exercise" }
        return group.contains(trimmedName) || trimmedName.isEmpty ? "Replace with" : "Suggestions"
    }

    private var saveBar: some View {
        VStack(spacing: 10) {
            Button {
                var saved = draft
                saved.name = trimmedName
                onSave(saved)
                dismiss()
            } label: {
                Label(isNew ? "Add exercise" : "Save exercise", systemImage: "checkmark")
            }
            .buttonStyle(.chunky(.emerald))
            .disabled(trimmedName.isEmpty)

            if !isNew {
                Button(role: .destructive) {
                    onRemove()
                    dismiss()
                } label: {
                    Text("Remove exercise")
                        .font(.alegreya(17, weight: .heavy))
                        .foregroundStyle(Theme.waxRed)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(
            Theme.noteParchment
                .overlay(alignment: .top) { Rectangle().fill(Theme.outline).frame(height: 2) }
                .ignoresSafeArea()
        )
    }
}

#Preview("Editor") {
    @Previewable @State var routine = RoutinePreset.all[0].routine
    ScrollView {
        RoutineEditor(routine: $routine).padding()
    }
    .background(WoodBackground())
    .environment(GameStore.preview)
}
