import XCTest
import SwiftUI
@testable import dokilabs

@MainActor
final class GuestBrowsingTests: XCTestCase {
    private func installGuestFixture() {
        TokenStore.clear()
        TokenStore.isGuest = true
        TokenStore.accessToken = "local-guest-browsing-test"
        TokenStore.member = AuthMember(id: -511, email: nil, nickname: nil, birthDate: nil, gender: nil)
        TokenStore.isNewUser = true
    }

    func testReturningGuestDoesNotRequirePersonalInformation() async {
        installGuestFixture()
        defer { TokenStore.clear() }
        let auth = AuthManager()
        auth.bootstrap()
        await auth.ensureGuestSession()
        XCTAssertTrue(auth.canAccessApp)
        XCTAssertTrue(auth.isGuest)
        XCTAssertFalse(auth.isAuthenticated)
        XCTAssertFalse(auth.needsProfileSetup)
        XCTAssertFalse(auth.needsTermsConsent)
        XCTAssertFalse(auth.isConsentLoading)
    }

    func testBrowseActionEntersWithoutMemberProfile() async {
        installGuestFixture()
        defer { TokenStore.clear() }
        let auth = AuthManager()
        auth.continueAsGuest()
        await auth.ensureGuestSession()
        XCTAssertTrue(auth.canAccessApp)
        XCTAssertNil(auth.currentMember)
        XCTAssertFalse(auth.needsProfileSetup)
        XCTAssertFalse(auth.needsTermsConsent)
    }

    func testBrowsingCopyExistsInEverySupportedLanguage() {
        for locale in LocaleStore.supported where locale != "ko-KR" {
            for key in ["로그인 없이 둘러보기", "가입 없이 캐릭터와 공개 쇼츠를 둘러보세요", "만 16세 이상인가요?", "예, 만 16세 이상이에요"] {
                XCTAssertNotEqual(LocaleStore.text(key, locale: locale), key, "\(locale): \(key)")
            }
        }
    }

    // Save the actual SwiftUI login screen for review on both phone and tablet.
    func testLoginEnglishLayout() async throws { try await captureLogin(locale: "en-US", largeText: false) }
    func testLoginKoreanLargeTextLayout() async throws { try await captureLogin(locale: "ko-KR", largeText: true) }

    private func captureLogin(locale: String, largeText: Bool) async throws {
        let oldLocale = LocaleStore.preferred
        LocaleStore.preferred = locale
        defer { LocaleStore.preferred = oldLocale }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = scene.coordinateSpace.bounds
        let host = UIHostingController(rootView: LoginView()
            .environment(AuthManager())
            .environment(\.locale, Locale(identifier: locale))
            .environment(\.dynamicTypeSize, largeText ? .accessibility3 : .large))
        window.rootViewController = host
        window.windowLevel = .normal + 1
        window.isHidden = false
        defer { window.isHidden = true; window.rootViewController = nil }
        try await Task.sleep(for: .milliseconds(500))
        host.view.layoutIfNeeded()
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: image)
        attachment.name = "guest-entry-\(locale)-\(largeText ? "large" : "normal")-\(Int(window.bounds.width))"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
