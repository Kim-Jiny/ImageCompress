//
//  DefaultPermissionRepository.swift
//  ImageCompress
//
//  Created by 김미진 on 11/11/24.
//  Refactored for Clean Architecture
//

import Foundation

/// 권한 관리 Repository 구현체
/// Data Layer - DataSource를 통한 실제 권한 처리
final class DefaultPermissionRepository: PermissionRepository {

    // MARK: - Dependencies
    private let photoLibraryPermissionDataSource: PhotoLibraryPermissionDataSourceProtocol

    // MARK: - Init
    init(photoLibraryPermissionDataSource: PhotoLibraryPermissionDataSourceProtocol) {
        self.photoLibraryPermissionDataSource = photoLibraryPermissionDataSource
    }

    // MARK: - PermissionRepository
    func requestPhotoLibraryAddOnlyPermission(completion: @escaping (Bool) -> Void) {
        photoLibraryPermissionDataSource.requestAddOnlyPermission(completion: completion)
    }
}
