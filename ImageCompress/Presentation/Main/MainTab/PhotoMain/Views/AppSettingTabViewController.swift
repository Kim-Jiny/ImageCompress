//
//  AppSettingTabViewController.swift
//  ImageCompress
//
//  Created by 김미진 on 10/8/24.
//  Redesigned: 코드 기반 grouped 리스트, 다크 모드 지원
//

import UIKit
import MessageUI

final class AppSettingTabViewController: UIViewController, MFMailComposeViewControllerDelegate {

    // MARK: - Dependencies
    var viewModel: MainViewModel?
    var adService: AdService?
    var settingsRepository: SettingsRepository?

    private var effectiveAdService: AdService {
        adService ?? AdmobService.shared
    }

    private lazy var resolvedSettingsRepository: SettingsRepository = settingsRepository ?? DefaultSettingsRepository()

    // MARK: - State

    private enum Section: Int, CaseIterable {
        case output
        case info
        case support
    }

    private enum InfoRow {
        case version
        case update
    }

    private var latestVersion: String?
    private var isUpdateAvailable = false
    private var hasCheckedVersion = false

    private var infoRows: [InfoRow] {
        isUpdateAvailable ? [.version, .update] : [.version]
    }

    // MARK: - UI

    private lazy var titleLabel: UILabel = {
        let label = Theme.label(.largeTitle, weight: .bold)
        label.text = NSLocalizedString("setting", comment: "")
        label.accessibilityTraits = .header
        return label
    }()

    private lazy var tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .insetGrouped)
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.translatesAutoresizingMaskIntoConstraints = false
        return tableView
    }()

    private lazy var adView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        view.heightAnchor.constraint(equalToConstant: 56).isActive = true
        return view
    }()

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        navigationController?.navigationBar.isHidden = true

        setupLayout()
        loadVersionInfo()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        effectiveAdService.configureBanner(in: adView, from: self, type: .settingBanner)
    }

    // MARK: - Setup

    private func setupLayout() {
        view.addSubview(titleLabel)
        view.addSubview(tableView)
        view.addSubview(adView)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Theme.margin + 16),
            titleLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -Theme.margin),

            adView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            adView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            adView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            tableView.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: adView.topAnchor)
        ])
    }

    private func loadVersionInfo() {
        guard let currentVersion = currentAppVersion() else { return }

        viewModel?.loadLatestVersion { [weak self] latest in
            guard let self else { return }

            self.hasCheckedVersion = true
            self.latestVersion = latest
            self.isUpdateAvailable = latest.map {
                currentVersion.compare($0, options: .numeric) == .orderedAscending
            } ?? false

            self.tableView.reloadSections(IndexSet(integer: Section.info.rawValue), with: .automatic)
        }
    }

    private func currentAppVersion() -> String? {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    }

    private func makeFormatMenuButton() -> UIButton {
        var config = UIButton.Configuration.plain()
        config.title = resolvedSettingsRepository.imageFormat.rawValue.uppercased()
        config.image = UIImage(systemName: "chevron.up.chevron.down")
        config.imagePlacement = .trailing
        config.imagePadding = 6
        config.baseForegroundColor = Theme.brand
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)

        let button = UIButton(configuration: config)
        button.menu = makeFormatMenu()
        button.showsMenuAsPrimaryAction = true
        button.accessibilityLabel = NSLocalizedString("photo_extension_settings", comment: "")
        button.sizeToFit()
        return button
    }

    private func makeFormatMenu() -> UIMenu {
        let current = resolvedSettingsRepository.imageFormat
        let actions = ImageFormat.supportedOutputFormats.map { format in
            UIAction(
                title: format.rawValue.uppercased(),
                state: format == current ? .on : .off
            ) { [weak self] _ in
                guard let self else { return }
                Haptics.selection()
                self.resolvedSettingsRepository.imageFormat = format
                self.tableView.reloadSections(IndexSet(integer: Section.output.rawValue), with: .none)
            }
        }
        return UIMenu(title: NSLocalizedString("photo_extension_settings", comment: ""), children: actions)
    }

    // MARK: - Actions

    private func openAppStore() {
        guard let url = URL(string: "https://apps.apple.com/app/id6739937905") else { return }
        UIApplication.shared.open(url)
    }

    private func sendDeveloper() {
        guard MFMailComposeViewController.canSendMail() else {
            showAlert(title: "error".localized, message: "email_error1".localized)
            return
        }

        let mailComposeVC = MFMailComposeViewController()
        mailComposeVC.mailComposeDelegate = self
        mailComposeVC.setToRecipients(["kjinyz@naver.com"])
        mailComposeVC.setSubject("email_title".localized)
        mailComposeVC.setMessageBody("email_body".localized, isHTML: false)

        present(mailComposeVC, animated: true)
    }

    // MARK: - MFMailComposeViewControllerDelegate

    func mailComposeController(
        _ controller: MFMailComposeViewController,
        didFinishWith result: MFMailComposeResult,
        error: Error?
    ) {
        controller.dismiss(animated: true) { [weak self] in
            guard let self else { return }

            switch result {
            case .sent:
                self.showAlert(
                    title: NSLocalizedString("email_sent_title", comment: ""),
                    message: NSLocalizedString("email_sent_body", comment: "")
                )
            case .saved:
                self.showAlert(
                    title: NSLocalizedString("email_saved_title", comment: ""),
                    message: NSLocalizedString("email_saved_body", comment: "")
                )
            case .cancelled:
                // 사용자가 직접 닫은 것이므로 알럿을 띄우지 않는다.
                break
            case .failed:
                self.showAlert(
                    title: NSLocalizedString("email_failed_title", comment: ""),
                    message: NSLocalizedString("email_failed_body", comment: "")
                )
            @unknown default:
                self.showAlert(
                    title: NSLocalizedString("email_error_title", comment: ""),
                    message: NSLocalizedString("email_error_body", comment: "")
                )
            }
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: NSLocalizedString("ok", comment: "OK"), style: .default))
        present(alert, animated: true)
    }
}

