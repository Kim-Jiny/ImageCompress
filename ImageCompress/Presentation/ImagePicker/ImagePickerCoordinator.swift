//
//  ImagePickerCoordinator.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import UIKit
import PhotosUI
import ImageIO
import UniformTypeIdentifiers

/// 사용자가 고른 이미지 한 장
struct PickedImage {
    let data: Data
    let name: String
    let creationDate: Date?
    let isHEIC: Bool

    var byteCount: Int { data.count }
}

/// 이미지 선택 델리게이트
protocol ImagePickerDelegate: AnyObject {
    /// 이미지를 하나 이상 골랐을 때. 배열은 사용자가 고른 순서를 그대로 유지한다.
    func imagePicker(_ coordinator: ImagePickerCoordinator, didPick pickedImages: [PickedImage])

    /// 아무것도 고르지 않고 닫았거나, 고른 항목을 모두 읽지 못했을 때
    func imagePickerDidCancel(_ coordinator: ImagePickerCoordinator)
}

/// 이미지 선택 코디네이터
///
/// `PHPickerViewController`는 앱과 분리된 프로세스에서 동작하므로 사진 라이브러리 읽기 권한이
/// 전혀 필요 없다. 그래서 `PHPickerConfiguration`에 photoLibrary를 넘기지 않고,
/// 촬영일시/파일명은 이미지 자체(EXIF)에서 읽는다.
final class ImagePickerCoordinator: NSObject {

    // MARK: - Properties
    private weak var presenter: UIViewController?
    weak var delegate: ImagePickerDelegate?
    private let maxSelection: Int

    private static let exifDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        return formatter
    }()

    // MARK: - Init
    init(presenter: UIViewController, maxSelection: Int = 1) {
        self.presenter = presenter
        self.maxSelection = max(1, maxSelection)
        super.init()
    }

    // MARK: - Public Methods
    func presentPicker() {
        var config = PHPickerConfiguration()
        config.selectionLimit = maxSelection
        config.filter = .images
        if #available(iOS 15.0, *) {
            // 사용자가 고른 순서 그대로 결과를 돌려받는다.
            config.selection = .ordered
        }

        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        presenter?.present(picker, animated: true)
    }
}

// MARK: - PHPickerViewControllerDelegate

extension ImagePickerCoordinator: PHPickerViewControllerDelegate {

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)

        guard !results.isEmpty else {
            delegate?.imagePickerDidCancel(self)
            return
        }

        // 로딩은 병렬로 완료되므로 완료 순서대로 append하면 순서가 뒤섞인다.
        // 인덱스 고정 슬롯에 채워 넣어 선택 순서를 보존한다.
        var slots = [PickedImage?](repeating: nil, count: results.count)
        let lock = NSLock()
        let group = DispatchGroup()

        for (index, result) in results.enumerated() {
            group.enter()

            // 파일로 받아 메모리 매핑한다. Data로 통째로 받으면 20~50장의 원본이 힙에 한꺼번에 올라간다.
            result.itemProvider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                defer { group.leave() }
                guard let url, let data = Self.mappedCopy(of: url) else { return }

                let picked = Self.makePickedImage(
                    from: data,
                    suggestedName: result.itemProvider.suggestedName,
                    index: index
                )

                lock.lock()
                slots[index] = picked
                lock.unlock()
            }
        }

        group.notify(queue: .main) { [weak self] in
            guard let self else { return }

            let picked = slots.compactMap { $0 }
            if picked.isEmpty {
                self.delegate?.imagePickerDidCancel(self)
            } else {
                self.delegate?.imagePicker(self, didPick: picked)
            }
        }
    }

    // MARK: - Private Helpers

    /// 선택한 이미지를 보관하는 임시 폴더
    private static var cacheDirectory: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("picked", isDirectory: true)
    }

    /// 앱 시작 시 호출해 지난 실행에서 남은 임시 파일을 지운다.
    static func clearCache() {
        try? FileManager.default.removeItem(at: cacheDirectory)
    }

    /// 시스템이 콜백 종료 후 지우는 파일을 우리 임시 폴더로 복사하고, 그 파일을 메모리 매핑해 돌려준다.
    private static func mappedCopy(of source: URL) -> Data? {
        let fileManager = FileManager.default
        guard (try? fileManager.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)) != nil else {
            return nil
        }

        let destination = cacheDirectory.appendingPathComponent(UUID().uuidString)
        do {
            try fileManager.copyItem(at: source, to: destination)
            let data = try Data(contentsOf: destination, options: .alwaysMapped)
            return data.isEmpty ? nil : data
        } catch {
            return nil
        }
    }

    private static func makePickedImage(from data: Data, suggestedName: String?, index: Int) -> PickedImage {
        let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        let typeIdentifier = source.flatMap { CGImageSourceGetType($0) as String? }

        return PickedImage(
            data: data,
            name: filename(suggestedName: suggestedName, typeIdentifier: typeIdentifier, index: index),
            creationDate: source.flatMap { creationDate(from: $0) },
            isHEIC: isHEIC(typeIdentifier: typeIdentifier)
        )
    }

    private static func filename(suggestedName: String?, typeIdentifier: String?, index: Int) -> String {
        let base = suggestedName.flatMap { name -> String? in
            let stripped = (name as NSString).deletingPathExtension
            return stripped.isEmpty ? nil : stripped
        } ?? "image_\(index + 1)"

        guard let typeIdentifier,
              let type = UTType(typeIdentifier),
              let ext = type.preferredFilenameExtension else {
            return base
        }

        return "\(base).\(ext)"
    }

    private static func isHEIC(typeIdentifier: String?) -> Bool {
        guard let typeIdentifier, let type = UTType(typeIdentifier) else { return false }
        return type.conforms(to: .heic) || type.conforms(to: .heif)
    }

    /// EXIF에서 촬영일시를 읽는다. 사진 라이브러리 접근 권한 없이도 동작한다.
    private static func creationDate(from source: CGImageSource) -> Date? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }

        if let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any],
           let raw = (exif[kCGImagePropertyExifDateTimeOriginal] ?? exif[kCGImagePropertyExifDateTimeDigitized]) as? String,
           let date = exifDateFormatter.date(from: raw) {
            return date
        }

        if let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any],
           let raw = tiff[kCGImagePropertyTIFFDateTime] as? String,
           let date = exifDateFormatter.date(from: raw) {
            return date
        }

        return nil
    }
}
