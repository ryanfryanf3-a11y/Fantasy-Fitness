//
//  ValueStepper.swift
//  Fantasy Fitness
//

import SwiftUI

/// − value + control with 44 pt buttons.
struct ValueStepper: View {
    let title: String
    let value: String
    let step: String
    let onDecrement: () -> Void
    let onIncrement: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.alegreyaSans(14, weight: .bold))
                .foregroundStyle(Theme.inkSecondary)
            HStack(spacing: 0) {
                stepButton("minus", label: "Decrease \(title.lowercased()) by \(step)", action: onDecrement)
                Text(value)
                    .font(.alegreyaSans(24, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    .contentTransition(.numericText())
                stepButton("plus", label: "Increase \(title.lowercased()) by \(step)", action: onIncrement)
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.checkboxFill))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.outline, lineWidth: 2.5))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title), \(value)")
    }

    private func stepButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy(duration: 0.15)) { action() }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .frame(width: 48, height: 52)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }
}
