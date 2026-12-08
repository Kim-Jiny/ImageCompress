//
//  MainViewModel.swift
//  ImageCompress
//
//  Created by 김미진 on 10/8/24.
//  Refactored for Clean Architecture
//

import Foundation
import UIKit

// MARK: - Actions (Coordinator에서 처리할 액션 정의)

struct MainViewModelActions {
    var onRequestImagePicker: (() -> Void)?
    var onShareImage: ((Data) -> Void)?
}

/// 저장 요청 결과
enum SaveOutcome {
    case success(count: Int)
    case partial(saved: Int, total: Int)
    case permissionDenied
    case failed
    /// 저장할 이미지가 없음
    case nothingToSave
}

// MARK: - MainViewModel의 Input, Output 정의

/// Input 프로토콜: 뷰에서 호출되는 메서드들
protocol MainViewModelInput {
    func viewDidLoad()
    func openAppSettings()
    func loadLatestVersion(completion: @escaping (String?) -> Void)
    func openImagePicker(_ sender: UIViewController)
    func shareCurrentImage(from sender: UIViewController)
    /// 선택한 모든 사진을 한 번에 공유한다.
    func shareAllImages(from sender: UIViewController)
    /// 선택한 모든 사진을 "파일" 앱으로 내보낸다.
    func exportToFiles(from sender: UIViewController)

    /// 권한 확인 → 전체 저장까지 처리한다. completion은 메인 스레드에서 한 번만 호출된다.
    func save(completion: @escaping (SaveOutcome) -> Void)

    func changeQuality(level: Int)
    func changeSize(level: Int)
    /// 0 끄기 / 1~4 CompressionTarget.options의 목표 용량
    func changeTargetSize(level: Int)
    func applyPreset(_ preset: CompressionPreset)

    func selectImage(at index: Int)
    func removeImage(at index: Int)
    func removeAllImages()

    func formatImageDate(_ date: Date) -> String?
}

/// Output 프로토콜: 뷰모델에서 뷰로 전달될 데이터들
protocol MainViewModelOutput {
    /// 선택된 이미지 목록. 항상 사용자가 고른 순서를 유지한다.
    var images: Observable<[CompressedImage]> { get }
    /// 현재 보고 있는 이미지의 인덱스
    var currentIndex: Observable<Int> { get }
    /// 현재 보고 있는 이미지 (없으면 nil)
    var currentImage: Observable<CompressedImage?> { get }
    /// 백그라운드 재압축 진행 여부
    var isProcessing: Observable<Bool> { get }
    /// 세그먼트 선택 상태 (새 이미지를 고르면 0으로 초기화된다)
    var qualityLevel: Observable<Int> { get }
    var sizeLevel: Observable<Int> { get }
    var targetSizeLevel: Observable<Int> { get }
}

/// MainViewModel 타입: Input과 Output을 모두 결합한 타입
typealias MainViewModel = MainViewModelInput & MainViewModelOutput

// MARK: - MainViewModel 구현 (ViewModel)

final class DefaultMainViewModel: NSObject, MainViewModel {

    // MARK: - Dependencies
    private let imageCompressUseCase: ImageCompressUseCase
    private let imageSaveUseCase: ImageSaveUseCase
    private let permissionUseCase: PermissionUseCase
    private let fetchAppVersionUseCase: FetchAppVersionUseCase
    private let imageProcessingRepository: ImageProcessingRepository
    private var actions: MainViewModelActions?

    private var imagePickerCoordinator: ImagePickerCoordinator?

    // MARK: - Output
    let images: Observable<[CompressedImage]> = Observable([])
    let currentIndex: Observable<Int> = Observable(0)
    let currentImage: Observable<CompressedImage?> = Observable(nil)
    let isProcessing: Observable<Bool> = Observable(false)
    let qualityLevel: Observable<Int> = Observable(0)
    let sizeLevel: Observable<Int> = Observable(0)
    let targetSizeLevel: Observable<Int> = Observable(0)

    // MARK: - Private State

    /// 이미지 선택 개수 제한
    private let maxImageSelection = 20

    /// 세그먼트를 빠르게 연타하면 백그라운드 작업이 여러 개 겹친다.
    /// 가장 마지막 요청의 결과만 반영하기 위한 토큰.
    private var processingToken = 0

    private lazy var dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    // MARK: - Init
    init(
        imageCompressUseCase: ImageCompressUseCase,
        imageSaveUseCase: ImageSaveUseCase,
        permissionUseCase: PermissionUseCase,
        fetchAppVersionUseCase: FetchAppVersionUseCase,
        imageProcessingRepository: ImageProcessingRepository,
        actions: MainViewModelActions? = nil
    ) {
        self.imageCompressUseCase = imageCompressUseCase
        self.imageSaveUseCase = imageSaveUseCase
        self.permissionUseCase = permissionUseCase
        self.fetchAppVersionUseCase = fetchAppVersionUseCase
        self.imageProcessingRepository = imageProcessingRepository
        self.actions = actions
        super.init()
    }
}

