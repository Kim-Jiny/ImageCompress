//
//  AppSettingTabViewController.swift
//  ImageCompress
//
//  Created by 김미진 on 10/11/24.
//  Refactored for Clean Architecture
//

import Foundation
import UIKit
import MessageUI

final class AppSettingTabViewController: UIViewController, StoryboardInstantiable, MFMailComposeViewControllerDelegate {

    // MARK: - Dependencies
    var viewModel: MainViewModel?
    var adService: AdService?
    var settingsRepository: SettingsRepository?

    private var effectiveAdService: AdService {
        adService ?? AdmobService.shared
    }

    /// 주입되지 않으면 기본 구현을 쓴다. 포맷을 쓰기도 하므로 매번 새로 만들지 않고 한 번만 해석한다.
    private lazy var resolvedSettingsRepository: SettingsRepository = settingsRepository ?? DefaultSettingsRepository()

    // MARK: - Outlets
    @IBOutlet weak var appUpdateView: UIView!
    @IBOutlet weak var appUpdateBtn: UIButton!
    @IBOutlet weak var nowAppVersion: UILabel!
    @IBOutlet weak var newAppVersion: UILabel!
    @IBOutlet weak var safeAreaTopConstraints: NSLayoutConstraint!
    @IBOutlet weak var adView: UIView!

    @IBOutlet weak var contactUsLB: UILabel!
    @IBOutlet weak var extensionLB: UILabel!
    @IBOutlet weak var extensionBtn: UIButton!
    @IBOutlet weak var imageFormatLB: UILabel!

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupViews()
        loadVersionInfo()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // 레이아웃이 끝난 뒤에야 정확한 폭으로 adaptive 배너를 만들 수 있다.
        effectiveAdService.configureBanner(in: adView, from: self, type: .settingBanner)
    }

    // MARK: - Setup

    private func setupViews() {
        contactUsLB.text = NSLocalizedString("contact_us", comment: "")
        extensionLB.text = NSLocalizedString("photo_extension_settings", comment: "")

        appUpdateBtn.setTitle(NSLocalizedString("update_new_version", comment: ""), for: .normal)
        appUpdateBtn.layer.cornerRadius = 20
        appUpdateBtn.layer.borderWidth = 2
        appUpdateBtn.layer.borderColor = UIColor.speedMain4.cgColor

        extensionBtn.menu = makeFormatMenu()
        extensionBtn.showsMenuAsPrimaryAction = true
        imageFormatLB.text = resolvedSettingsRepository.imageFormat.rawValue
    }

    private func loadVersionInfo() {
        guard let currentVersion = currentAppVersion() else {
            newAppVersion.isHidden = true
            nowAppVersion.isHidden = true
            appUpdateView.isHidden = true
            return
        }

        nowAppVersion.isHidden = false
        nowAppVersion.text = String(format: "current_version".localized, currentVersion)

        // 응답이 오기 전에는 최신 여부를 알 수 없으므로 아무것도 단정하지 않는다.
        newAppVersion.isHidden = true
        appUpdateView.isHidden = true

        viewModel?.loadLatestVersion { [weak self] latestVersion in
            guard let self else { return }

            guard let latestVersion,
                  currentVersion.compare(latestVersion, options: .numeric) == .orderedAscending else {
                // 최신 버전이거나 조회에 실패한 경우
                self.newAppVersion.isHidden = false
                self.newAppVersion.font = .systemFont(ofSize: 10)
                self.newAppVersion.textColor = .speedMain2
                self.newAppVersion.text = NSLocalizedString("latest_version", comment: "")
                self.appUpdateView.isHidden = true
                return
            }

            self.newAppVersion.isHidden = false
            self.newAppVersion.font = .systemFont(ofSize: 12)
            self.newAppVersion.textColor = .speedMain0
            self.newAppVersion.text = String(format: NSLocalizedString("not_latest_version", comment: ""), latestVersion)
            self.appUpdateView.isHidden = false
        }
    }

    private func currentAppVersion() -> String? {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    }

    /// 저장 포맷 선택 메뉴. 저장은 SettingsRepository 한 곳으로만 이뤄진다.
    private func makeFormatMenu() -> UIMenu {
        let actions = ImageFormat.allCases.map { format in
            UIAction(title: format.rawValue) { [weak self] _ in
                guard let self else { return }
                self.resolvedSettingsRepository.imageFormat = format
                self.imageFormatLB.text = format.rawValue
            }
        }

        return UIMenu(title: NSLocalizedString("photo_extension_settings", comment: ""), children: actions)
    }

    // MARK: - Actions

    @IBAction func appUpdateBtn(_ sender: Any) {
        guard let url = URL(string: "https://apps.apple.com/app/id6739937905") else { return }
        UIApplication.shared.open(url)
    }

    @IBAction func sendDeveloper(_ sender: Any) {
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
                self.showAlert(
                    title: NSLocalizedString("email_canceled_title", comment: ""),
                    message: NSLocalizedString("email_canceled_body", comment: "")
                )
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

    // MARK: - Alert

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        // 키는 소문자 "ok". 대문자 "OK"로 조회하면 번역이 없어 키 문자열이 그대로 노출된다.
        alert.addAction(UIAlertAction(title: NSLocalizedString("ok", comment: "OK"), style: .default))
        present(alert, animated: true)
    }
}
