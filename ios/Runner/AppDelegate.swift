import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var wordPdf: WordPdfChannel?
  private var wordOutput: FlutterMethodChannel?
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      wordPdf = WordPdfChannel(controller: controller)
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
}
