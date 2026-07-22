//
//  ThumbnailLoader.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import UIKit
import ImageIO

/// 컬렉션뷰 셀용 썸네일 생성기
///
/// `UIImage(data:)`는 원본 해상도를 통째로 디코딩한다. 60pt 셀 20개에 그러면
/// 수백 MB가 순식간에 잡히고 스크롤할 때마다 다시 디코딩된다.
/// ImageIO로 목표 크기만큼만 디코딩하고 결과를 캐시한다.
final class ThumbnailLoader {

    static let shared = ThumbnailLoader()

    private let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 120
        return cache
    }()

    private let queue = DispatchQueue(label: "com.imagecompress.thumbnail", qos: .userInitiated)

    private init() {
        // 메모리 경고 시 캐시를 비운다.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMemoryWarning),
            name: UIApplication.didReceiveMemoryWarningNotification,
            object: nil
        )
    }

    /// 캐시에 이미 있으면 동기로 즉시 반환한다.
    func cachedThumbnail(key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    /// 썸네일을 비동기로 만든다. completion은 메인 스레드에서 호출된다.
    /// - Parameter key: 이미지 고유 키. 원본 데이터가 바뀌지 않는 한 동일해야 한다.
    func thumbnail(
        for data: Data,
        key: String,
        pointSize: CGFloat,
        completion: @escaping (UIImage?) -> Void
    ) {
        if let cached = cachedThumbnail(key: key) {
            completion(cached)
            return
        }

        let maxPixelSize = Int(pointSize * UIScreen.main.scale)

        queue.async { [weak self] in
            let image = autoreleasepool { () -> UIImage? in
                Self.downsample(data: data, maxPixelSize: maxPixelSize)
            }

            if let image {
                self?.cache.setObject(image, forKey: key as NSString)
            }

            DispatchQueue.main.async { completion(image) }
        }
    }

    func removeAll() {
        cache.removeAllObjects()
    }

    // MARK: - Private

    @objc private func handleMemoryWarning() {
        cache.removeAllObjects()
    }

    private static func downsample(data: Data, maxPixelSize: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(
            data as CFData,
            [kCGImageSourceShouldCache: false] as CFDictionary
        ) else { return nil }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixelSize)
        ]

        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        return UIImage(cgImage: cgImage)
    }
}
