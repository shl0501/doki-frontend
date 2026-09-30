import SwiftUI

/// 모닝콜 전용 화면. 여자친구별로 신청·해지하고 기상 시각을 고른다.
///
/// MY 탭에는 요약 한 줄만 두고 목록은 통째로 여기로 뺐다. 캐릭터가 늘어도
/// MY 탭 높이는 그대로고, 바로 아래 '내 여자친구' 줄과 같은 얼굴이 두 번 나오지도 않는다.
struct MorningCallView: View {
    let onBack: () -> Void
    var onExplore: () -> Void = {}

    @ObservedObject private var morningCalls = MorningCallStore.shared
    @State private var girlfriends: [InterestedCharacter] = []
    @State private var isLoaded = false
    /// 시각을 고르는 시트의 대상. nil 이면 닫힌 상태다.
    @State private var target: InterestedCharacter?

    private var activeCount: Int {
        girlfriends.filter { morningCalls.isOn($0.id) }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if let notice = morningCalls.migrationNotice {
                Text(notice).font(.app(12)).foregroundStyle(AppTheme.secondaryText).padding(.horizontal, 20)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    intro

                    if girlfriends.isEmpty {
                        emptyState
                        if isLoaded { Button("캐릭터 둘러보기", action: onExplore) }
                    } else {
                        list
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .background(AppTheme.background)
        .task { await morningCalls.refresh(); await load() }
        .alert("모닝콜", isPresented: Binding(get: { morningCalls.errorMessage != nil }, set: { if !$0 { morningCalls.errorMessage = nil } })) {
            Button("확인", role: .cancel) { morningCalls.errorMessage = nil }
        } message: { Text(morningCalls.errorMessage ?? "") }
        .sheet(item: $target) { girlfriend in
            MorningCallSheet(girlfriend: girlfriend, onClose: { target = nil })
        }
    }

    private func load() async {
        let all = await InterestedCharacter.loadAll()
        isLoaded = true
        guard !all.isEmpty else { return }
        girlfriends = all.filter { RelationshipStage.isGirlfriend($0.id) }
        // 여자친구에서 내려간 캐릭터의 구독은 여기서 걷어낸다.
        await morningCalls.refresh()
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(AppTheme.primaryText)
            }
            .buttonStyle(.plain)

            Text("모닝콜")
                .font(.app(18, weight: .bold))
                .foregroundStyle(AppTheme.primaryText)

            Spacer()

            if activeCount > 0 {
                Text(MorningCall.monthlyTotalLabel(count: activeCount))
                    .font(.app(13, weight: .bold))
                    .foregroundStyle(AppTheme.secondaryText)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var intro: some View {
        HStack(spacing: 14) {
            Image(systemName: "sunrise.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.2), in: Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text("아침마다 여자친구가 깨워줘요")
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(.white)
                Text(AppConfig.paymentsEnabled ? "캐릭터마다 따로 신청해요 · \(MorningCall.priceLabel)" : "캐릭터마다 따로 신청해요")
                    .font(.app(12))
                    .foregroundStyle(.white.opacity(0.85))
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(MorningCall.gradient, in: RoundedRectangle(cornerRadius: 18))
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(girlfriends) { girlfriend in
                MorningCallRow(girlfriend: girlfriend) { target = girlfriend }
                if girlfriend.id != girlfriends.last?.id {
                    Divider().padding(.leading, 66)
                }
            }
        }
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
        }
    }

    /// 여자친구가 없을 때. 목록을 못 받아 온 것과 정말 없는 것을 구분해서 말한다.
    private var emptyState: some View {
        Text(isLoaded
             ? "아직 여자친구가 없어요.\n통화로 관계를 올리면 그때부터 신청할 수 있어요."
             : "불러오는 중이에요")
            .font(.app(13))
            .foregroundStyle(AppTheme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 10)
    }
}

/// 목록 한 줄. 신청 여부에 따라 오른쪽이 시각(알람 아이콘)이나 '신청' 버튼으로 갈린다.
private struct MorningCallRow: View {
    let girlfriend: InterestedCharacter
    let onTap: () -> Void

    @ObservedObject private var morningCalls = MorningCallStore.shared

    init(girlfriend: InterestedCharacter, onTap: @escaping () -> Void) {
        self.girlfriend = girlfriend
        self.onTap = onTap
    }

    var body: some View {
        let isOn = morningCalls.isOn(girlfriend.id)

        Button(action: onTap) {
            HStack(spacing: 12) {
                RemoteCharacterImage(
                    character: girlfriend.asCharacter, url: girlfriend.photoURL, isCircle: true
                )
                .frame(width: 42, height: 42)
                .overlay { Circle().stroke(AppTheme.border, lineWidth: 1) }

                VStack(alignment: .leading, spacing: 2) {
                    Text(girlfriend.name)
                        .font(.app(14, weight: .semibold))
                        .foregroundStyle(AppTheme.primaryText)
                        .lineLimit(1)
                    Text(isOn
                         ? "매일 \(morningCalls.schedule(for: girlfriend.id).label)"
                         : MorningCall.priceLabel)
                        .font(.app(12))
                        .foregroundStyle(AppTheme.secondaryText)
                }

                Spacer(minLength: 8)

                // 켜져 있으면 시각이 곧 상태다. 꺼져 있을 때만 '신청'이라고 불러 준다.
                if isOn {
                    Image(systemName: "alarm.waves.left.and.right.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(MorningCall.tint)
                } else {
                    Text("신청")
                        .font(.app(12, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(MorningCall.gradient, in: Capsule())
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 66)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 캐릭터 한 명의 신청·해지와 기상 시각.
private struct MorningCallSheet: View {
    let girlfriend: InterestedCharacter
    let onClose: () -> Void

    @ObservedObject private var morningCalls = MorningCallStore.shared

    init(girlfriend: InterestedCharacter, onClose: @escaping () -> Void) {
        self.girlfriend = girlfriend
        self.onClose = onClose
    }

    var body: some View {
        let isOn = morningCalls.isOn(girlfriend.id)
        let time = Binding(
            get: { morningCalls.schedule(for: girlfriend.id).asDate },
            set: {
                let schedule = MorningCallSchedule(from: $0)
                Task { await morningCalls.setSchedule(schedule, name: girlfriend.name, for: girlfriend.id) }
            }
        )

        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("\(girlfriend.name)의 모닝콜")
                    .font(.app(19, weight: .bold))
                    .foregroundStyle(AppTheme.primaryText)
                    .lineLimit(1)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(AppTheme.secondaryText)
                        .frame(width: 32, height: 32)
                        .background(AppTheme.mutedFill, in: Circle())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 12) {
                RemoteCharacterImage(
                    character: girlfriend.asCharacter, url: girlfriend.photoURL, isCircle: true
                )
                .frame(width: 52, height: 52)
                .overlay { Circle().stroke(AppTheme.border, lineWidth: 1) }

                Text("매일 아침 \(girlfriend.name.withParticle("이", "가")) 먼저 전화를 걸어요.")
                    .font(.app(13))
                    .foregroundStyle(AppTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // 신청 전에는 시각을 만져도 저장할 데가 없다. 켠 뒤에 고르게 순서를 잡는다.
            if isOn {
                DatePicker("기상 시각", selection: time, displayedComponents: .hourAndMinute)
                    .font(.app(14, weight: .medium))
                    .tint(MorningCall.tint)
                    .padding(.horizontal, 16)
                    .frame(height: 52)
                    .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16).stroke(AppTheme.border, lineWidth: 1)
                    }
            }

            if isOn, morningCalls.notificationsDenied {
                Label(
                    "알림이 꺼져 있어 모닝콜이 울리지 않아요. 설정 > 알림에서 켜주세요.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.app(12))
                .foregroundStyle(MorningCall.tint)
                .fixedSize(horizontal: false, vertical: true)
            }

            if let warning = morningCalls.deliveryWarning {
                Text(warning).font(.app(12)).foregroundStyle(MorningCall.tint)
            }
            if let error = morningCalls.errorMessage {
                Text(error).font(.app(12)).foregroundStyle(.red)
            }
            Spacer(minLength: 0)

            Button {
                if isOn {
                    Track.morningCall(characterID: girlfriend.id, subscribed: false)
                    Task { if await morningCalls.unsubscribe(girlfriend.id) { onClose() } }
                } else {
                    Track.morningCall(characterID: girlfriend.id, subscribed: true)
                    Task { await morningCalls.subscribe(
                        girlfriend.id, name: girlfriend.name, at: MorningCall.defaultSchedule
                    ) }
                }
            } label: {
                Text(isOn
                     ? "모닝콜 해지"
                     : (AppConfig.paymentsEnabled ? "\(MorningCall.priceLabel) 신청하기" : "신청하기"))
                    .font(.app(15, weight: .bold))
                    .foregroundStyle(isOn ? AppTheme.secondaryText : .white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if isOn {
                            RoundedRectangle(cornerRadius: 16)
                                .fill(AppTheme.mutedFill)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 16)
                                        .stroke(AppTheme.border, lineWidth: 1)
                                }
                        } else {
                            RoundedRectangle(cornerRadius: 16).fill(MorningCall.gradient)
                        }
                    }
            }
            .buttonStyle(.plain)

            Text("언제든 해지할 수 있어요.")
                .font(.app(12))
                .foregroundStyle(AppTheme.secondaryText.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .disabled(morningCalls.isSaving || morningCalls.isLoading)
        .overlay { if morningCalls.isSaving { ProgressView() } }
        .padding(20)
        .background(AppTheme.background)
        // 신청 전에는 내용이 짧아 medium 이 휑하다. 시각 선택이 붙는 순간만 키운다.
        .presentationDetents(isOn ? [.medium] : [.height(340)])
        .presentationDragIndicator(.visible)
    }
}