// MARK: - Input

extension DefaultMainViewModel {

    func viewDidLoad() {}

    func openAppSettings() {
        permissionUseCase.openAppSettings()
    }

    func loadLatestVersion(completion: @escaping (String?) -> Void) {
        fetchAppVersionUseCase.execute { latestVersion in
            if Thread.isMainThread {
                completion(latestVersion)
            } else {
                DispatchQueue.main.async { completion(latestVersion) }
            }
        }
    }

    /// PHPicker는 사진 라이브러리 권한이 필요 없다. 권한 확인 없이 곧바로 띄운다.
    func openImagePicker(_ sender: UIViewController) {
        let coordinator = ImagePickerCoordinator(presenter: sender, maxSelection: maxImageSelection)
        coordinator.delegate = self
        imagePickerCoordinator = coordinator
        coordinator.presentPicker()
    }

    func shareCurrentImage(from sender: UIViewController) {
        guard let image = currentImage.value else { return }
        presentShareSheet(for: [image], from: sender)
    }

    func shareAllImages(from sender: UIViewController) {
        presentShareSheet(for: images.value, from: sender)
    }

    func exportToFiles(from sender: UIViewController) {
        let targets = images.value
        guard !targets.isEmpty else { return }

        makeTemporaryFiles(for: targets) { urls in
            guard !urls.isEmpty else { return }
            // 임시 파일을 복사해 내보낸다. 사용자가 고른 위치에는 원본 파일이 남지 않는다.
            let picker = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
            sender.present(picker, animated: true)
        }
    }

    func save(completion: @escaping (SaveOutcome) -> Void) {
        let targets = images.value

        guard !targets.isEmpty else {
            completion(.nothingToSave)
            return
        }

        permissionUseCase.checkPhotoLibraryAddOnlyPermission { [weak self] granted in
            guard let self else { return }

            guard granted else {
                completion(.permissionDenied)
                return
            }

            self.imageSaveUseCase.saveAll(targets) { result in
                if result.isCompleteSuccess {
                    completion(.success(count: result.savedCount))
                } else if result.savedCount > 0 {
                    completion(.partial(saved: result.savedCount, total: result.total))
                } else {
                    completion(.failed)
                }
            }
        }
    }

    func changeQuality(level: Int) {
        guard qualityLevel.value != level else { return }
        qualityLevel.value = level
        reprocessAll()
    }

    func changeSize(level: Int) {
        guard sizeLevel.value != level else { return }
        sizeLevel.value = level
        reprocessAll()
    }

    func changeTargetSize(level: Int) {
        guard targetSizeLevel.value != level else { return }
        targetSizeLevel.value = level
        reprocessAll()
    }

    func applyPreset(_ preset: CompressionPreset) {
        let changed = qualityLevel.value != preset.qualityLevel
            || sizeLevel.value != preset.sizeLevel
            || targetSizeLevel.value != preset.targetLevel
        guard changed else { return }

        qualityLevel.value = preset.qualityLevel
        sizeLevel.value = preset.sizeLevel
        targetSizeLevel.value = preset.targetLevel
        reprocessAll()
    }

    func selectImage(at index: Int) {
        guard images.value.indices.contains(index) else { return }
        currentIndex.value = index
        currentImage.value = images.value[index]
    }

    func removeImage(at index: Int) {
        guard images.value.indices.contains(index) else { return }

        var updated = images.value
        updated.remove(at: index)
        images.value = updated

        // 진행 중이던 재압축 결과에는 방금 지운 이미지가 포함돼 있다. 결과를 버려야 되살아나지 않는다.
        let wasProcessing = isProcessing.value
        processingToken &+= 1

        if updated.isEmpty {
            currentIndex.value = 0
            currentImage.value = nil
            isProcessing.value = false
            return
        }

        let newIndex = min(currentIndex.value, updated.count - 1)
        currentIndex.value = newIndex
        currentImage.value = updated[newIndex]

        // 남은 이미지는 현재 설정으로 다시 처리한다.
        if wasProcessing {
            reprocessAll()
        }
    }

    func removeAllImages() {
        processingToken &+= 1
        images.value = []
        currentIndex.value = 0
        currentImage.value = nil
        isProcessing.value = false
    }

    func formatImageDate(_ date: Date) -> String? {
        dateFormatter.string(from: date)
    }
}

// MARK: - Private Helpers

private extension DefaultMainViewModel {

