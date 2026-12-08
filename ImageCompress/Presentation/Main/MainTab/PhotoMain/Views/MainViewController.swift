//
//  MainViewController.swift
//  ImageCompress
//
//  Created by 김미진 on 10/8/24.
//  Redesigned: 스토리보드 제거, 다크 모드 대응 탭바
//

import Foundation
import UIKit

final class MainViewController: UITabBarController {

    private let viewModel: MainViewModel
    private let adService: AdService?
    private let diContainer: MainSceneDIContainer?

    // MARK: - Lifecycle

    /// UITabBarController는 init 안에서 viewDidLoad까지 호출될 수 있다.
    /// 의존성은 반드시 super.init 전에 채워 둬야 한다.
    private init(viewModel: MainViewModel, adService: AdService?, diContainer: MainSceneDIContainer?) {
        self.viewModel = viewModel
        self.adService = adService
        self.diContainer = diContainer
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    static func create(
        with viewModel: MainViewModel,
        adService: AdService? = nil,
        diContainer: MainSceneDIContainer? = nil
    ) -> MainViewController {
        MainViewController(viewModel: viewModel, adService: adService, diContainer: diContainer)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigationBar()
        setupViews()
        setupTabBarAppearance()
        viewModel.viewDidLoad()
    }

    // MARK: - Private

    private func setupNavigationBar() {
        navigationController?.navigationBar.isHidden = true
        navigationItem.backBarButtonItem = UIBarButtonItem(title: "", style: .plain, target: nil, action: nil)
    }

    private func setupViews() {
        let effectiveAdService = adService ?? AdmobService.shared

        // 1. 압축 탭 (다중 이미지 지원)
        let compressVC = CompressTabViewController()
        compressVC.tabBarItem = UITabBarItem(
            title: NSLocalizedString("compress", comment: "용량 압축"),
            image: UIImage(systemName: "rectangle.compress.vertical"),
            tag: 0
        )
        compressVC.viewModel = viewModel
        compressVC.adService = effectiveAdService

        var controllers: [UIViewController] = [compressVC]

        // 2. HEIC → JPEG/PNG 일괄 변환 탭
        if let heicVC = diContainer?.makeHEICConversionViewController() {
            heicVC.tabBarItem = UITabBarItem(
                title: NSLocalizedString("heic_convert", comment: "HEIC 변환"),
                image: UIImage(systemName: "arrow.triangle.2.circlepath"),
                tag: 1
            )
            controllers.append(heicVC)
        }

        // 3. 설정 탭
        let settingVC = AppSettingTabViewController()
        settingVC.tabBarItem = UITabBarItem(
            title: NSLocalizedString("setting", comment: "설정"),
            image: UIImage(systemName: "gearshape"),
            tag: 2
        )
        settingVC.viewModel = viewModel
        settingVC.adService = effectiveAdService
        settingVC.settingsRepository = diContainer?.makeSettingsRepository()
        controllers.append(settingVC)

        viewControllers = controllers
    }

    private func setupTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithDefaultBackground()

        let item = UITabBarItemAppearance()
        item.selected.iconColor = Theme.brand
        item.selected.titleTextAttributes = [.foregroundColor: Theme.brand]
        appearance.stackedLayoutAppearance = item
        appearance.inlineLayoutAppearance = item
        appearance.compactInlineLayoutAppearance = item

        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        tabBar.tintColor = Theme.brand
    }
}