// MARK: - UITableViewDataSource

extension AppSettingTabViewController: UITableViewDataSource {

    func numberOfSections(in tableView: UITableView) -> Int {
        Section.allCases.count
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch Section(rawValue: section) {
        case .output: return 2
        case .info: return infoRows.count
        case .support: return 1
        case .none: return 0
        }
    }

    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        Section(rawValue: section) == .output ? NSLocalizedString("strip_metadata_footer", comment: "") : nil
    }

    func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch Section(rawValue: section) {
        case .output: return NSLocalizedString("output_format", comment: "")
        case .info: return NSLocalizedString("app_info", comment: "")
        case .support, .none: return nil
        }
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        content.textProperties.font = Theme.font(.body)
        cell.backgroundColor = Theme.card
        cell.accessoryView = nil
        cell.accessoryType = .none
        cell.selectionStyle = .none

        switch Section(rawValue: indexPath.section) {
        case .output where indexPath.row == 0:
            content.text = NSLocalizedString("photo_extension_settings", comment: "")
            content.image = UIImage(systemName: "photo")
            content.imageProperties.tintColor = Theme.brand
            cell.accessoryView = makeFormatMenuButton()

        case .output:
            content.text = NSLocalizedString("strip_metadata", comment: "")
            content.image = UIImage(systemName: "location.slash")
            content.imageProperties.tintColor = Theme.brand

            let toggle = UISwitch()
            toggle.onTintColor = Theme.brand
            toggle.isOn = resolvedSettingsRepository.removesMetadata
            toggle.accessibilityLabel = NSLocalizedString("strip_metadata", comment: "")
            toggle.addAction(UIAction { [weak self, weak toggle] _ in
                guard let toggle else { return }
                Haptics.selection()
                self?.resolvedSettingsRepository.removesMetadata = toggle.isOn
            }, for: .valueChanged)
            cell.accessoryView = toggle

        case .info:
            switch infoRows[indexPath.row] {
            case .version:
                content.text = String(format: "current_version".localized, currentAppVersion() ?? "-")
                content.image = UIImage(systemName: "info.circle")
                content.imageProperties.tintColor = Theme.brand

                if isUpdateAvailable, let latestVersion {
                    content.secondaryText = String(
                        format: NSLocalizedString("not_latest_version", comment: ""), latestVersion
                    )
                    content.secondaryTextProperties.color = Theme.caution
                } else if hasCheckedVersion, latestVersion != nil {
                    content.secondaryText = NSLocalizedString("latest_version", comment: "")
                    content.secondaryTextProperties.color = Theme.positive
                }
                content.secondaryTextProperties.font = Theme.font(.footnote)

            case .update:
                content.text = NSLocalizedString("update_new_version", comment: "")
                content.textProperties.color = Theme.brand
                content.textProperties.font = Theme.font(.body, weight: .semibold)
                content.image = UIImage(systemName: "arrow.down.app")
                content.imageProperties.tintColor = Theme.brand
                cell.accessoryType = .disclosureIndicator
                cell.selectionStyle = .default
            }

        case .support:
            content.text = NSLocalizedString("contact_us", comment: "")
            content.image = UIImage(systemName: "envelope")
            content.imageProperties.tintColor = Theme.brand
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default

        case .none:
            break
        }

        cell.contentConfiguration = content
        return cell
    }
}

// MARK: - UITableViewDelegate

extension AppSettingTabViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)

        switch Section(rawValue: indexPath.section) {
        case .info where infoRows[indexPath.row] == .update:
            openAppStore()
        case .support:
            sendDeveloper()
        default:
            break
        }
    }
}
