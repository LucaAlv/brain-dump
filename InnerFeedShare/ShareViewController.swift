import SwiftUI
import UIKit

/// The share extension's principal class: shows `ShareView` and tells the sharing app when it's done.
final class ShareViewController: UIViewController {
    private lazy var model = ShareModel(items: (extensionContext?.inputItems ?? []).compactMap { $0 as? NSExtensionItem })

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareView(
            model: model,
            onSaved: { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) },
            onCancel: { [weak self] in self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled)) }
        ))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    /// Runs again whenever the model's `holdsSheet` changes.
    override func updateProperties() {
        super.updateProperties()
        isModalInPresentation = model.holdsSheet
    }
}
