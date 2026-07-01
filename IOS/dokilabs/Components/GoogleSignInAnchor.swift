import SwiftUI
import UIKit

/// SwiftUI에서 Google 로그인 시트를 띄울 UIViewController 앵커
struct GoogleSignInAnchor: UIViewControllerRepresentable {
    @Binding var viewController: UIViewController?

    func makeCoordinator() -> Coordinator {
        Coordinator(viewController: $viewController)
    }

    func makeUIViewController(context: Context) -> SignInAnchorViewController {
        let controller = SignInAnchorViewController()
        controller.onResolve = { viewController in
            context.coordinator.viewController = viewController
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: SignInAnchorViewController, context: Context) {
        uiViewController.onResolve = { viewController in
            context.coordinator.viewController = viewController
        }
        if uiViewController.view.window != nil {
            context.coordinator.viewController = uiViewController
        }
    }

    final class Coordinator {
        var viewController: UIViewController? {
            didSet { binding.wrappedValue = viewController }
        }

        private let binding: Binding<UIViewController?>

        init(viewController: Binding<UIViewController?>) {
            binding = viewController
        }
    }
}

final class SignInAnchorViewController: UIViewController {
    var onResolve: ((UIViewController) -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        onResolve?(self)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if view.window != nil {
            onResolve?(self)
        }
    }
}

extension UIViewController {
    static func keyWindowRoot() -> UIViewController? {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else {
            return nil
        }

        let window = scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first
        guard let root = window?.rootViewController else { return nil }
        return topMost(from: root)
    }

    static func topMost(from controller: UIViewController) -> UIViewController {
        if let presented = controller.presentedViewController {
            return topMost(from: presented)
        }
        if let navigation = controller as? UINavigationController,
           let visible = navigation.visibleViewController {
            return topMost(from: visible)
        }
        if let tab = controller as? UITabBarController,
           let selected = tab.selectedViewController {
            return topMost(from: selected)
        }
        return controller
    }
}
