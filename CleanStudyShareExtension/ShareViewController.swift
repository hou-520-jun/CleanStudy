import UIKit
import UniformTypeIdentifiers
import CleanStudyCore

/// Share Sheet extension that accepts images or text from any iOS app,
/// writes them to the shared App Group inbox, and opens CleanStudy.
public final class ShareViewController: UIViewController {
    private let statusLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var didStartHandling = false

    public override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !didStartHandling else { return }
        didStartHandling = true
        handleSharedItems()
    }

    private func setupUI() {
        view.backgroundColor = .systemBackground

        let stack = UIStackView(arrangedSubviews: [spinner, statusLabel])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.text = "正在导入到 CleanStudy 净学..."
        statusLabel.font = .preferredFont(forTextStyle: .subheadline)
        statusLabel.textColor = .secondaryLabel
        spinner.startAnimating()

        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func handleSharedItems() {
        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else {
            finish(errorMessage: "未收到可导入的内容。")
            return
        }

        let providers = items.flatMap { $0.attachments ?? [] }

        if let imageProvider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }) {
            loadImageData(from: imageProvider)
            return
        }

        if let textProvider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) }) {
            loadText(from: textProvider)
            return
        }

        finish(errorMessage: "仅支持图片或纯文本内容。")
    }

    private func loadImageData(from provider: NSItemProvider) {
        provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] data, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    self.finish(errorMessage: error.localizedDescription)
                    return
                }
                guard let data else {
                    self.finish(errorMessage: "图片读取失败。")
                    return
                }
                do {
                    let inbox = AppGroupInbox()
                    try inbox.saveImageCapture(data, source: .shareExtension)
                    self.openMainAppAndFinish()
                } catch {
                    self.finish(errorMessage: error.localizedDescription)
                }
            }
        }
    }

    private func loadText(from provider: NSItemProvider) {
        provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { [weak self] item, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    self.finish(errorMessage: error.localizedDescription)
                    return
                }
                let text: String?
                if let str = item as? String {
                    text = str
                } else if let data = item as? Data {
                    text = String(data: data, encoding: .utf8)
                } else {
                    text = nil
                }

                guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    self.finish(errorMessage: "文本内容为空。")
                    return
                }

                do {
                    let inbox = AppGroupInbox()
                    try inbox.saveTextCapture(text, source: .shareExtension)
                    self.openMainAppAndFinish()
                } catch {
                    self.finish(errorMessage: error.localizedDescription)
                }
            }
        }
    }

    private func openMainAppAndFinish() {
        let url = AppGroupConfig.inboxURL
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(url, options: [:]) { [weak self] _ in
                    self?.extensionContext?.completeRequest(returningItems: nil)
                }
                return
            }
            responder = current.next
        }
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func finish(errorMessage: String) {
        spinner.stopAnimating()
        statusLabel.text = errorMessage
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }
    }
}
