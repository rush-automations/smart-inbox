import MessageUI
import SwiftUI

/// What a native reply sheet should send.
struct ReplyDraft: Identifiable {
    enum Channel { case mail, message }
    let id = UUID()
    let channel: Channel
    let to: String
    let subject: String
    let body: String
    /// Preferred "From" address; Mail selects it if that account is set up on the device.
    let from: String?
}

/// Native Mail / Messages compose sheet. Reports .sent, .cancelled or .failed.
struct ReplyComposer: UIViewControllerRepresentable {
    let draft: ReplyDraft
    let onFinish: (DispatchState, String?) -> Void

    static var canSendMail: Bool { MFMailComposeViewController.canSendMail() }
    static var canSendText: Bool { MFMessageComposeViewController.canSendText() }

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> UIViewController {
        switch draft.channel {
        case .mail:
            let vc = MFMailComposeViewController()
            vc.mailComposeDelegate = context.coordinator
            vc.setToRecipients([draft.to])
            vc.setSubject(draft.subject)
            vc.setMessageBody(draft.body, isHTML: false)
            if let from = draft.from, from.contains("@") { vc.setPreferredSendingEmailAddress(from) }
            return vc
        case .message:
            let vc = MFMessageComposeViewController()
            vc.messageComposeDelegate = context.coordinator
            vc.recipients = [draft.to]
            vc.body = draft.body
            return vc
        }
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate, MFMessageComposeViewControllerDelegate {
        let onFinish: (DispatchState, String?) -> Void
        init(onFinish: @escaping (DispatchState, String?) -> Void) { self.onFinish = onFinish }

        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            switch result {
            case .sent: onFinish(.sent, nil)
            case .saved: onFinish(.cancelled, "Saved as draft")
            case .cancelled: onFinish(.cancelled, nil)
            case .failed: onFinish(.failed, error?.localizedDescription)
            @unknown default: onFinish(.failed, nil)
            }
            controller.dismiss(animated: true)
        }

        func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            switch result {
            case .sent: onFinish(.sent, nil)
            case .cancelled: onFinish(.cancelled, nil)
            case .failed: onFinish(.failed, nil)
            @unknown default: onFinish(.failed, nil)
            }
            controller.dismiss(animated: true)
        }
    }
}
