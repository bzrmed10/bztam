import SwiftData
import SwiftUI
import UIKit

/// Move money between two categories for this month only (next month starts from the normal budgets again).
struct MoveMoneySheet: View {
    let category: BudgetCategory
    let period: BudgetPeriod

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<BudgetCategory> { !$0.isArchived }, sort: \BudgetCategory.order) private var categories: [BudgetCategory]
    @State private var giving = true
    @State private var otherID: UUID?
    @State private var addingCategory = false
    @State private var amount = AmountInput()

    private var others: [BudgetCategory] { categories.filter { $0.id != category.id } }
    /// Where the money comes from: this category when giving, the chosen one when taking.
    private var source: BudgetCategory? { giving ? category : others.first { $0.id == otherID } }
    /// What the source has this month: you can't move more than that (otherwise budget would appear out of nowhere).
    private var available: Centimes? { source?.budget(in: period) }
    private var tooMuch: Bool { (available.map { amount.centimes > $0 }) ?? false }
    private var canSave: Bool { amount.centimes > 0 && otherID != nil && !tooMuch }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                CircleIconButton(symbol: "xmark", label: L10n.t("Close")) { dismiss() }
                SegmentedPill(options: [(true, L10n.t("Give")), (false, L10n.t("Take"))], selection: $giving)
                    .frame(maxWidth: 200)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.t("Move")).font(.bzTitleXL).tracking(-0.6)
                Text(giving ? L10n.t("From %@ to another category, for this month only.", category.displayName)
                            : L10n.t("From another category to %@, for this month only.", category.displayName))
                    .font(.bzCaption).foregroundStyle(Theme.Colors.inkMuted)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(amount.display())
                    .font(.scaled(size: 56, weight: .heavy).monospacedDigit())
                    .tracking(-1.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: amount.display())
                Text(Money.currencySymbol).font(.scaled(size: 22, weight: .bold)).foregroundStyle(Theme.Colors.inkMuted)
            }
            .environment(\.layoutDirection, .leftToRight)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(L10n.t("Amount"))
            if let source, let available, tooMuch {
                Text(available == 0 ? L10n.t("%@ has nothing left to move this month.", source.displayName)
                                    : L10n.t("%@ has %@ this month.", source.displayName, Money.format(available)))
                    .font(.bzCaption.weight(.semibold))
                    .foregroundStyle(Theme.Colors.negative)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
                    .accessibilityIdentifier("move.tooMuch")
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(giving ? L10n.t("To") : L10n.t("From")).font(.scaled(size: 13, weight: .semibold)).foregroundStyle(Theme.Colors.inkMuted)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(others) { c in
                            Chip(title: c.displayName, selected: otherID == c.id) { otherID = c.id }
                        }
                        AddChip { addingCategory = true }
                    }
                    .padding(.horizontal, Theme.Space.l)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -Theme.Space.l)
            }
            Spacer(minLength: 0)
            KeypadView { amount.press($0) }
            Button(L10n.t("Move")) { move() }
                .buttonStyle(.pillPrimary)
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.5)
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.top, Theme.Space.m)
        .padding(.bottom, Theme.Space.s)
        .foregroundStyle(Theme.Colors.ink)
        .background(Theme.Colors.canvas)
        .presentationDetents([.large])
        .sheet(isPresented: $addingCategory) {
            CategoryEditSheet(category: nil, nextOrder: (categories.map(\.order).max() ?? 0) + 1) { otherID = $0.id }
        }
    }

    private func move() {
        guard let other = others.first(where: { $0.id == otherID }), !tooMuch else { return }
        let key = BudgetCategory.periodKey(period)
        let value = amount.centimes
        let from = giving ? category : other
        let to = giving ? other : category
        var fromAdjustments = from.periodAdjustments
        fromAdjustments[key, default: 0] -= value
        from.periodAdjustments = fromAdjustments
        var toAdjustments = to.periodAdjustments
        toAdjustments[key, default: 0] += value
        to.periodAdjustments = toAdjustments
        try? context.save()
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        dismiss()
    }
}
