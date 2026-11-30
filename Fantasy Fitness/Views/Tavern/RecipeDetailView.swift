//
//  RecipeDetailView.swift
//  Fantasy Fitness
//

import SwiftUI

struct RecipeDetailView: View {
    let recipe: Recipe

    @Environment(GameStore.self) private var store
    @State private var isLogged = false
    @State private var showingRating = false
    @State private var confirmingShare = false
    @State private var isSharing = false

    /// The store's copy, so new ratings show after a reload.
    private var latest: Recipe { store.recipes.first { $0.id == recipe.id } ?? recipe }


    var body: some View {
        BoardScreen(isRoot: false) {
            ParchmentScroll {
                KickerText("\(latest.mealType.name) · \(latest.minutes) min · serves \(latest.servings)")
                Text(latest.name)
                    .font(.alegreya(28, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 2)

                Text("Per serving")
                    .font(.alegreya(18))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 16)
                HStack(spacing: 8) {
                    MacroTile(value: "\(latest.macros.calories)", label: "kcal")
                    MacroTile(value: "\(latest.macros.protein) g", label: "protein")
                    MacroTile(value: "\(latest.macros.carbs) g", label: "carbs")
                    MacroTile(value: "\(latest.macros.fat) g", label: "fat")
                }
                .padding(.top, 8)

                Text("Ingredients")
                    .font(.alegreya(18))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 18)
                VStack(spacing: 0) {
                    // By position: two of the same food at the same amount are equal values.
                    ForEach(Array(latest.ingredients.enumerated()), id: \.offset) { _, ingredient in
                        HStack {
                            Text(ingredient.name)
                                .font(.alegreyaSans(17, weight: .medium))
                                .foregroundStyle(Theme.ink)
                            Spacer()
                            Text(amountText(ingredient))
                                .font(.alegreyaSans(16))
                                .foregroundStyle(Theme.inkSecondary)
                        }
                        .padding(.vertical, 10)
                        DashedDivider()
                    }
                }

                HStack(alignment: .firstTextBaseline) {
                    Text("Ratings")
                        .font(.alegreya(18))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if latest.isShared && !latest.ratings.isEmpty {
                        Text("Average of \(latest.ratings.countLabel)")
                            .font(.alegreyaSans(14, weight: .medium))
                            .foregroundStyle(Theme.inkSecondary)
                    }
                }
                .padding(.top, 18)
                VStack(spacing: 8) {
                    if !latest.isShared {
                        ratingNote("Private. Share it with the community and other players can rate it.")
                    } else if latest.ratings.isEmpty {
                        ratingNote(latest.isMine ? "No ratings yet. Other players can rate it now that it's shared."
                                                 : "No ratings yet. Be the first to rate it.")
                    } else {
                        ratingRow("Taste", latest.ratings.taste)
                        ratingRow("Ease", latest.ratings.ease)
                        ratingRow("Cost", latest.ratings.cost)
                    }
                    if let mine = latest.myRating {
                        ratingNote("Your rating: taste \(mine.taste), ease \(mine.ease), cost \(mine.cost)")
                    }
                    HStack {
                        Text("Macro profile")
                            .font(.alegreyaSans(16, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        TagChip(label: "\(latest.macros.profileLabel) · auto",
                                fill: Theme.progressGreen.opacity(0.25), fontSize: 14)
                    }
                }
                .padding(.top, 8)

                Button {
                    let logged = store.logMeal(latest)
                    withAnimation(.snappy) { isLogged = logged }
                } label: {
                    Label(isLogged ? "Logged to today's rations" : "Log meal",
                          systemImage: isLogged ? "checkmark" : "fork.knife")
                }
                .buttonStyle(.chunky(isLogged ? .emerald : .wax))
                .disabled(isLogged)
                .padding(.top, 22)

                if latest.canBeRated {
                    Button(latest.myRating == nil ? "Rate recipe" : "Change your rating") { showingRating = true }
                        .buttonStyle(.chunky(.wood))
                        .padding(.top, 12)
                }

                if latest.isMine {
                    Button {
                        if latest.isShared {
                            Task { await setShared(false) }
                        } else {
                            confirmingShare = true
                        }
                    } label: {
                        if isSharing {
                            ProgressView().tint(Theme.cream)
                        } else {
                            Label(latest.isShared ? "Remove from community" : "Share with the community",
                                  systemImage: latest.isShared ? "eye.slash" : "square.and.arrow.up")
                        }
                    }
                    .buttonStyle(.chunky(.wood))
                    .disabled(isSharing)
                    .padding(.top, 12)
                }
            }
        }
        .sheet(isPresented: $showingRating) {
            RateRecipeSheet(recipe: latest)
        }
        .confirmationDialog("Share \(latest.name) with the community?", isPresented: $confirmingShare,
                            titleVisibility: .visible) {
            Button("Share recipe") { Task { await setShared(true) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every player can see its name, ingredients and macros, log it and rate it. Ratings start blank.")
        }
    }

    private func setShared(_ shared: Bool) async {
        isSharing = true
        _ = await store.setShared(latest, shared)
        isSharing = false
    }

    private func ratingNote(_ text: String) -> some View {
        Text(text)
            .font(.alegreyaSans(15))
            .foregroundStyle(Theme.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Once a recipe has searched ingredients, typed-in ones are marked as not counted.
    private func amountText(_ ingredient: Ingredient) -> String {
        guard latest.ingredients.contains(where: \.isCounted), !ingredient.isCounted else { return ingredient.amount }
        return [ingredient.amount, "not counted"].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func ratingRow(_ axis: String, _ value: Double) -> some View {
        HStack {
            Text(axis)
                .font(.alegreyaSans(16, weight: .bold))
                .foregroundStyle(Theme.ink)
            Spacer()
            StarRating(value: value, size: 15)
            Text(value.formatted(.number.precision(.fractionLength(1))))
                .font(.alegreyaSans(15, weight: .bold))
                .foregroundStyle(Theme.inkSecondary)
                .monospacedDigit()
                .frame(width: 30, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// One macro value on a small parchment tile (recipe detail, Log a meal).
struct MacroTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 0) {
            Text(value)
                .font(.alegreyaSans(18, weight: .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.alegreyaSans(13))
                .foregroundStyle(Theme.inkSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)  // "protein" shrinks rather than breaking mid-word
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(RoundedRectangle(cornerRadius: 10).fill(Theme.checkboxFill))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.outline, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        RecipeDetailView(recipe: Recipe.samples[1])
    }
    .environment(GameStore.preview)
}
