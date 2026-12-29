import SwiftUI

/// Entry point of the share extension: hosts the form and closes the sheet.
#if os(iOS)
@objc(ShareViewController)
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareView(model: makeModel()))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}
#else
@objc(ShareViewController)
final class ShareViewController: NSViewController {
    override func loadView() {
        view = NSHostingView(rootView: ShareView(model: makeModel()))
        view.frame = NSRect(x: 0, y: 0, width: 440, height: 560)
        preferredContentSize = view.frame.size
    }
}
#endif

private extension ShareViewController {
    func makeModel() -> ShareModel {
        ShareModel(inputs: (extensionContext?.inputItems as? [NSExtensionItem]) ?? []) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }
}
