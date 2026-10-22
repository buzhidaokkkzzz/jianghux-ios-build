import UIKit

/// 设置页：四个开关 + 清理缓存（开关即时生效并保存）
final class SettingsViewController: UIViewController {
    var onSettingsChanged: (() -> Void)?
    var onClearCache: (() -> Void)?

    private let prefs = UserDefaults(suiteName: "jianghu_app") ?? .standard

    private let rowTitles = ["保持屏幕常亮", "手机紧凑显示", "后台保活", "沉浸模式"]
    private let rowKeys = ["keep_screen", "compact", "keep_alive", "immersive"]
    private let rowDefaults = [false, true, true, false]

    private func boolDefault(_ key: String, _ defaultValue: Bool) -> Bool {
        prefs.object(forKey: key) == nil ? defaultValue : prefs.bool(forKey: key)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.loadBackground
        title = "江湖行 1.0.3"
        navigationItem.rightBarButtonItem = UIBarButtonItem(title: "关闭", style: .done, target: self, action: #selector(close))

        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -16),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40),
        ])

        for (i, text) in rowTitles.enumerated() {
            let row = UIStackView()
            row.axis = .horizontal
            row.distribution = .fill

            let label = UILabel()
            label.text = text
            label.textColor = Theme.inactiveText
            label.font = .systemFont(ofSize: 15)
            label.setContentHuggingPriority(.defaultLow, for: .horizontal)
            row.addArrangedSubview(label)

            let toggle = UISwitch()
            toggle.isOn = boolDefault(rowKeys[i], rowDefaults[i])
            toggle.tag = i
            toggle.addTarget(self, action: #selector(switchChanged(_:)), for: .valueChanged)
            row.addArrangedSubview(toggle)
            stack.addArrangedSubview(row)
        }

        let clearButton = UIButton(type: .custom)
        clearButton.setTitle("清理缓存", for: .normal)
        clearButton.setTitleColor(.white, for: .normal)
        clearButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .bold)
        clearButton.layer.cornerRadius = 5
        clearButton.layer.borderWidth = 1
        clearButton.layer.backgroundColor = Theme.activeBackground.cgColor
        clearButton.layer.borderColor = Theme.activeBorder.cgColor
        clearButton.heightAnchor.constraint(equalToConstant: 38).isActive = true
        clearButton.addTarget(self, action: #selector(clearTapped), for: .touchUpInside)
        stack.addArrangedSubview(clearButton)

        let note = UILabel()
        note.numberOfLines = 0
        note.text = "\(SlotConfig.countWord)开模式同时运行 \(SlotConfig.slotCount) 个号位。iOS 后台限制比安卓严格，长时间挂机建议同时开启「保持屏幕常亮」。"
        note.textColor = UIColor(white: 0.45, alpha: 1)
        note.font = .systemFont(ofSize: 12)
        stack.addArrangedSubview(note)
    }

    @objc private func close() {
        dismiss(animated: true)
    }

    @objc private func switchChanged(_ sender: UISwitch) {
        let key = rowKeys[sender.tag]
        prefs.set(sender.isOn, forKey: key)
        onSettingsChanged?()
    }

    @objc private func clearTapped() {
        onClearCache?()
    }
}
