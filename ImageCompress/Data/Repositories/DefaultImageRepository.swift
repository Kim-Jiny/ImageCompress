//
//  DefaultImageRepository.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import Foundation
import Photos

/// 이미지 저장소 Repository 구현체
/// Data Layer - Photos Framework를 사용한 실제 이미지 저장
final class DefaultImageRepository: ImageRepository {

    // MARK: - ImageRepository

    /// 압축된 바이트를 그대로 사진 앨범에 기록한다.
    ///
    /// `UIImageWriteToSavedPhotosAlbum`은 UIImage를 다시 인코딩하기 때문에 사용자가 지정한
    /// 압축 품질과 포맷이 모두 사라진다. 그래서 `PHAssetCreationRequest.addResource(with:data:)`로
    /// 압축 결과 Data를 직접 넘긴다.
    func saveToPhotoLibrary(
        _ image: CompressedImage,
        completion: @escaping (Result<Void, ImageRepositoryError>) -> Void
    ) {
        guard !image.compressedData.isEmpty else {
            completion(.failure(.invalidData))
            return
        }

        guard PHPhotoLibrary.authorizationStatus(for: .addOnly) != .denied else {
            completion(.failure(.permissionDenied))
            return
        }

        let data = image.compressedData
        let filename = Self.filename(for: image)

        PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.originalFilename = filename
            request.addResource(with: .photo, data: data, options: options)
        } completionHandler: { success, _ in
            DispatchQueue.main.async {
                completion(success ? .success(()) : .failure(.saveFailed))
            }
        }
    }

    // MARK: - Private

    /// 저장될 파일명. 원본 확장자를 실제 출력 포맷의 확장자로 교체한다.
    private static func filename(for image: CompressedImage) -> String {
        let base = (image.name as NSString).deletingPathExtension
        let name = base.isEmpty ? "image" : base
        return "\(name).\(image.format.fileExtension)"
    }
}
