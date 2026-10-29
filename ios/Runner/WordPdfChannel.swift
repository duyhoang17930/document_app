import Flutter
import UIKit
import WebKit

/// Separate view and print formatter: the live editor never loses its input or scroll state.
final class WordPdfChannel: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
  private weak var host: UIViewController?
  private let channel: FlutterMethodChannel
  private var web: WKWebView?
  private var result: FlutterResult?
  private var jobId: String?
  private var prefix = ""
  private var sizes: [[String: Double]] = []
  private var webMetrics: [String: Double] = [:]
  private var pages: [FlutterStandardTypedData] = []
  private var timeout: DispatchWorkItem?
  private var started = Date()
  private var layoutMs = 0.0
  private var firstPageOnly = false

  init(controller: FlutterViewController) {
    host = controller
    channel = FlutterMethodChannel(name: "document_app/word_pdf", binaryMessenger: controller.binaryMessenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, reply in self?.handle(call, reply) }
  }
  private func handle(_ call: FlutterMethodCall, _ reply: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    if call.method == "cancel" {
      if args["id"] as? String == jobId { fail("pdfCancelled") }
      reply(nil); return
    }
    guard call.method == "render" else { reply(FlutterMethodNotImplemented); return }
    guard result == nil else { reply(FlutterError(code: "pdfBusy", message: "Conversion is running", details: nil)); return }
    guard let raw = args["url"] as? String, let url = URL(string: raw),
      url.scheme == "http", url.host == "127.0.0.1", url.port != nil,
      url.path.range(of: "^/[a-f0-9]{48}/pdf\\.html$", options: .regularExpression) != nil,
      let id = args["id"] as? String, !id.isEmpty, id.allSatisfy({ $0.isNumber }),
      url.query == "cid=\(id)", url.fragment == nil,
      let container = host?.view.window ?? host?.view else {
      reply(FlutterError(code: "pdfRenderFailed", message: "Invalid renderer", details: nil)); return
    }
    result = reply; jobId = id; started = Date(); sizes = []; pages = []; webMetrics = [:]
    firstPageOnly = args["firstPageOnly"] as? Bool == true
    prefix = url.deletingLastPathComponent().absoluteString + "/"
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.userContentController.add(self, name: "WordPdfBridge")
    config.userContentController.addUserScript(WKUserScript(source:
      "window.WordPdfBridge={postMessage:m=>window.webkit.messageHandlers.WordPdfBridge.postMessage(m)};",
      injectionTime: .atDocumentStart, forMainFrameOnly: true))
    let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 1200, height: 1600), configuration: config)
    web = view; view.navigationDelegate = self; view.isUserInteractionEnabled = false
    view.alpha = 0.01; view.isOpaque = false
    container.insertSubview(view, at: 0)
    let task = DispatchWorkItem { [weak self] in
      guard self?.jobId == id else { return }
      self?.fail("pdfTimeout")
    }
    timeout = task; DispatchQueue.main.asyncAfter(deadline: .now() + 180, execute: task)
    view.load(URLRequest(url: url))
  }
  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
               decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
    decisionHandler(action.request.url?.absoluteString.hasPrefix(prefix) == true ? .allow : .cancel)
  }
  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    guard let current = web, controller === current.configuration.userContentController,
      result != nil, let body = message.body as? String, let data = body.data(using: .utf8),
      let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
    switch value["type"] as? String {
    case "error": fail("pdfRenderFailed")
    case "ready":
      guard let dimensions = value["pages"] as? [[String: Double]], !dimensions.isEmpty,
        dimensions.count <= 500, dimensions.allSatisfy({ d in
          guard let w = d["width"], let h = d["height"] else { return false }
          return w.isFinite && h.isFinite && w > 0 && h > 0 && w <= 20000 && h <= 20000
        }) else { fail("pdfRenderFailed"); return }
      sizes = firstPageOnly ? Array(dimensions.prefix(1)) : dimensions
      webMetrics = value["metrics"] as? [String: Double] ?? [:]
      layoutMs = Date().timeIntervalSince(started) * 1000
      progress(); prepare()
    case "page":
      guard let index = value["index"] as? Int, index == pages.count, index < sizes.count,
        let web = web, let w = sizes[index]["width"], let h = sizes[index]["height"] else {
        fail("pdfRenderFailed"); return
      }
      let rect = CGRect(x: 0, y: 0, width: w * 72 / 96, height: h * 72 / 96)
      let renderer = WordSinglePageRenderer(rect)
      renderer.addPrintFormatter(web.viewPrintFormatter(), startingAtPageAt: 0)
      renderer.prepare(forDrawingPages: NSRange(location: 0, length: 1))
      guard renderer.numberOfPages == 1 else { fail("pdfUnexpectedPagination"); return }
      let data = NSMutableData()
      UIGraphicsBeginPDFContextToData(data, rect, nil)
      UIGraphicsBeginPDFPage()
      renderer.drawPage(at: 0, in: rect)
      UIGraphicsEndPDFContext()
      pages.append(FlutterStandardTypedData(bytes: data as Data)); progress(); prepare()
    default: break
    }
  }
  private func progress() {
    guard let id = jobId else { return }
    channel.invokeMethod("progress", arguments: ["id": id,
      "completedPages": pages.count, "totalPages": sizes.count])
  }
  private func prepare() {
    guard let web = web else { return }
    if pages.count < sizes.count {
      let expectedId = jobId
      web.evaluateJavaScript("window.wordPdf.page(\(pages.count))") { [weak self] _, error in
        guard self?.jobId == expectedId else { return }
        if error != nil { self?.fail("pdfRenderFailed") }
      }
    } else {
      var output: [String: Any] = ["pages": pages, "layoutMs": layoutMs,
        "renderMs": Date().timeIntervalSince(started) * 1000 - layoutMs]
      webMetrics.forEach { output["web_\($0.key)"] = $0.value }
      result?(output)
      cleanup()
    }
  }
  private func fail(_ code: String) {
    result?(FlutterError(code: code, message: "Word PDF conversion did not complete", details: nil))
    cleanup()
  }
  private func cleanup() {
    result = nil; timeout?.cancel(); timeout = nil; webMetrics = [:]
    web?.stopLoading(); web?.configuration.userContentController.removeScriptMessageHandler(forName: "WordPdfBridge")
    web?.removeFromSuperview(); web = nil; pages = []; sizes = []; jobId = nil
  }
  deinit { timeout?.cancel(); web?.stopLoading(); web?.removeFromSuperview() }
}

private final class WordSinglePageRenderer: UIPrintPageRenderer {
  private let rect: CGRect
  init(_ rect: CGRect) { self.rect = rect; super.init() }
  override var paperRect: CGRect { rect }
  override var printableRect: CGRect { rect }
}
