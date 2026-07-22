//
//  PhotoLibraryPermissionDataSource.swift
//  ImageCompress
//
//  Created by 김미진 on 11/11/24.
//

import Foundation
import Photos

/// 사진 라이브러리 권한 DataSource 프로토콜
///
/// 이 앱은 사진을 고를 때 `PHPickerViewController`(앱 외부 프로세스)를 쓰므로
/// 읽기 권한이 전혀 필요 없다. 저장할 때만 `.addOnly` 권한이 필요하다.
protocol PhotoLibraryPermissionDataSourceProtocol {
    /// 사진 앨범 '추가 전용' 권한을 확인/요청한다. completion은 메인 스레드에서 호출된다.
    func requestAddOnlyPermission(completion: @escaping (Bool) -> Void)
}

final class PhotoLibraryPermissionDataSource: PhotoLibraryPermissionDataSourceProtocol {

    func requestAddOnlyPermission(completion: @escaping (Bool) -> Void) {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)

        switch status {
        case .authorized, .limited:
            // .limited(선택한 사진만 허용)도 앨범에 새 사진을 추가할 수 있다.
            Self.onMain { completion(true) }

        case .notDetermined:
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { newStatus in
                // 요청 직후에도 .limited를 허용으로 취급해야 최초 실행에서
                // '선택한 사진만 허용'을 고른 사용자가 저장하지 못하는 문제가 생기지 않는다.
                let granted = (newStatus == .authorized || newStatus == .limited)
                Self.onMain { completion(granted) }
            }

        case .denied, .restricted:
            Self.onMain { completion(false) }

        @unknown default:
            Self.onMain { completion(false) }
        }
    }

    private static func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }
}
