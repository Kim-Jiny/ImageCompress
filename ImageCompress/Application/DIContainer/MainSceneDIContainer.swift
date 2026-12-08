//
//  MainSceneDIContainer.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import UIKit

/// 메인 화면 DI 컨테이너
/// Application Layer - 메인 화면 관련 의존성 관리
final class MainSceneDIContainer {

    // MARK: - Properties
    private let appDIContainer: AppDIContainer

    var adService: AdService { appDIContainer.adService }

    // MARK: - Init
    init(appDIContainer: AppDIContainer) {
        self.appDIContainer = appDIContainer
    }

    // MARK: - DataSources

    private func makePhotoLibraryPermissionDataSource() -> PhotoLibraryPermissionDataSourceProtocol {
        PhotoLibraryPermissionDataSource()
    }

    // MARK: - Repositories

    private func makeImageProcessingRepository() -> ImageProcessingRepository {
        DefaultImageProcessingRepository()
    }

    private func makeImageRepository() -> ImageRepository {
        DefaultImageRepository()
    }

    /// 설정 화면에서도 쓰기 때문에 외부에 공개한다.
    func makeSettingsRepository() -> SettingsRepository {
        DefaultSettingsRepository(userDefaults: appDIContainer.userDefaults)
    }

    private func makePermissionRepository() -> PermissionRepository {
        DefaultPermissionRepository(photoLibraryPermissionDataSource: makePhotoLibraryPermissionDataSource())
    }

    private func makeApplicationRepository() -> ApplicationRepository {
        DefaultApplicationRepository()
    }

    private func makeAppVersionRepository() -> AppVersionRepository {
        DefaultAppVersionRepository()
    }

    private func makeImageConversionRepository() -> ImageConversionRepository {
        DefaultImageConversionRepository(processingRepository: makeImageProcessingRepository())
    }

    // MARK: - UseCases

    private func makeImageCompressUseCase() -> ImageCompressUseCase {
        DefaultImageCompressUseCase(
            imageProcessingRepository: makeImageProcessingRepository(),
            settingsRepository: makeSettingsRepository()
        )
    }

    private func makeImageSaveUseCase() -> ImageSaveUseCase {
        DefaultImageSaveUseCase(
            imageRepository: makeImageRepository(),
            imageProcessingRepository: makeImageProcessingRepository(),
            settingsRepository: makeSettingsRepository()
        )
    }

    private func makePermissionUseCase() -> PermissionUseCase {
        DefaultPermissionUseCase(
            permissionRepository: makePermissionRepository(),
            applicationRepository: makeApplicationRepository()
        )
    }

    private func makeFetchAppVersionUseCase() -> FetchAppVersionUseCase {
        DefaultFetchAppVersionUseCase(repository: makeAppVersionRepository())
    }

    private func makeHEICConversionUseCase() -> HEICConversionUseCase {
        DefaultHEICConversionUseCase(conversionRepository: makeImageConversionRepository())
    }

    // MARK: - ViewModels

    func makeMainViewModel(actions: MainViewModelActions? = nil) -> MainViewModel {
        DefaultMainViewModel(
            imageCompressUseCase: makeImageCompressUseCase(),
            imageSaveUseCase: makeImageSaveUseCase(),
            permissionUseCase: makePermissionUseCase(),
            fetchAppVersionUseCase: makeFetchAppVersionUseCase(),
            imageProcessingRepository: makeImageProcessingRepository(),
            actions: actions
        )
    }

    func makeHEICConversionViewModel() -> HEICConversionViewModel {
        DefaultHEICConversionViewModel(
            heicConversionUseCase: makeHEICConversionUseCase(),
            permissionUseCase: makePermissionUseCase()
        )
    }

    // MARK: - ViewControllers

    func makeMainViewController(actions: MainViewModelActions? = nil) -> MainViewController {
        MainViewController.create(
            with: makeMainViewModel(actions: actions),
            adService: adService,
            diContainer: self
        )
    }

    func makeHEICConversionViewController() -> HEICConversionViewController {
        let viewController = HEICConversionViewController()
        viewController.viewModel = makeHEICConversionViewModel()
        viewController.adService = adService
        return viewController
    }

    // MARK: - Coordinator

    func makeMainCoordinator(navigationController: UINavigationController) -> MainCoordinator {
        MainCoordinator(
            navigationController: navigationController,
            dependencies: MainCoordinatorDependenciesImpl(diContainer: self)
        )
    }
}

// MARK: - MainCoordinatorDependencies Implementation

/// MainCoordinator 의존성 구현체
final class MainCoordinatorDependenciesImpl: MainCoordinatorDependencies {

    private let diContainer: MainSceneDIContainer

    init(diContainer: MainSceneDIContainer) {
        self.diContainer = diContainer
    }

    func makeMainViewController(actions: MainViewModelActions) -> MainViewController {
        diContainer.makeMainViewController(actions: actions)
    }
}
