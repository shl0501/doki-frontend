import SwiftUI
import UIKit

/// SwiftUI에서 Google 로그인 시트를 띄울 UIViewController 앵커
struct GoogleSignInAnchor: UIViewControllerRepresentable {
    @Binding var viewController: UIViewController?

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.isUserInteractionEnabled = false
        DispatchQueue.main.async {
            viewController = controller
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        viewController = uiViewController
    }
}
