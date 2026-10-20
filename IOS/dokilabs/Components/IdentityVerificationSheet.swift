import SwiftUI
import UIKit
import WebKit

/// 앱 안 본인인증이 끝난 모양. 시트를 연 화면이 상태를 다시 읽고 알림을 띄운다.
enum IdentityVerificationOutcome: Equatable {
    case verified(isAdult: Bool, bonusCredits: Int)
    /// 사용자가 닫았거나 채널이 아직 없다 — 이미 이유를 봤으니 따로 말하지 않는다.
    case cancelled
    case failed(String)

    /// 시트가 닫힌 뒤 화면이 띄울 말. 없으면 조용히 닫는다.
    var message: String? {
        switch self {
        case let .verified(isAdult, bonusCredits):
            var lines = [LocaleStore.text("본인인증이 완료됐어요")]
            if !isAdult { lines.append(LocaleStore.text("성인 콘텐츠는 만 19세가 되는 해부터 볼 수 있어요.")) }
            if bonusCredits > 0 {
                lines.append(
                    LocaleStore.text("사전신청 보너스 {n} 크레딧이 지급됐어요")
                        .replacingOccurrences(of: "{n}", with: "\(bonusCredits)")
                )
            }
            return lines.joined(separator: "\n")
        case .cancelled:
            return nil
        case let .failed(message):
            return message
        }
    }
}

/// 휴대폰 본인인증(KCP) — 앱 안 WKWebView 시트. 외부 브라우저(Safari)로 나가지 않는다.
///
/// 서버 페이지(`/api/v1/identity/app-verify`)가 필수 동의 체크와 포트원 본인인증창을 맡는다.
/// 이 시트는 약속된 두 주소(`IdentityVerificationRoute`)를 가로채 자기 토큰으로 동의를 남기고
/// 결과를 확정한다. 페이지에는 토큰을 넘기지 않는다. PASS·통신사 앱 스킴은 `UIApplication.open` 으로
/// 넘긴다(`canOpenURL` 을 쓰지 않으므로 `LSApplicationQueriesSchemes` 는 필요 없다).
struct IdentityVerificationSheet: View {
    let onFinish: (IdentityVerificationOutcome) -> Void

    @State private var busy = false

    var body: some View {
        NavigationStack {
            ZStack {
                IdentityVerificationWebView(busy: $busy, onFinish: onFinish)
                    .ignoresSafeArea(edges: .bottom)
                if busy {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    ProgressView().tint(.white)
                }
            }
            .navigationTitle(Text("본인인증"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onFinish(.cancelled)
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .disabled(busy)
                    .accessibilityLabel(Text("닫기"))
                }
            }
        }
        .interactiveDismissDisabled(busy)
    }
}

private struct IdentityVerificationWebView: UIViewRepresentable {
    @Binding var busy: Bool
    let onFinish: (IdentityVerificationOutcome) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        context.coordinator.webView = webView
        webView.load(URLRequest(url: IdentityVerificationRoute.pageURL()))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var parent: IdentityVerificationWebView
        weak var webView: WKWebView?
        /// 같은 결과 주소가 두 번 와도 한 번만 처리한다.
        private var handled = Set<String>()

        init(_ parent: IdentityVerificationWebView) { self.parent = parent }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
        ) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            switch IdentityVerificationRoute.classify(url) {
            case .load:
                decisionHandler(.allow)
            case let .external(target):
                decisionHandler(.cancel)
                UIApplication.shared.open(target) { [weak self] opened in
                    guard !opened else { return }
                    Task { @MainActor in
                        self?.showInline(LocaleStore.text("인증 앱을 열지 못했어요."))
                    }
                }
            case let .consent(id):
                decisionHandler(.cancel)
                guard handled.insert(url.absoluteString).inserted else { return }
                recordConsentThenStart(id: id)
            case let .done(id, code, message):
                decisionHandler(.cancel)
                guard handled.insert(url.absoluteString).inserted else { return }
                finish(id: id, code: code, message: message)
            }
        }

        /// KCP·포트원이 새 창(`target=_blank`·`window.open`)으로 여는 것도 이 WebView 에서 잇는다.
        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil || navigationAction.targetFrame?.isMainFrame == false {
                webView.load(navigationAction.request)
            }
            return nil
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor () -> Void
        ) {
            presentAlert(message: message, cancellable: false) { _ in completionHandler() }
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor (Bool) -> Void
        ) {
            presentAlert(message: message, cancellable: true, completion: completionHandler)
        }

        private func recordConsentThenStart(id: String) {
            parent.busy = true
            Task { @MainActor in
                defer { parent.busy = false }
                do {
                    try await IdentityAPI.recordConsent(identityVerificationID: id)
                    webView?.load(URLRequest(url: IdentityVerificationRoute.startURL(id: id)))
                } catch {
                    AppTrace.record(error, context: "본인인증 동의 기록")
                    handled.removeAll()
                    showInline(LocaleStore.text("동의를 저장하지 못했어요. 잠시 후 다시 시도해 주세요."))
                    webView?.load(URLRequest(url: IdentityVerificationRoute.pageURL()))
                }
            }
        }

        private func finish(id: String?, code: String?, message: String?) {
            if let code {
                switch code {
                case "USER_CANCEL", "IDENTITY_UNAVAILABLE":
                    parent.onFinish(.cancelled)
                default:
                    let base = LocaleStore.text("본인인증이 완료되지 않았어요.")
                    parent.onFinish(.failed(message.map { "\(base)\n\($0)" } ?? base))
                }
                return
            }
            guard let id else {
                parent.onFinish(.failed(LocaleStore.text("본인인증 결과를 확인하지 못했어요. 잠시 후 다시 시도해 주세요.")))
                return
            }
            parent.busy = true
            Task { @MainActor in
                do {
                    let result = try await IdentityAPI.verify(identityVerificationID: id)
                    parent.busy = false
                    parent.onFinish(.verified(isAdult: result.isAdult, bonusCredits: result.preregisterBonusCredits ?? 0))
                } catch let failure as IdentityAPI.Failure {
                    parent.busy = false
                    parent.onFinish(.failed(failure.message))
                } catch {
                    AppTrace.record(error, context: "본인인증 확정")
                    parent.busy = false
                    parent.onFinish(.failed(LocaleStore.text("본인인증 결과를 확인하지 못했어요. 잠시 후 다시 시도해 주세요.")))
                }
            }
        }

        private func showInline(_ message: String) {
            presentAlert(message: message, cancellable: false) { _ in }
        }

        private func presentAlert(message: String, cancellable: Bool, completion: @escaping @MainActor (Bool) -> Void) {
            guard let presenter = webView?.window?.rootViewController?.topMostPresented else {
                completion(false)
                return
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            if cancellable {
                alert.addAction(UIAlertAction(title: LocaleStore.text("취소"), style: .cancel) { _ in completion(false) })
            }
            alert.addAction(UIAlertAction(title: LocaleStore.text("확인"), style: .default) { _ in completion(true) })
            presenter.present(alert, animated: true)
        }
    }
}

private extension UIViewController {
    var topMostPresented: UIViewController {
        var current = self
        while let next = current.presentedViewController, !next.isBeingDismissed { current = next }
        return current
    }
}
