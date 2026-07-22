//
//  AppFlowCoordinator.swift
//  ImageCompress
//
//  Created by 김미진 on 10/8/24.
//  Refactored for Clean Architecture
//

import Foundation
import UIKit

/// 앱 흐름 코디네이터
/// Application Layer - 앱 전체 네비게이션 흐름 관리
final class AppFlowCoordinator {

    // MARK: - Properties
    private let navigationController: UINavigationController
    private let appDIContainer: AppDIContainer
    private var mainCoordinator: MainCoordinator?

    // MARK: - Init
    init(
        navigationController: UINavigationController,
        appDIContainer: AppDIContainer = AppDIContainer.shared
    ) {
        self.navigationController = navigationController
        self.appDIContainer = appDIContainer
    }

    // MARK: - Public Methods
    func start() {
        let mainSceneDIContainer = appDIContainer.makeMainSceneDIContainer()
        let coordinator = mainSceneDIContainer.makeMainCoordinator(navigationController: navigationController)
        // 코디네이터를 붙잡아 두지 않으면 곧바로 해제된다.
        mainCoordinator = coordinator
        coordinator.start()
    }
}
