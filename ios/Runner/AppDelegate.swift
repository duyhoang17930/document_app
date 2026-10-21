import Flutter
import MessageUI
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, MFMailComposeViewControllerDelegate {
  private var wordPdf: WordPdfChannel?
  private var wordOutput: FlutterMethodChannel?
  private var supportMail: FlutterMethodChannel?
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      wordPdf = WordPdfChannel(controller: controller)
      let supportMailChannel = FlutterMethodChannel(name: "document_app/support_mail",
        binaryMessenger: controller.binaryMessenger)
      supportMail = supportMailChannel
      supportMailChannel.setMethodCallHandler { [weak self, weak controller] call, result in
        guard call.method == "compose" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard let args = call.arguments as? [String: Any],
          let recipient = args["recipient"] as? String,
          let subject = args["subject"] as? String,
          let body = args["body"] as? String else {
          result(FlutterError(code: "mail_invalid_arguments",
            message: "Invalid mail composer arguments", details: nil))
          return
        }
        guard MFMailComposeViewController.canSendMail() else {
          result(FlutterError(code: "mail_unavailable",
            message: "Mail is not configured on this device", details: nil))
          return
        }
        guard let controller = controller else {
          result(FlutterError(code: "mail_unavailable",
            message: "The application view is unavailable", details: nil))
          return
        }

        let composer = MFMailComposeViewController()
        composer.setToRecipients([recipient])
        composer.setSubject(subject)
        composer.setMessageBody(body, isHTML: false)
        composer.mailComposeDelegate = self
        controller.present(composer, animated: true)
        result(nil)
      }
      let channel = FlutterMethodChannel(name: "document_app/word_output",
        binaryMessenger: controller.binaryMessenger)
      wordOutput = channel
      channel.setMethodCallHandler { [weak controller] call, result in
        guard call.method == "share" else { result(FlutterMethodNotImplemented); return }
        guard let controller = controller,
          let args = call.arguments as? [String: Any], let path = args["path"] as? String else {
          result(FlutterError(code: "word_share_failed", message: "Invalid export", details: nil)); return
        }
        let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        let parent = url.deletingLastPathComponent()
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
          .resolvingSymlinksInPath()
        guard parent.deletingLastPathComponent() == caches,
          parent.lastPathComponent.hasPrefix("document-app-word-export-"),
          url.pathExtension.lowercased() == "docx", FileManager.default.fileExists(atPath: url.path) else {
          result(FlutterError(code: "word_share_failed", message: "Invalid export", details: nil)); return
        }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
          popover.sourceView = controller.view
          popover.sourceRect = CGRect(x: controller.view.bounds.midX,
            y: controller.view.bounds.midY, width: 1, height: 1)
          popover.permittedArrowDirections = []
        }
        sheet.completionWithItemsHandler = { _, _, _, error in
          if error != nil {
            result(FlutterError(code: "word_share_failed", message: "Could not share DOCX", details: nil))
          } else { result(nil) }
        }
        controller.present(sheet, animated: true)
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func mailComposeController(_ controller: MFMailComposeViewController,
    didFinishWith result: MFMailComposeResult, error: Error?) {
    controller.dismiss(animated: true)
  }
}
