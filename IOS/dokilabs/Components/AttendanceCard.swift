import SwiftUI

/// MY 탭 출석 카드. 크레딧 영역 바로 아래에 선다.
///
/// 꺼졌거나(`promo.attendance.enabled`) 상태를 못 읽었으면 아무것도 그리지 않는다 —
/// 반쯤 그려진 카드나 눌러도 반응 없는 버튼은 고장으로 읽힌다. 게스트는 부르는 쪽이 아예 빼 둔다.
struct AttendanceCard: View {
    /// 출석으로 잔액이 바뀌었다. MY 의 크레딧 칩이 따라온다.
    var onBalance: (Int) -> Void = { _ in }

    @State private var status: AttendanceStatus?
    @State private var claiming = false
    @State private var grantedToast: Int?
    @State private var failure: String?

    var body: some View {
        Group {
            if let status, status.isShowable {
                card(status)
            }
        }
        .task { await load() }
    }

    private func load() async {
        do {
            let loaded = try await AttendanceAPI.status()
            status = loaded
            if let balance = loaded.creditBalance { onBalance(balance) }
        } catch {
            status = nil
            AppTrace.record(error, context: "출석 상태")
        }
    }

    private func claim() {
        guard let current = status, !current.checkedToday, !claiming else { return }
        claiming = true
        failure = nil
        Task { @MainActor in
            defer { claiming = false }
            do {
                let result = try await AttendanceAPI.claim()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    status = current.applying(result)
                }
                if let balance = result.creditBalance {
                    onBalance(balance)
                    NotificationCenter.default.post(name: .creditBalanceChanged, object: balance)
                }
                if result.granted > 0 { showToast(result.granted) }
            } catch AttendanceAPIError.rejected(let code) where code == "ATTENDANCE_DISABLED" || code == "GUEST_NOT_ALLOWED" {
                // 서버가 막았다. 누를 수 없는 카드를 남겨 두지 않는다.
                withAnimation { status = nil }
            } catch {
                failure = LocaleStore.text("출석하지 못했어요. 잠시 후 다시 시도해 주세요.")
            }
        }
    }

    private func showToast(_ amount: Int) {
        withAnimation(.easeOut(duration: 0.2)) { grantedToast = amount }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            withAnimation(.easeIn(duration: 0.2)) { grantedToast = nil }
        }
    }

    private func card(_ status: AttendanceStatus) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Color.orange)
                Text(LocaleStore.text("출석 체크"))
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                Spacer(minLength: 4)
                if status.streak > 0 {
                    Text(LocaleStore.text("{n}일 연속").replacingOccurrences(of: "{n}", with: "\(status.streak)"))
                        .font(.app(11, weight: .semibold))
                        .foregroundStyle(AppTheme.secondaryText)
                }
            }

            HStack(spacing: 5) {
                ForEach(Array(status.rewards.enumerated()), id: \.offset) { index, reward in
                    dayCell(day: index + 1, reward: reward, state: status.cell(day: index + 1))
                }
            }

            if status.checkedToday {
                Text(LocaleStore.text("오늘 출석 완료 · 내일 또 만나요"))
                    .font(.app(13, weight: .semibold))
                    .foregroundStyle(AppTheme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(AppTheme.mutedFill, in: RoundedRectangle(cornerRadius: 12))
            } else {
                Button(action: claim) {
                    HStack(spacing: 6) {
                        if claiming { ProgressView().tint(.white) }
                        Text(LocaleStore.text("출석하고 {n}크레딧 받기").replacingOccurrences(of: "{n}", with: "\(status.todayReward)"))
                    }
                    .font(.app(14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Color.orange, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(claiming)
            }

            if let failure {
                Text(failure)
                    .font(.app(11))
                    .foregroundStyle(AppTheme.hangUpRed)
            }
        }
        .padding(14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1) }
        .overlay(alignment: .top) {
            if let grantedToast {
                Text(LocaleStore.text("+{n} 크레딧").replacingOccurrences(of: "{n}", with: "\(grantedToast)"))
                    .font(.app(13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Color.orange, in: Capsule())
                    .shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                    .offset(y: -14)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private func dayCell(day: Int, reward: Int, state: AttendanceStatus.Cell) -> some View {
        VStack(spacing: 4) {
            Text(LocaleStore.text("{n}일").replacingOccurrences(of: "{n}", with: "\(day)"))
                .font(.app(10, weight: .semibold))
                .foregroundStyle(state == .today ? Color.orange : AppTheme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            ZStack {
                Circle()
                    .fill(state == .claimed ? Color.orange.opacity(0.9) : AppTheme.mutedFill)
                    .frame(width: 30, height: 30)
                if state == .claimed {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(state == .today ? Color.orange : AppTheme.secondaryText.opacity(0.6))
                }
            }
            .overlay { if state == .today { Circle().stroke(Color.orange, lineWidth: 2).frame(width: 30, height: 30) } }
            Text("\(reward)")
                .font(.app(11, weight: .bold))
                .foregroundStyle(state == .upcoming ? AppTheme.secondaryText : AppTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(
            state == .today ? Color.orange.opacity(0.08) : Color.clear,
            in: RoundedRectangle(cornerRadius: 10)
        )
        .accessibilityElement(children: .combine)
    }
}
