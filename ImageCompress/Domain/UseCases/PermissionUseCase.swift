//
//  PermissionUseCase.swift
//  ImageCompress
//
//  Created by 김미진 on 11/11/24.
//

import Foundation

/// 권한 관리 UseCase 인터페이스
/// Domain Layer - UIKit 무의존
protocol PermissionUseCase {
    /// 앱 설정 화면 열기
    func openAppSettings()

    /// 사진 앨범 저장('추가 전용') 권한 확인/요청
    func checkPhotoLibraryAddOnlyPermission(completion: @escaping (Bool) -> Void)
}

/// 권한 관리 UseCase 기본 구현
/// Domain Layer - UIApplication 의존성 제거, ApplicationRepository 사용
final class DefaultPermissionUseCase: PermissionUseCase {

    // MARK: - Dependencies
    private let permissionRepository: PermissionRepository
    private let applicationRepository: ApplicationRepository

    // MARK: - Init
    init(
        permissionRepository: PermissionRepository,
        applicationRepository: ApplicationRepository
    ) {
        self.permissionRepository = permissionRepository
        self.applicationRepository = applicationRepository
    }

    // MARK: - PermissionUseCase
    func openAppSettings() {
        applicationRepository.openSettings()
    }

    func checkPhotoLibraryAddOnlyPermission(completion: @escaping (Bool) -> Void) {
        permissionRepository.requestPhotoLibraryAddOnlyPermission(completion: completion)
    }
}
