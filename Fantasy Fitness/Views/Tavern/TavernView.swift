//
//  TavernView.swift
//  Fantasy Fitness
//

import SwiftUI

/// Community recipes and the player's own → Recipe detail → Log meal, rate, or upload.
/// Log a meal and Create recipe are sheets.
struct TavernView: View {
    private enum Shelf: Hashable, CaseIterable {
        case community, mine

        var title: String {
            switch self {
            case .community: "Community"
            case .mine: "My recipes"
            }
        }

        var emptyText: String {
            switch self {
            case .community: "No one has shared a recipe yet. Upload one of yours from My recipes."
            case .mine: "Recipes you create show up here. They stay private until you share them."
            }
        }
    }

    @Environment(GameStore.self) private var store

    @State private var shelf: Shelf = .community
    @State private var showingCreate = false
    @State private var showingLogMeal = false
    @State private var query = ""
    @State private var mealFilter: MealType?

    private var visibleRecipes: [Recipe] {
        guard shelf == .community else { return store.recipes.filter(\.isMine) }
        return store.recipes.filter { $0.isShared && (mealFilter == nil || $0.mealType == mealFilter)
            && $0.matches(query) }
    }

    private var isFiltering: Bool {
        mealFilter != nil || !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        BoardScreen {
            BoardSign(title: "Tavern")

            RationsCard(rations: store.rations)

            Button { showingLogMeal = true } label: {
                Label("Log a meal", systemImage: "fork.knife")
            }
            .buttonStyle(.chunky(.wax))

            WoodSegmentedPicker(options: Shelf.allCases, selection: $shelf, title: \.title)
                .padding(.top, 4)

            BoardSectionHeader(title: shelf.title) {
                Button { showingCreate = true } label: {
                    HeaderLinkLabel(title: "New recipe", systemImage: "plus")
                }
                .buttonStyle(.plain)
            }

            if shelf == .community {
                CommunitySearch(query: $query, mealFilter: $mealFilter)
            }

            if visibleRecipes.isEmpty {
                ParchmentCard(padding: 18) {
                    Text(shelf == .community && isFiltering
                         ? "No shared recipes match. Try another word or meal."
                         : shelf.emptyText)
                        .font(.alegreyaSans(16))
                        .foregroundStyle(Theme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(visibleRecipes) { recipe in
                NavigationLink(value: recipe) {
                    RecipeCard(recipe: recipe, showsSharing: shelf == .mine)
                }
                .buttonStyle(.plain)
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .navigationDestination(for: Recipe.self) { recipe in
            RecipeDetailView(recipe: recipe)
        }
        .sheet(isPresented: $showingCreate) {
            CreateRecipeSheet()
        }
        .sheet(isPresented: $showingLogMeal) {
            LogMealSheet()
        }
    }
}

/// Search box and meal filter for the Community shelf. Filters the shared recipes the
/// app already has, so it works offline too.
private struct CommunitySearch: View {
    @Binding var query: String
    @Binding var mealFilter: MealType?

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.inkSecondary)
                TextField("Search recipes", text: $query, prompt: Text("Name or ingredient, e.g. chicken")
                    .foregroundStyle(Theme.inkSecondary.opacity(0.7)))
                    .font(.alegreyaSans(18, weight: .medium))
                    .foregroundStyle(Theme.ink)
                    .tint(Theme.waxRed)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Theme.inkSecondary)
                            .frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.leading, 14)
            .padding(.trailing, query.isEmpty ? 14 : 2)
            .frame(minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 10).fill(Theme.checkboxFill))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.outline, lineWidth: 2.5))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip("All", isSelected: mealFilter == nil) { mealFilter = nil }
                    ForEach(MealType.allCases, id: \.self) { type in
                        chip(type.name, isSelected: mealFilter == type) {
                            mealFilter = mealFilter == type ? nil : type
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollClipDisabled()
        }
    }

    private func chip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.2)) { action() }
        } label: {
            TagChip(label: title, fill: isSelected ? Theme.gold : Theme.checkboxFill, fontSize: 16)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

extension Recipe {
    /// Every word of the query appears in the name, an ingredient, the meal or the macro
    /// profile ("chicken rice", "high protein", "breakfast").
    func matches(_ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let text = ([name, mealType.name, macros.calories > 0 ? macros.profileLabel : ""]
                    + ingredients.map(\.name)).joined(separator: " ")
        return words.allSatisfy { text.localizedStandardContains($0) }
    }
}

/// Today's macros against targets, framed as fuel.
private struct RationsCard: View {
    let rations: DailyRations

    var body: some View {
        ParchmentCard {
            NoteHeading(title: "Today's rations", subtitle: "Fuel for training and recovery")
            VStack(spacing: 12) {
                MacroBar(name: "Energy", eaten: rations.eaten.calories, target: rations.target.calories,
                         unit: "kcal", tint: Theme.vitality)
                MacroBar(name: "Protein", eaten: rations.eaten.protein, target: rations.target.protein,
                         unit: "g", tint: Theme.progressGreen)
                MacroBar(name: "Carbs", eaten: rations.eaten.carbs, target: rations.target.carbs,
                         unit: "g", tint: Theme.gold)
                MacroBar(name: "Fat", eaten: rations.eaten.fat, target: rations.target.fat,
                         unit: "g", tint: Theme.sapphire)
            }
            .padding(.top, 14)
        }
    }
}

private struct MacroBar: View {
    let name: String
    let eaten: Int
    let target: Int
    let unit: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name)
                    .font(.alegreyaSans(16, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("\(eaten.formatted()) / \(target.formatted()) \(unit)")
                    .font(.alegreyaSans(15, weight: .medium))
                    .foregroundStyle(Theme.inkSecondary)
                    .monospacedDigit()
            }
            ParchmentProgressBar(progress: Double(eaten) / Double(target), height: 10, tint: tint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(eaten) of \(target) \(unit)")
    }
}

private struct RecipeCard: View {
    let recipe: Recipe
    /// On My recipes, whether each one is shared or private.
    var showsSharing = false

    var body: some View {
        ParchmentCard(padding: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    KickerText("\(recipe.mealType.name) · \(recipe.minutes) min")
                    Text(recipe.name)
                        .font(.alegreya(21, weight: .heavy))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(Theme.inkSecondary)
                    .padding(.top, 6)
            }

            FlowLayout(spacing: 8) {
                if showsSharing {
                    TagChip(label: recipe.isShared ? "Shared" : "Private",
                            fill: recipe.isShared ? Theme.gold.opacity(0.35) : Theme.scrollRoll.opacity(0.35),
                            fontSize: 14)
                }
                if recipe.macros.calories > 0 {
                    TagChip(label: recipe.macros.profileLabel, fill: Theme.progressGreen.opacity(0.25), fontSize: 14)
                    TagChip(label: "\(recipe.macros.protein) g protein", fontSize: 14)
                    TagChip(label: "\(recipe.macros.calories) kcal", fontSize: 14)
                } else {
                    TagChip(label: "Macros pending", fontSize: 14)
                }
            }
            .padding(.top, 10)

            if recipe.isShared {
                HStack(spacing: 6) {
                    if recipe.ratings.isEmpty {
                        Text("No ratings yet")
                    } else {
                        StarRating(value: recipe.ratings.taste)
                        Text("Taste \(recipe.ratings.taste.formatted(.number.precision(.fractionLength(1)))) · \(recipe.ratings.countLabel)")
                    }
                }
                .font(.alegreyaSans(14, weight: .medium))
                .foregroundStyle(Theme.inkSecondary)
                .padding(.top, 10)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        TavernView()
    }
    .environment(GameStore.preview)
}