    /// 현재 (품질, 크기) 조합으로 전체 이미지를 백그라운드에서 다시 만든다.
    func reprocessAll() {
        let targets = images.value
        guard !targets.isEmpty else { return }

        processingToken &+= 1
        let token = processingToken
        isProcessing.value = true

        imageCompressUseCase.process(
            targets,
            qualityLevel: qualityLevel.value,
            sizeLevel: sizeLevel.value,
            targetBytes: CompressionTarget.bytes(forLevel: targetSizeLevel.value)
        ) { [weak self] updated in
            guard let self else { return }
            // 더 최신 요청이 이미 시작됐다면 이 결과는 버린다.
            guard token == self.processingToken else { return }

            self.isProcessing.value = false
            self.images.value = updated

            let index = min(self.currentIndex.value, max(0, updated.count - 1))
            self.currentIndex.value = index
            self.currentImage.value = updated.indices.contains(index) ? updated[index] : nil
        }
    }

    /// 공유 시트를 띄운다. 파일 준비(메타데이터 처리)는 백그라운드에서 하고 시트만 메인에서 띄운다.
    func presentShareSheet(for targets: [CompressedImage], from sender: UIViewController) {
        guard !targets.isEmpty else { return }

        makeTemporaryFiles(for: targets) { urls in
            guard !urls.isEmpty else { return }

            // UIImage로 공유하면 시스템이 다시 인코딩해 압축 결과가 사라진다. 파일 자체를 공유한다.
            let activityViewController = UIActivityViewController(activityItems: urls, applicationActivities: nil)
            if let popover = activityViewController.popoverPresentationController {
                popover.sourceView = sender.view
                popover.sourceRect = CGRect(
                    x: sender.view.bounds.midX,
                    y: sender.view.bounds.midY,
                    width: 0,
                    height: 0
                )
                popover.permittedArrowDirections = []
            }

            sender.present(activityViewController, animated: true)
        }
    }

    /// 내보낼 파일들을 임시 폴더에 만든다. 이전에 만든 파일은 정리한다.
    /// 같은 이름이 여러 장이면 뒤에 번호를 붙여 덮어쓰지 않게 한다.
    func makeTemporaryFiles(for targets: [CompressedImage], completion: @escaping ([URL]) -> Void) {
        let saveUseCase = imageSaveUseCase

        DispatchQueue.global(qos: .userInitiated).async {
            let fileManager = FileManager.default
            let directory = fileManager.temporaryDirectory.appendingPathComponent("share", isDirectory: true)

            try? fileManager.removeItem(at: directory)
            guard (try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)) != nil else {
                DispatchQueue.main.async { completion([]) }
                return
            }

            var usedNames: [String: Int] = [:]
            var urls: [URL] = []

            for image in targets {
                autoreleasepool {
                    let base = (image.name as NSString).deletingPathExtension
                    let stem = base.isEmpty ? "image" : base
                    let count = usedNames[stem, default: 0]
                    usedNames[stem] = count + 1

                    let name = count == 0 ? stem : "\(stem)-\(count + 1)"
                    let url = directory.appendingPathComponent("\(name).\(image.format.fileExtension)")

                    let data = saveUseCase.exportData(for: image)
                    if (try? data.write(to: url, options: .atomic)) != nil {
                        urls.append(url)
                    }
                }
            }

            DispatchQueue.main.async { completion(urls) }
        }
    }
}

// MARK: - ImagePickerDelegate

extension DefaultMainViewModel: ImagePickerDelegate {

    func imagePicker(_ coordinator: ImagePickerCoordinator, didPick pickedImages: [PickedImage]) {
        // 새로 고른 이미지는 항상 원본 상태에서 시작한다.
        qualityLevel.value = 0
        sizeLevel.value = 0
        targetSizeLevel.value = 0
        processingToken &+= 1

        var newImages: [CompressedImage] = []
        newImages.reserveCapacity(pickedImages.count)

        for picked in pickedImages {
            // 헤더만 읽으므로 전체 디코딩이 일어나지 않는다.
            guard let size = imageProcessingRepository.getImageSize(from: picked.data) else { continue }

            newImages.append(
                CompressedImage(
                    name: picked.name,
                    originalData: picked.data,
                    compressedData: picked.data,
                    metadata: ImageMetadata(creationDate: picked.creationDate),
                    size: size,
                    quality: .original,
                    format: .jpeg
                )
            )
        }

        guard !newImages.isEmpty else {
            removeAllImages()
            return
        }

        self.images.value = newImages
        currentIndex.value = 0
        currentImage.value = newImages[0]

        // HEIC 원본이나 설정 포맷과 다른 입력을 곧바로 출력 포맷으로 정규화한다.
        // (원본 품질 + 원본 크기 + 포맷 일치면 재인코딩 없이 즉시 반환된다.)
        reprocessAll()
    }

    func imagePickerDidCancel(_ coordinator: ImagePickerCoordinator) {
        // 선택을 취소한 경우 기존 상태를 그대로 둔다.
    }
}
