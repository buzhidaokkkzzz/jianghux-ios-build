import Foundation
import WebKit

/// 单个号位：独立 WKWebView + 独立数据存储（Cookie/登录互不影响）
final class SlotSession: NSObject, WKNavigationDelegate, WKUIDelegate {
    let index: Int
    let webView: WKWebView
    var onProgress: ((Double) -> Void)?
    var onTitle: ((String?) -> Void)?

    private var progressObservation: NSKeyValueObservation?
    private var titleObservation: NSKeyValueObservation?

    private static let uuidKeyPrefix = "slot_store_uuid_"
    private static let stateKeyPrefix = "slot_state_"
    private static var statePrefs: UserDefaults { UserDefaults(suiteName: "jianghu_app") ?? .standard }

    /// 游戏登录 = Cookie 会话 + localStorage 记住密码。
    /// iOS 17+ 有系统级命名持久存储，无需补丁；iOS 14–16 用本地存档还原登录。
    private var needsStatePatch: Bool {
        if #available(iOS 17.0, *) { return false }
        return true
    }

    private struct SlotState: Codable {
        var cookies: [[String: String]]
        var localStorage: [String: String]
    }

    init(index: Int, compact: Bool) {
        self.index = index
        let config = WKWebViewConfiguration()
        config.websiteDataStore = SlotSession.dataStore(for: index)
        // 紧凑显示：注入文字缩放（对应安卓 setTextZoom）
        let percent = compact ? 115 : 100
        let script = WKUserScript(source: "document.documentElement.style.webkitTextSizeAdjust='\(percent)%';",
                                  injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        config.userContentController.addUserScript(script)

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.backgroundColor = Theme.loadBackground
        webView.scrollView.backgroundColor = Theme.loadBackground
        if #available(iOS 15.0, *) {
            webView.underPageBackgroundColor = Theme.loadBackground
        }
        webView.allowsLinkPreview = false
        self.webView = webView
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        progressObservation = webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] _, change in
            DispatchQueue.main.async { self?.onProgress?(change.newValue ?? 0) }
        }
        titleObservation = webView.observe(\.title, options: [.new]) { [weak self] _, change in
            DispatchQueue.main.async { self?.onTitle?(change.newValue ?? nil) }
        }
    }

    /// iOS 17+：每号位一个持久化独立数据存储；低版本回退到临时存储（进程内隔离，重启由状态补丁还原）
    static func dataStore(for slot: Int) -> WKWebsiteDataStore {
        if #available(iOS 17.0, *) {
            if let existing = savedUUID(for: slot) {
                return WKWebsiteDataStore(forIdentifier: existing)
            }
            let uuid = UUID()
            statePrefs.set(uuid.uuidString, forKey: uuidKeyPrefix + String(slot))
            return WKWebsiteDataStore(forIdentifier: uuid)
        } else {
            return WKWebsiteDataStore.nonPersistent()
        }
    }

    static func savedUUID(for slot: Int) -> UUID? {
        guard let s = statePrefs.string(forKey: uuidKeyPrefix + String(slot)) else { return nil }
        return UUID(uuidString: s)
    }

    func loadLocked() {
        if needsStatePatch,
           let data = Self.statePrefs.data(forKey: Self.stateKeyPrefix + String(index)),
           let state = try? JSONDecoder().decode(SlotState.self, from: data) {
            restoreState(state)
        } else {
            webView.load(URLRequest(url: SlotConfig.lockedURL))
        }
    }

    /// 强制刷新：附加 _app_refresh 参数绕过缓存（与安卓版一致）
    func refresh() {
        var comps = URLComponents(url: SlotConfig.lockedURL, resolvingAgainstBaseURL: false)
            ?? (URLComponents(string: "http://175.178.190.184/")!)
        var items = comps.queryItems ?? []
        items.removeAll { $0.name == "_app_refresh" }
        items.append(URLQueryItem(name: "_app_refresh", value: String(Int(Date().timeIntervalSince1970 * 1000))))
        comps.queryItems = items
        if let url = comps.url {
            webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30))
        }
    }

    // MARK: - iOS 14–16 状态持久化

    /// 把当前号位的 Cookie + localStorage 存到本地（页面加载完成、切号位、退后台时调用）
    func saveState() {
        guard needsStatePatch else { return }
        webView.evaluateJavaScript("JSON.stringify(localStorage)") { result, _ in
            let ls = (result as? String).flatMap(Self.decodeStringDict) ?? [:]
            self.webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                let state = SlotState(cookies: cookies.map(Self.cookieToDict), localStorage: ls)
                if let data = try? JSONEncoder().encode(state) {
                    Self.statePrefs.set(data, forKey: Self.stateKeyPrefix + String(self.index))
                }
            }
        }
    }

    private func restoreState(_ state: SlotState) {
        injectLocalStorage(state.localStorage)
        let group = DispatchGroup()
        let cookieStore = webView.configuration.websiteDataStore.httpCookieStore
        for dict in state.cookies {
            guard let cookie = Self.dictToCookie(dict) else { continue }
            group.enter()
            cookieStore.setCookie(cookie) { group.leave() }
        }
        group.notify(queue: .main) { [weak self] in
            self?.webView.load(URLRequest(url: SlotConfig.lockedURL))
        }
    }

    /// 还原 localStorage：以用户脚本在文档加载前写入，保证先于游戏脚本执行。
    /// sessionStorage 守卫确保只在首次加载还原一次，之后的页面刷新/跳转不再覆盖新数据
    /// （sessionStorage 在同一会话内跨刷新保留，App 重启后自动清空，正好触发重新还原）
    private func injectLocalStorage(_ ls: [String: String]) {
        guard !ls.isEmpty, let json = Self.encodeDictAsJS(ls) else { return }
        let source = "try{if(!sessionStorage.getItem('__jhRestored')){sessionStorage.setItem('__jhRestored','1');var __jhd=\(json);for(var k in __jhd){try{localStorage.setItem(k,__jhd[k]);}catch(e){}}}}catch(e){}"
        let script = WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        webView.configuration.userContentController.addUserScript(script)
    }

    private static func decodeStringDict(_ json: String) -> [String: String]? {
        try? JSONDecoder().decode([String: String].self, from: Data(json.utf8))
    }

    private static func encodeDictAsJS(_ dict: [String: String]) -> String? {
        guard let data = try? JSONEncoder().encode(dict),
              var s = String(data: data, encoding: .utf8) else { return nil }
        s = s.replacingOccurrences(of: "\u{2028}", with: "\\u2028")
        s = s.replacingOccurrences(of: "\u{2029}", with: "\\u2029")
        return s
    }

    private static func cookieToDict(_ cookie: HTTPCookie) -> [String: String] {
        var d: [String: String] = [
            "name": cookie.name,
            "value": cookie.value,
            "domain": cookie.domain,
            "path": cookie.path,
        ]
        if let expires = cookie.expiresDate {
            d["expires"] = String(expires.timeIntervalSince1970)
        }
        return d
    }

    private static func dictToCookie(_ d: [String: String]) -> HTTPCookie? {
        guard let name = d["name"], let value = d["value"], let domain = d["domain"] else { return nil }
        var props: [HTTPCookiePropertyKey: Any] = [
            .name: name, .value: value, .domain: domain,
            .path: d["path"] ?? "/",
        ]
        if let s = d["expires"], let t = Double(s) {
            props[.expires] = Date(timeIntervalSince1970: t)
        }
        return HTTPCookie(properties: props)
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        onProgress?(1.0)
        saveState()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        onProgress?(1.0)
    }

    // MARK: - WKUIDelegate

    // target=_blank 链接在当前号位内打开
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }
}
