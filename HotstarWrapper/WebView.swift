import SwiftUI
import UIKit
import WebKit

/// Shared browser state, owned by ContentView.
@Observable
final class BrowserState {
    var isLoading = false
    var canGoBack = false
    var canGoForward = false
    var title = ""
    weak var webView: WKWebView?

    static let homeURL = URL(string: "https://www.jiohotstar.com/")!

    func goBack() { webView?.goBack() }
    func goForward() { webView?.goForward() }
    func goHome() { webView?.load(URLRequest(url: Self.homeURL)) }
    func sync(_ webView: WKWebView) {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        title = webView.title ?? ""
    }
}

struct WebView: UIViewRepresentable {
    let state: BrowserState

    func makeCoordinator() -> Coordinator { Coordinator(state: state) }

    /// The WKWebView is created inside the coordinator *after* the content
    /// blocker compiles: rules added to a configuration after a web view
    /// exists are ignored, so the container starts out empty.
    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        context.coordinator.start(in: container)
        return container
    }

    func updateUIView(_ view: UIView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let state: BrowserState
        init(state: BrowserState) { self.state = state }

        // Desktop Safari UA: the site serves its desktop pages/video.
        private let desktopUserAgent =
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 " +
            "(KHTML, like Gecko) Version/17.4 Safari/605.1.15"

        // Desktop layout at phone width is unreadable: pin the viewport to
        // the device width (the desktop site's responsive CSS then fits the
        // phone, while the desktop UA still gets desktop features/video).
        private var fixViewport: WKUserScript {
            WKUserScript(
                source: """
                (() => {
                  const want = 'width=device-width, initial-scale=1, viewport-fit=cover';
                  const fix = () => {
                    let m = document.querySelector('meta[name="viewport"]');
                    if (!m) {
                      m = document.createElement('meta'); m.name = 'viewport';
                      (document.head || document.documentElement).appendChild(m);
                    }
                    if (m.getAttribute('content') !== want) m.setAttribute('content', want);
                  };
                  fix();
                  new MutationObserver(fix).observe(document.documentElement,
                    { childList: true, subtree: true, attributes: true, attributeFilter: ['content'] });
                })();
                """,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
        }

        func start(in container: UIView) {
            let config = WKWebViewConfiguration()
            config.allowsInlineMediaPlayback = true
            config.mediaTypesRequiringUserActionForPlayback = [] // allow autoplay trailers
            config.dataStore = .default() // persistent cookies/login, like a real app
            config.userContentController.addUserScript(fixViewport)
            // Cosmetic hiding (uBlock's other half): one <style> with all
            // generic ad selectors from cosmetic.json, applied before page JS.
            if let path = Bundle.main.path(forResource: "cosmetic", ofType: "json"),
               let selectors = try? String(contentsOfFile: path, encoding: .utf8) {
                let source = "(()=>{const sels=\(selectors);const st=document.createElement('style');"
                    + "st.textContent=sels.map(s=>s+'{display:none!important}').join('');"
                    + "(document.head||document.documentElement).appendChild(st);})();"
                config.userContentController.addUserScript(
                    WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false))
            }

            let create = { (ruleList: WKContentRuleList?) in
                DispatchQueue.main.async {
                    if let ruleList { config.userContentController.add(ruleList) }
                    let webView = WKWebView(frame: container.bounds, configuration: config)
                    webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                    webView.customUserAgent = self.desktopUserAgent
                    webView.allowsPictureInPictureMediaPlayback = true
                    webView.allowsBackForwardNavigationGestures = true
                    webView.navigationDelegate = self
                    webView.uiDelegate = self
                    container.addSubview(webView)
                    self.state.webView = webView
                    webView.load(URLRequest(url: BrowserState.homeURL))
                }
            }

            // Built-in blocker only — NOT uBlock Origin (Safari extensions
            // can't run in a web view). In-stream video ads served from the
            // video CDN are not blocked.
            if let path = Bundle.main.path(forResource: "blocker", ofType: "json"),
               let json = try? String(contentsOfFile: path, encoding: .utf8) {
                let store = WKContentRuleListStore.default()
                // Cached after first compile; re-use it instead of recompiling 10k rules every launch.
                store.lookupContentRuleList(forIdentifier: "blocker") { cached, _ in
                    if let cached { create(cached); return }
                    store.compileContentRuleList(
                        forIdentifier: "blocker", encodedContentRuleList: json
                    ) { ruleList, _ in create(ruleList) }
                }
            } else {
                create(nil)
            }
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation _: WKNavigation!) {
            state.isLoading = true
        }
        func webView(_ webView: WKWebView, didFinish _: WKNavigation!) {
            state.isLoading = false; state.sync(webView)
        }
        func webView(_ webView: WKWebView, didFail _: WKNavigation!, withError _: Error) {
            state.isLoading = false; state.sync(webView)
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation _: WKNavigation!, withError _: Error) {
            state.isLoading = false; state.sync(webView)
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
            if let scheme = url.scheme, scheme != "http", scheme != "https" {
                UIApplication.shared.open(url); decisionHandler(.cancel); return
            }
            // window.open(): load in this view instead of dropping it.
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request); decisionHandler(.cancel); return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView,
                     createWebViewWith _: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures _: WKWindowFeatures) -> WKWebView? {
            webView.load(navigationAction.request)
            return nil
        }
    }
}
