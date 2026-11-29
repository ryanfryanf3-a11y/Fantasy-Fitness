//
//  RoutineSheet.swift
//  Fantasy Fitness
//
//  The player's class and routine, opened from the class button on the Quest Board.
//  Edit any day or exercise, or switch to another preset. Saving needs a connection;
//  today's daily quest follows the new routine unless it's already complete.
//

import SwiftUI

/// The class button on the Quest Board: emblem, class and routine; opens RoutineSheet.
struct ClassRoutineButton: View {
    let profile: PlayerProfile
    let routine: Routine?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ClassEmblem(guildClass: profile.guildClass, size: 46)
                VStack(alignment: .leading, spacing: 1) {
                    Text(profile.guildClass.name)
                        .font(.alegreya(20, weight: .heavy))
                        .foregroundStyle(Theme.cream)
                    Text(subtitle)
                        .font(.alegreyaSans(15, weight: .medium))
                        .foregroundStyle(Theme.cream.opacity(0.8))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    Text("Routine")
                        .font(.alegreyaSans(16, weight: .bold))
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .heavy))
                }
                .foregroundStyle(Theme.gold)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 64)
            .cartoonBackground(RoundedRectangle(cornerRadius: 14), fill: Theme.darkerWood,
                               outline: Theme.darkestWood, shadowOffset: 4)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(profile.guildClass.name). \(subtitle)")
        .accessibilityHint("Shows and edits your routine")
        .accessibilityAddTraits(.isButton)
    }

    private var subtitle: String {
        guard let routine else { return "Pick a routine for your daily quests" }
        return "\(routine.name) · \(routine.weekLabel())"
    }
}

struct RoutineSheet: View {
    @Environment(GameStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Routine?
    @State private var choosingPreset = false
    @State private var isSaving = false

    private var profile: PlayerProfile { store.player }

    var body: some View {
        NavigationStack {
            BoardScreen(isRoot: false) {
                BoardSign(title: "Your Routine", fontSize: 38)
                header

                if let draftBinding = Binding($draft), !choosingPreset {
                    RoutineEditor(routine: draftBinding, showsToday: draft?.presetID == store.routine?.presetID
                                  && store.routine?.cycleStart != nil)
                    Button {
                        withAnimation(.snappy) { choosingPreset = true }
                    } label: {
                        Label("Switch to another routine", systemImage: "arrow.triangle.2.circlepath")
                    }
                    .buttonStyle(.chunky(.wood, minHeight: 50, fontSize: 18))
                } else {
                    presets
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .font(.alegreya(17, weight: .heavy))
                        .foregroundStyle(Theme.gold)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if draft != nil && !choosingPreset { saveBar }
            }
        }
        .onAppear {
            if draft == nil { draft = store.routine }
        }
        .interactiveDismissDisabled(hasChanges)
    }

    private var header: some View {
        ParchmentCard(padding: 18) {
            HStack(spacing: 14) {
                ClassEmblem(guildClass: profile.guildClass, size: 60)
                VStack(alignment: .leading, spacing: 2) {
                    KickerText("\(profile.rank)-rank \(profile.guildClass.name) · \(profile.guildClass.focus)")
                    Text(store.routine?.name ?? "No routine yet")
                        .font(.alegreya(24, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                    if let routine = store.routine {
                        Text("\(routine.weekLabel()) · \(routine.frequency)")
                            .font(.alegreyaSans(16))
                            .foregroundStyle(Theme.inkSecondary)
                    }
                }
            }
            if let routine = store.routine, let today = routine.position()?.dayIndex {
                Text("Today: \(routine.days[today].name)")
                    .font(.alegreyaSans(17, weight: .bold))
                    .foregroundStyle(Theme.positiveText)
                    .padding(.top, 10)
            }
            Text("Your daily quests come from this routine. Changes apply to today's quest too, unless you've already finished it.")
                .font(.alegreyaSans(15))
                .foregroundStyle(Theme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
    }

    @ViewBuilder
    private var presets: some View {
        ParchmentCard(padding: 18) {
            NoteHeading(title: "\(profile.guildClass.name) routines",
                        subtitle: store.routine == nil
                            ? "Pick a starting point, then change anything you like."
                            : "Switching starts the cycle again at week 1, day 1. Your current edits are replaced.")
            if draft != nil {
                Button("Keep editing my routine") {
                    withAnimation(.snappy) { choosingPreset = false }
                }
                .font(.alegreyaSans(17, weight: .bold))
                .foregroundStyle(Theme.waxRed)
                .frame(minHeight: 44)
                .padding(.top, 4)
            }
        }
        RoutinePresetList(guildClass: profile.guildClass, selectedID: draft?.presetID) { preset in
            withAnimation(.snappy) {
                draft = preset.routine
                choosingPreset = false
            }
        }
    }

    private var hasChanges: Bool {
        guard let draft else { return false }
        return draft != store.routine
    }

    private var problem: String? {
        draft.flatMap(RoutineRules.problem(with:))
    }

    private var saveBar: some View {
        VStack(spacing: 8) {
            if let problem {
                Text(problem)
                    .font(.alegreyaSans(14, weight: .medium))
                    .foregroundStyle(Theme.cream)
                    .multilineTextAlignment(.center)
            }
            Button {
                guard let draft else { return }
                Task {
                    isSaving = true
                    if await store.saveRoutine(draft) { dismiss() }
                    isSaving = false
                }
            } label: {
                if isSaving {
                    ProgressView().tint(Theme.cream)
                } else {
                    Label("Save routine", systemImage: "checkmark")
                }
            }
            .buttonStyle(.chunky(.emerald))
            .disabled(isSaving || !hasChanges || problem != nil)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(
            Theme.darkerWood
                .overlay(alignment: .top) { Rectangle().fill(Theme.darkestWood).frame(height: 3) }
                .ignoresSafeArea()
        )
    }
}

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) { RoutineSheet() }
        .environment(GameStore.preview)
}
