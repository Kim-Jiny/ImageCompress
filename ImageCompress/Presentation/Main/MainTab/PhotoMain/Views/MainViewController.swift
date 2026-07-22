//
//  MainViewController.swift
//  ImageCompress
//
//  Created by 김미진 on 10/8/24.
//  Refactored for Clean Architecture
//

import Foundation
import UIKit

final class MainViewController: UITabBarController, StoryboardInstantiable {

    private var viewModel: MainViewModel!
    private var adService: AdService?
    private var diContainer: MainSceneDIContainer?

    // MARK: - Lifecycle

    static func create(
        with viewModel: MainViewModel,
        adService: AdService? = nil,
        diContainer: MainSceneDIContainer? = nil
    ) -> MainViewController {
        let view = MainViewController.instantiateViewController()
        view.viewModel = viewModel
        view.adService = adService
        view.diContainer = diContainer
        return view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigationBar()
        setupViews()
        viewModel.viewDidLoad()
    }

    // MARK: - Private

    /// 기존에는 UIViewController 전역 메서드 스위즐링으로 처리하던 부분이다.
    /// 실제로 하는 일은 아래 두 줄뿐인데 스위즐링은 앱 안 모든 뷰 컨트롤러에 영향을 주므로 직접 설정한다.
    private func setupNavigationBar() {
        navigationController?.navigationBar.barStyle = .black
        navigationItem.backBarButtonItem = UIBarButtonItem(title: "", style: .plain, target: nil, action: nil)
    }

    private func setupViews() {
        let effectiveAdService = adService ?? AdmobService.shared
        let storyboard = UIStoryboard(name: "MainViewController", bundle: nil)

        // 1. 압축 탭 (다중 이미지 지원)
        let compressVC = CompressTabViewController.instantiateViewController(from: storyboard)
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
        let settingVC = AppSettingTabViewController.instantiateViewController(from: storyboard)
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
        tabBar.tintColor = .speedMain0
        tabBar.backgroundColor = .speedMain3
    }
}
