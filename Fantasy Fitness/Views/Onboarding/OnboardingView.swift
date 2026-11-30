//
//  OnboardingView.swift
//  Fantasy Fitness
//

import SwiftUI

/// First-login setup, saved to the player's Supabase profile, in four steps: name,
/// bodyweight and class; one of the class's routine presets; that routine, which the
/// player can change; then the character's look, before entering the Guild Hall.
struct OnboardingView: View {
    let onFinish: () -> Void
    let onBack: () -> Void

    private enum Step {
        case profile, preset, customize, appearance
    }

    @Environment(GameStore.self) private var store
    @State private var step: Step = .profile
    @State private var selectedClass: GuildClass = .warrior
    @State private var displayName = ""
    @State private var bodyweight = ""
    @State private var routine: Routine?
    @State private var appearance = Appearance()
    @State private var isSaving = false

    var body: some View {
        BoardScreen {
            HStack {
                WoodIconButton(systemImage: "chevron.left",
                               accessibilityLabel: step == .profile ? "Back to title" : "Back", action: back)
                Spacer()
                Text(stepLabel)
                    .font(.alegreyaSans(15, weight: .bold))
                    .foregroundStyle(Theme.cream.opacity(0.85))
            }

            switch step {
            case .profile: profileStep
            case .preset: presetStep
            case .customize: customizeStep
            case .appearance: appearanceStep
            }
        }
        .id(step)
    }

    private var stepLabel: String {
        switch step {
        case .profile: "Step 1 of 4"
        case .preset: "Step 2 of 4"
        case .customize: "Step 3 of 4"
        case .appearance: "Step 4 of 4"
        }
    }

    private func back() {
        withAnimation(.snappy) {
            switch step {
            case .profile: onBack()
            case .preset: step = .profile
            case .customize: step = .preset
            case .appearance: step = .customize
            }
        }
    }

    // MARK: Step 1

    @ViewBuilder
    private var profileStep: some View {
        BoardSign(title: "Join the Guild", fontSize: 40)

        ParchmentCard {
            KickerText("Your adventurer")
            VStack(spacing: 14) {
                ParchmentField(title: "Name", text: $displayName, prompt: store.player.displayName,
                               contentType: .nickname)
                ParchmentField(title: "Bodyweight (lb, optional)", text: $bodyweight, prompt: "180",
                               keyboard: .decimalPad)
            }
            .padding(.top, 10)
            Text("Rank exams are set relative to bodyweight. It stays private.")
                .font(.alegreyaSans(14))
                .foregroundStyle(Theme.inkSecondary)
                .padding(.top, 6)

            KickerText("Choose your class")
                .padding(.top, 20)
            Text("Your class sets your training routine and bonus XP.")
                .font(.alegreyaSans(17))
                .foregroundStyle(Theme.inkSecondary)
                .padding(.top, 6)

            VStack(spacing: 12) {
                ForEach(GuildClass.allCases) { guildClass in
                    ClassOption(guildClass: guildClass, isSelected: guildClass == selectedClass) {
                        withAnimation(.snappy(duration: 0.2)) { selectedClass = guildClass }
                    }
                }
            }
            .padding(.top, 16)

            Button {
                UIApplication.shared.endEditing()
                if routine.flatMap({ RoutinePreset.preset(id: $0.presetID)?.guildClass }) != selectedClass {
                    routine = nil
                }
                withAnimation(.snappy) { step = .preset }
            } label: {
                Label("Choose a routine", systemImage: "chevron.right")
            }
            .buttonStyle(.chunky(.emerald))
            .padding(.top, 20)
        }
    }

    // MARK: Step 2

    @ViewBuilder
    private var presetStep: some View {
        BoardSign(title: "Pick a Routine", fontSize: 40)

        ParchmentCard(padding: 18) {
            HStack(spacing: 14) {
                ClassEmblem(guildClass: selectedClass, size: 52)
                NoteHeading(title: "\(selectedClass.name) routines",
                            subtitle: "Pick a starting point. Next you can swap exercises and change sets, reps or distances.")
            }
        }

        RoutinePresetList(guildClass: selectedClass, selectedID: routine?.presetID) { preset in
            // Keep edits when the same preset is picked again.
            if routine?.presetID != preset.id { routine = preset.routine }
            withAnimation(.snappy) { step = .customize }
        }
    }

    // MARK: Step 3

    @ViewBuilder
    private var customizeStep: some View {
        BoardSign(title: "Your Routine", fontSize: 40)

        if let binding = Binding($routine) {
            RoutineEditor(routine: binding)

            ParchmentCard(padding: 18) {
                if let problem = routine.flatMap(RoutineRules.problem(with:)) {
                    Text(problem)
                        .font(.alegreyaSans(15, weight: .medium))
                        .foregroundStyle(Theme.waxRed)
                        .padding(.bottom, 12)
                } else {
                    Text("You can change your routine any time from the Quest Board.")
                        .font(.alegreyaSans(15))
                        .foregroundStyle(Theme.inkSecondary)
                        .padding(.bottom, 12)
                }
                Button {
                    withAnimation(.snappy) { step = .appearance }
                } label: {
                    Label("Create your character", systemImage: "chevron.right")
                }
                .buttonStyle(.chunky(.emerald))
                .disabled(routine.flatMap(RoutineRules.problem(with:)) != nil)
            }
        }
    }

    // MARK: Step 4

    @ViewBuilder
    private var appearanceStep: some View {
        BoardSign(title: "Your Look", fontSize: 40)

        ParchmentCard(padding: 18) {
            AppearancePreview(appearance: appearance)
            AppearancePicker(appearance: $appearance)

            Text("You can change your look any time from the Character tab.")
                .font(.alegreyaSans(15))
                .foregroundStyle(Theme.inkSecondary)
                .padding(.top, 20)
                .padding(.bottom, 12)
            Button {
                Task { await save() }
            } label: {
                if isSaving {
                    ProgressView().tint(Theme.cream)
                } else {
                    Text("Enter the Guild Hall")
                }
            }
            .buttonStyle(.chunky(.emerald))
            .disabled(isSaving)
        }
    }
}

extension OnboardingView {
    private func save() async {
        guard let routine else { return }
        isSaving = true
        defer { isSaving = false }
        let weight = Double(bodyweight.replacingOccurrences(of: ",", with: "."))
        if await store.completeOnboarding(guildClass: selectedClass, displayName: displayName,
                                          bodyweightLb: weight.flatMap { (60...700).contains($0) ? $0 : nil },
                                          routine: routine, appearance: appearance) {
            onFinish()
        }
    }
}

private struct ClassOption: View {
    let guildClass: GuildClass
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ClassEmblem(guildClass: guildClass, size: 46)
                VStack(alignment: .leading, spacing: 0) {
                    Text(guildClass.name)
                        .font(.alegreya(19, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    Text(guildClass.focus)
                        .font(.alegreyaSans(15))
                        .foregroundStyle(Theme.inkSecondary)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(isSelected ? guildClass.palette.fill : Theme.outline.opacity(0.5))
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12)
                .fill(isSelected ? guildClass.palette.fill.opacity(0.15) : Theme.checkboxFill))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(isSelected ? guildClass.palette.border : Theme.outline.opacity(0.4),
                              lineWidth: isSelected ? 3 : 2))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    NavigationStack {
        OnboardingView(onFinish: {}, onBack: {})
    }
    .environment(GameStore.preview)
}
