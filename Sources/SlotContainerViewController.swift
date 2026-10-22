import UIKit
import Network
import WebKit

/// 主界面：紧凑顶栏（logo + 标题/状态 + 号位按钮行）+ 进度条 + 各号位 WebView
final class SlotContainerViewController: UIViewController {
    private enum Keys {
        static let keepScreen = "keep_screen"
        static let compact = "compact"
        static let keepAlive = "keep_alive"
        static let immersive = "immersive"
    }
    private let prefs = UserDefaults(suiteName: "jianghu_app") ?? .standard

    private var sessions: [Int: SlotSession] = [:]
    private var activeSlot = 1
    private var isOnline = true

    private let headerView = UIView()
    private let logoView = UIImageView()
    private let titleView = UILabel()
    private let subtitleView = UILabel()
    private var slotButtons: [Int: UIButton] = [:]
    private let progressView = UIProgressView(progressViewStyle: .bar)
    private let webContainer = UIView()

    private var headerTopSafe: NSLayoutConstraint!
    private var headerTopFull: NSLayoutConstraint!
    private var webBottomSafe: NSLayoutConstraint!
    private var webBottomFull: NSLayoutConstraint!

    private let monitor = NWPathMonitor()

    private func boolDefault(_ key: String, _ defaultValue: Bool) -> Bool {
        prefs.object(forKey: key) == nil ? defaultValue : prefs.bool(forKey: key)
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
    override var prefersStatusBarHidden: Bool { boolDefault(Keys.immersive, false) }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { .portrait }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.loadBackground
        buildHeader()
        buildWebContainer()
        updateSubtitle()
        applySettings()
        switchToSlot(1)
        startNetworkMonitor()
        // 退后台时保存各号位登录状态（iOS 14–16 持久化补丁）
        NotificationCenter.default.addObserver(self, selector: #selector(saveAllStates),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    deinit {
        monitor.cancel()
    }

    // MARK: - UI 构建

    private func buildHeader() {
        headerView.backgroundColor = Theme.headerBackground
        headerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerView)
        headerTopSafe = headerView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor)
        headerTopFull = headerView.topAnchor.constraint(equalTo: view.topAnchor)
        headerTopSafe.isActive = true
        NSLayoutConstraint.activate([
            headerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 3
        stack.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: headerView.topAnchor, constant: 3),
            stack.bottomAnchor.constraint(equalTo: headerView.bottomAnchor, constant: -3),
            stack.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 6),
            stack.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -6),
        ])

        // 第一行：logo + 标题/状态
        let topRow = UIStackView()
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 5
        topRow.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(topRow)
        topRow.heightAnchor.constraint(equalToConstant: 26).isActive = true

        logoView.image = UIImage(named: "logo")
        logoView.contentMode = .scaleAspectFit
        logoView.setContentHuggingPriority(.required, for: .horizontal)
        logoView.translatesAutoresizingMaskIntoConstraints = false
        topRow.addArrangedSubview(logoView)
        NSLayoutConstraint.activate([
            logoView.widthAnchor.constraint(equalToConstant: 22),
            logoView.heightAnchor.constraint(equalToConstant: 22),
        ])

        let titleBlock = UIStackView()
        titleBlock.axis = .vertical
        titleBlock.spacing = 1
        titleBlock.setContentHuggingPriority(.defaultLow, for: .horizontal)
        topRow.addArrangedSubview(titleBlock)

        titleView.text = "江湖行 \(SlotConfig.slotName(activeSlot))"
        titleView.textColor = Theme.titleColor
        titleView.font = .systemFont(ofSize: 13, weight: .bold)
        subtitleView.textColor = Theme.subtitleColor
        subtitleView.font = .systemFont(ofSize: 10)
        titleBlock.addArrangedSubview(titleView)
        titleBlock.addArrangedSubview(subtitleView)

        // 第二行：号位切换 + 刷新 + 设置
        let buttonRow = UIStackView()
        buttonRow.axis = .horizontal
        buttonRow.distribution = .fillEqually
        buttonRow.spacing = 4
        buttonRow.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(buttonRow)
        buttonRow.heightAnchor.constraint(equalToConstant: 24).isActive = true

        for slot in 1...SlotConfig.slotCount {
            let button = makeButton(SlotConfig.slotShortName(slot))
            button.tag = slot
            button.addTarget(self, action: #selector(slotTapped(_:)), for: .touchUpInside)
            buttonRow.addArrangedSubview(button)
            slotButtons[slot] = button
        }
        let refreshButton = makeButton("刷新")
        refreshButton.addTarget(self, action: #selector(refreshTapped), for: .touchUpInside)
        buttonRow.addArrangedSubview(refreshButton)
        let settingsButton = makeButton("设置")
        settingsButton.addTarget(self, action: #selector(settingsTapped), for: .touchUpInside)
        buttonRow.addArrangedSubview(settingsButton)

        // 进度条
        progressView.trackTintColor = UIColor.clear
        progressView.progressTintColor = Theme.activeBorder
        progressView.progress = 0
        progressView.isHidden = true
        progressView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(progressView)
        NSLayoutConstraint.activate([
            progressView.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            progressView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progressView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    private func makeButton(_ title: String) -> UIButton {
        let button = UIButton(type: .custom)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 11, weight: .bold)
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 2, bottom: 0, right: 2)
        button.layer.cornerRadius = 5
        button.layer.borderWidth = 1
        return button
    }

    private func styleButton(_ button: UIButton, active: Bool) {
        button.setTitleColor(active ? .white : Theme.inactiveText, for: .normal)
        button.layer.backgroundColor = (active ? Theme.activeBackground : Theme.inactiveBackground).cgColor
        button.layer.borderColor = (active ? Theme.activeBorder : Theme.inactiveBorder).cgColor
    }

    private func buildWebContainer() {
        webContainer.backgroundColor = Theme.loadBackground
        webContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webContainer)
        webBottomSafe = webContainer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        webBottomFull = webContainer.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        webBottomSafe.isActive = true
        NSLayoutConstraint.activate([
            webContainer.topAnchor.constraint(equalTo: progressView.bottomAnchor),
            webContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
    }

    // MARK: - 号位管理

    @objc private func slotTapped(_ sender: UIButton) {
        switchToSlot(sender.tag)
    }

    private func switchToSlot(_ slot: Int) {
        // 切走前保存所有号位的登录状态
        saveAllStates()
        activeSlot = slot
        let session = sessionFor(slot)
        for (index, s) in sessions {
            s.webView.isHidden = (index != slot)
        }
        session.webView.isHidden = false
        webContainer.bringSubviewToFront(session.webView)
        for (index, button) in slotButtons {
            styleButton(button, active: index == slot)
        }
        if let pageTitle = session.webView.title, !pageTitle.isEmpty {
            titleView.text = "\(pageTitle) · \(SlotConfig.slotName(slot))"
        } else {
            titleView.text = "江湖行 \(SlotConfig.slotName(slot))"
        }
    }

    /// 号位懒创建：首次切换时创建并加载，之后常驻存活（来回切换不重载）
    private func sessionFor(_ slot: Int) -> SlotSession {
        if let existing = sessions[slot] {
            return existing
        }
        let session = SlotSession(index: slot, compact: boolDefault(Keys.compact, true))
        session.onProgress = { [weak self] progress in
            guard let self, progress > 0.01 else { return }
            self.progressView.isHidden = progress >= 0.999
            self.progressView.setProgress(Float(progress), animated: true)
        }
        session.onTitle = { [weak self] title in
            guard let self, self.activeSlot == slot else { return }
            let text = (title?.isEmpty == false) ? title! : "江湖行"
            self.titleView.text = "\(text) · \(SlotConfig.slotName(slot))"
        }
        let webView = session.webView
        webView.translatesAutoresizingMaskIntoConstraints = false
        webContainer.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: webContainer.topAnchor),
            webView.bottomAnchor.constraint(equalTo: webContainer.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: webContainer.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: webContainer.trailingAnchor),
        ])
        sessions[slot] = session
        session.loadLocked()
        return session
    }

    // MARK: - 动作

    @objc private func saveAllStates() {
        for (_, session) in sessions {
            session.saveState()
        }
    }

    @objc private func refreshTapped() {
        sessions[activeSlot]?.refresh()
    }

    @objc private func settingsTapped() {
        let settings = SettingsViewController()
        settings.onSettingsChanged = { [weak self] in self?.applySettings() }
        settings.onClearCache = { [weak self] in
            self?.dismiss(animated: true) { self?.clearCaches() }
        }
        let nav = UINavigationController(rootViewController: settings)
        nav.overrideUserInterfaceStyle = .dark
        nav.modalPresentationStyle = .pageSheet

        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = Theme.headerBackground
        appearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        nav.navigationBar.standardAppearance = appearance
        nav.navigationBar.scrollEdgeAppearance = appearance
        present(nav, animated: true)
    }

    // MARK: - 设置应用

    private func applySettings() {
        UIApplication.shared.isIdleTimerDisabled = boolDefault(Keys.keepScreen, false)
        KeepAliveAudio.shared.setEnabled(boolDefault(Keys.keepAlive, true))

        let immersive = boolDefault(Keys.immersive, false)
        headerTopSafe.isActive = !immersive
        headerTopFull.isActive = immersive
        webBottomSafe.isActive = !immersive
        webBottomFull.isActive = immersive
        setNeedsStatusBarAppearanceUpdate()

        let percent = boolDefault(Keys.compact, true) ? 115 : 100
        for (_, session) in sessions {
            session.webView.evaluateJavaScript("document.documentElement.style.webkitTextSizeAdjust='\(percent)%';")
        }
    }

    /// 清理缓存（保留 Cookie/登录，只清缓存），完成后刷新当前号位
    func clearCaches() {
        let types: Set<String> = [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache]
        let group = DispatchGroup()
        for (_, session) in sessions {
            group.enter()
            session.webView.configuration.websiteDataStore.removeData(ofTypes: types, modifiedSince: .distantPast) {
                group.leave()
            }
        }
        if #available(iOS 17.0, *) {
            for slot in 1...SlotConfig.slotCount where sessions[slot] == nil {
                if let uuid = SlotSession.savedUUID(for: slot) {
                    group.enter()
                    WKWebsiteDataStore(forIdentifier: uuid).removeData(ofTypes: types, modifiedSince: .distantPast) {
                        group.leave()
                    }
                }
            }
        }
        URLCache.shared.removeAllCachedResponses()
        group.notify(queue: .main) { [weak self] in
            self?.sessions[self?.activeSlot ?? 1]?.refresh()
            let alert = UIAlertController(title: nil, message: "缓存已清理", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好", style: .default))
            self?.present(alert, animated: true)
        }
    }

    // MARK: - 状态栏/副标题

    private func startNetworkMonitor() {
        monitor.pathUpdateHandler = { [weak self] path in
            DispatchQueue.main.async {
                self?.isOnline = path.status == .satisfied
                self?.updateSubtitle()
            }
        }
        monitor.start(queue: DispatchQueue(label: "com.jianghuxing.netmon"))
    }

    private func updateSubtitle() {
        subtitleView.text = "\(isOnline ? "在线" : "网络不可用") · 175.178.190.184 · \(SlotConfig.countWord)开运行"
    }
}
