import SwiftUI

struct PlansView: View {
    let onBack: () -> Void

    @State private var currentPlanID = "free"
    @State private var selectedPlanID = "premium"

    private var plans: [SubscriptionPlan] { SampleData.subscriptionPlans }

    private var selectedPlan: SubscriptionPlan {
        plans.first { $0.id == selectedPlanID } ?? plans[0]
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    intro

                    ForEach(plans) { plan in
                        planCard(plan)
                    }

                    Text("구독은 언제든 해지할 수 있어요. 결제는 App Store 계정으로 청구됩니다.")
                        .font(.app(12))
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 20)
            }

            ctaBar
        }
        .background(AppTheme.background)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)

            Text("멤버십")
                .font(.app(20, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)

            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("매일 더 많은 크레딧,\n무제한 영상통화까지")
                .font(.app(22, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            Text("플랜을 올릴수록 출석 크레딧과 혜택이 커져요")
                .font(.app(13))
                .foregroundStyle(AppTheme.secondaryText)
        }
        .padding(.bottom, 4)
    }

    private func planCard(_ plan: SubscriptionPlan) -> some View {
        let selected = plan.id == selectedPlanID
        let isCurrent = plan.id == currentPlanID
        let accent = accentColor(plan)

        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                selectedPlanID = plan.id
            }
        } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 8) {
                    Text(plan.name)
                        .font(.app(19, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)

                    if let badge = plan.badge {
                        Text(badge)
                            .font(.app(12, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(accent, in: Capsule())
                    }

                    Spacer()

                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(selected ? accent : AppTheme.border)
                }

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(plan.priceLabel)
                        .font(.app(24, weight: .bold))
                        .foregroundStyle(AppTheme.primaryText)
                    if let period = plan.periodLabel {
                        Text(period)
                            .font(.app(13, weight: .medium))
                            .foregroundStyle(AppTheme.secondaryText)
                    }
                    Spacer()
                    creditBadge(plan, accent: accent)
                }

                Text(plan.tagline)
                    .font(.app(13))
                    .foregroundStyle(AppTheme.secondaryText)

                Divider().overlay(AppTheme.border)

                VStack(alignment: .leading, spacing: 8) {
                    ForEach(plan.features, id: \.self) { feature in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(accent)
                                .frame(width: 16, height: 16)
                            Text(feature)
                                .font(.app(13))
                                .foregroundStyle(AppTheme.primaryText)
                            Spacer(minLength: 0)
                        }
                    }
                }

                if isCurrent {
                    Text("현재 이용 중")
                        .font(.app(12, weight: .bold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(AppTheme.mutedFill, in: Capsule())
                }
            }
            .padding(18)
            .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .stroke(selected ? accent : AppTheme.border, lineWidth: selected ? 2 : 1)
            }
            .shadow(color: selected ? accent.opacity(0.18) : .clear, radius: 12, y: 4)
        }
        .buttonStyle(.plain)
    }

    private func creditBadge(_ plan: SubscriptionPlan, accent: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 11, weight: .bold))
            Text(LocaleStore.text("매일 {n}").replacingOccurrences(of: "{n}", with: "\(plan.dailyCredits)"))
                .font(.app(12, weight: .bold))
        }
        .foregroundStyle(accent)
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(accent.opacity(0.12), in: Capsule())
    }

    private var ctaBar: some View {
        let isCurrent = selectedPlanID == currentPlanID
        let plan = selectedPlan
        let accent = accentColor(plan)

        return VStack(spacing: 0) {
            Divider().overlay(AppTheme.border)

            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                    currentPlanID = selectedPlanID
                }
            } label: {
                Text(isCurrent ? "현재 이용 중인 플랜" : LocaleStore.text("{name} 시작하기").replacingOccurrences(of: "{name}", with: "\(plan.name)"))
                    .font(.app(16, weight: .bold))
                    .foregroundStyle(isCurrent ? AppTheme.secondaryText : .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background(isCurrent ? AppTheme.mutedFill : accent, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isCurrent)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 10)
        }
        .background(AppTheme.background)
    }

    private func accentColor(_ plan: SubscriptionPlan) -> Color {
        if plan.id == "free" {
            return AppTheme.secondaryText
        }
        return Color(hue: plan.hue, saturation: 0.6, brightness: 0.68)
    }
}

#Preview {
    PlansView(onBack: {})
}
