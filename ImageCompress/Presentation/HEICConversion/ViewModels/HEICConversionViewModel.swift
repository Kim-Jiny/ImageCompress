//
//  HEICConversionViewModel.swift
//  ImageCompress
//
//  Created by Clean Architecture
//

import Foundation
import UIKit

// MARK: - Input Protocol

protocol HEICConversionViewModelInput {
    func viewDidLoad()
    func selectImages(_ sender: UIViewController)
    func removeImage(at index: Int)
    func removeAllImages()
    func setOutputFormat(_ format: ImageFormat)
    func setQuality(_ quality: ImageQuality)
    func convertAll()
    func saveAll()
}

// MARK: - Output Protocol

protocol HEICConversionViewModelOutput {
    var selectedImages: Observable<[PickedImage]> { get }
    var conversionResults: Observable<[ConversionResult]> { get }
    var conversionProgress: Observable<ConversionProgress?> { get }
    var isConverting: Observable<Bool> { get }
    var isSaving: Observable<Bool> { get }
    var outputFormat: Observable<ImageFormat> { get }
    var quality: Observable<ImageQuality> { get }

    var totalOriginalSize: Int { get }
    var totalConvertedSize: Int { get }

    /// 1회성 이벤트. Observable로 두면 화면 재진입 시 지난 알럿이 다시 뜬다.
    var onError: ((String) -> Void)? { get set }
    var onSaveCompleted: ((BatchSaveResult) -> Void)? { get set }
}

/// HEICConversionViewModel 타입
typealias HEICConversionViewModel = HEICConversionViewModelInput & HEICConversionViewModelOutput

// MARK: - Implementation

final class DefaultHEICConversionViewModel: HEICConversionViewModel {

    // MARK: - Dependencies
    private let heicConversionUseCase: HEICConversionUseCase
    private let permissionUseCase: PermissionUseCase
    private var imagePickerCoordinator: ImagePickerCoordinator?

    // MARK: - Output
    let selectedImages: Observable<[PickedImage]> = Observable([])
    let conversionResults: Observable<[ConversionResult]> = Observable([])
    let conversionProgress: Observable<ConversionProgress?> = Observable(nil)
    let isConverting: Observable<Bool> = Observable(false)
    let isSaving: Observable<Bool> = Observable(false)
    let outputFormat: Observable<ImageFormat> = Observable(.jpeg)
    let quality: Observable<ImageQuality> = Observable(.high)

    var onError: ((String) -> Void)?
    var onSaveCompleted: ((BatchSaveResult) -> Void)?

    var totalOriginalSize: Int {
        // 변환 결과가 있으면 그 결과의 원본 합계를 쓴다. (일부 실패 시 개수가 다를 수 있음)
        let results = conversionResults.value
        guard results.isEmpty else {
            return results.reduce(0) { $0 + $1.originalSize }
        }
        return selectedImages.value.reduce(0) { $0 + $1.byteCount }
    }

    var totalConvertedSize: Int {
        conversionResults.value.reduce(0) { $0 + $1.convertedSize }
    }

    private let maxSelection = 50

    // MARK: - Init
    init(
        heicConversionUseCase: HEICConversionUseCase,
        permissionUseCase: PermissionUseCase
    ) {
        self.heicConversionUseCase = heicConversionUseCase
        self.permissionUseCase = permissionUseCase
    }

    // MARK: - Input

    func viewDidLoad() {}

    func selectImages(_ sender: UIViewController) {
        guard !isConverting.value, !isSaving.value else { return }
        let coordinator = ImagePickerCoordinator(presenter: sender, maxSelection: maxSelection)
        coordinator.delegate = self
        imagePickerCoordinator = coordinator
        coordinator.presentPicker()
    }

    func removeImage(at index: Int) {
        // 변환/저장 중에 목록을 바꾸면 끝난 결과가 현재 목록과 어긋난다.
        guard !isConverting.value, !isSaving.value else { return }
        guard selectedImages.value.indices.contains(index) else { return }

        var images = selectedImages.value
        images.remove(at: index)
        selectedImages.value = images

        // 변환 결과는 선택 목록과 1:1로 대응하지 않는다(실패 항목이 빠져 있을 수 있음).
        // 인덱스로 맞춰 지우면 엉뚱한 결과가 남으므로 통째로 무효화한다.
        conversionResults.value = []
    }

    func removeAllImages() {
        guard !isConverting.value, !isSaving.value else { return }
        selectedImages.value = []
        conversionResults.value = []
        conversionProgress.value = nil
    }

    func setOutputFormat(_ format: ImageFormat) {
        guard !isConverting.value, outputFormat.value != format else { return }
        outputFormat.value = format
        conversionResults.value = []
    }

    func setQuality(_ newQuality: ImageQuality) {
        guard !isConverting.value, quality.value != newQuality else { return }
        quality.value = newQuality
        conversionResults.value = []
    }

    func convertAll() {
        guard !selectedImages.value.isEmpty, !isConverting.value else { return }

        isConverting.value = true
        conversionResults.value = []

        let images = selectedImages.value.map { (data: $0.data, name: $0.name) }

        heicConversionUseCase.convertBatch(
            images: images,
            to: outputFormat.value,
            quality: quality.value,
            progress: { [weak self] progress in
                self?.conversionProgress.value = progress
            },
            completion: { [weak self] result in
                guard let self else { return }

                self.isConverting.value = false
                self.conversionProgress.value = nil
                self.conversionResults.value = result.results

                if !result.failedNames.isEmpty {
                    let message = String(
                        format: NSLocalizedString("conversion_partial_failed_format", comment: ""),
                        result.failedNames.count
                    )
                    self.onError?(message)
                }

                // 변환 후 저장: 성공한 결과가 있으면 바로 사진 앱에 저장한다.
                if !result.results.isEmpty {
                    self.saveAll()
                }
            }
        )
    }

    func saveAll() {
        guard !conversionResults.value.isEmpty, !isSaving.value else { return }

        permissionUseCase.checkPhotoLibraryAddOnlyPermission { [weak self] hasPermission in
            guard let self else { return }

            guard hasPermission else {
                self.onError?(NSLocalizedString("photo_permission_body", comment: ""))
                return
            }

            self.performSave()
        }
    }

    // MARK: - Private

    private func performSave() {
        isSaving.value = true

        heicConversionUseCase.saveConvertedImages(results: conversionResults.value) { [weak self] result in
            guard let self else { return }

            self.isSaving.value = false

            if result.savedCount > 0 {
                self.onSaveCompleted?(result)
            } else {
                self.onError?(NSLocalizedString("error_save_failed", comment: ""))
            }
        }
    }
}

// MARK: - ImagePickerDelegate

extension DefaultHEICConversionViewModel: ImagePickerDelegate {

    func imagePicker(_ coordinator: ImagePickerCoordinator, didPick pickedImages: [PickedImage]) {
        selectedImages.value = pickedImages
        conversionResults.value = []
        conversionProgress.value = nil
    }

    func imagePickerDidCancel(_ coordinator: ImagePickerCoordinator) {
        // 취소 시 기존 선택을 유지한다.
    }
}
