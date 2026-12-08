//
//  SceneDelegate.swift
//  ImageCompress
//
//  Created by 김미진 on 10/8/24.
//

import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var appFlowCoordinator: AppFlowCoordinator?
    var window: UIWindow?

    private var didRequestTrackingAuthorization = false

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = (scene as? UIWindowScene) else { return }

        ImagePickerCoordinator.clearCache()

        let window = UIWindow(windowScene: windowScene)
        let navigationController = UINavigationController()
        // 각 탭이 자기 헤더를 직접 그린다. 시스템 내비게이션 바는 쓰지 않는다.
        navigationController.setNavigationBarHidden(true, animated: false)
        window.rootViewController = navigationController
        self.window = window

        let coordinator = AppFlowCoordinator(navigationController: navigationController)
        appFlowCoordinator = coordinator
        coordinator.start()

        window.makeKeyAndVisible()
    }

    func sceneDidBecomeActive(_ scene: UIScene) {
        // UI 테스트에서는 시스템 다이얼로그가 화면을 가리므로 건너뛴다.
        guard !ProcessInfo.processInfo.arguments.contains("-UITesting") else { return }

        // ATT는 앱이 active일 때만 요청할 수 있고, 한 번만 물어보면 된다.
        guard !didRequestTrackingAuthorization else { return }
        didRequestTrackingAuthorization = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            AdmobService.shared.requestTrackingAuthorization()
        }
    }
}
