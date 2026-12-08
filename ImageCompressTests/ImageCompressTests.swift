//
//  ImageCompressTests.swift
//  ImageCompressTests
//
//  Created by 김미진 on 10/8/24.
//

import XCTest
import ImageIO
import UniformTypeIdentifiers
import CoreGraphics
@testable import LitePhoto

// MARK: - Test Doubles

private final class StubSettingsRepository: SettingsRepository {
    var imageFormat: ImageFormat
    var defaultQuality: ImageQuality = .original
    var removesMetadata = true

    init(imageFormat: ImageFormat = .jpeg) {
        self.imageFormat = imageFormat
    }
}

// MARK: - Fixtures

private enum Fixture {

    /// EXIF/GPS 메타데이터를 포함한 JPEG를 메모리에 만든다.
    static func jpeg(width: Int, height: Int, withMetadata: Bool = true) -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let context = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )!

        // 단색이면 품질별 압축 크기 비교가 무의미하므로 변화가 많은 패턴을 그린다.
        for y in stride(from: 0, to: height, by: 4) {
            for x in stride(from: 0, to: width, by: 4) {
                context.setFillColor(
                    red: CGFloat(x % 255) / 255.0,
                    green: CGFloat(y % 255) / 255.0,
                    blue: CGFloat((x ^ y) % 255) / 255.0,
                    alpha: 1
                )
                context.fill(CGRect(x: x, y: y, width: 4, height: 4))
            }
        }

        let cgImage = context.makeImage()!
        let output = NSMutableData()
        let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil
        )!

        var properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 1.0]
        if withMetadata {
            properties[kCGImagePropertyExifDictionary] = [
                kCGImagePropertyExifDateTimeOriginal: "2024:03:15 14:30:00",
                kCGImagePropertyExifUserComment: "test-fixture"
            ]
            properties[kCGImagePropertyGPSDictionary] = [
                kCGImagePropertyGPSLatitude: 37.5665,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 126.9780,
                kCGImagePropertyGPSLongitudeRef: "E"
            ]
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        CGImageDestinationFinalize(destination)
        return output as Data
    }

    static func properties(of data: Data) -> [CFString: Any] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return [:] }
        return CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
    }

    static func typeIdentifier(of data: Data) -> String? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceGetType(source) as String?
    }

    static func compressedImage(width: Int = 400, height: Int = 300) -> CompressedImage {
        let data = jpeg(width: width, height: height)
        return CompressedImage(
            name: "sample.HEIC",
            originalData: data,
            compressedData: data,
            metadata: ImageMetadata(creationDate: nil),
            size: ImageSize(width: Double(width), height: Double(height)),
            quality: .original,
            format: .jpeg
        )
    }
}

// MARK: - 값 객체 매핑

final class ValueMappingTests: XCTestCase {

    func testQualityLevelMapping() {
        XCTAssertEqual(ImageQuality.from(level: 0), .original)
        XCTAssertEqual(ImageQuality.from(level: 1), .normal)
        XCTAssertEqual(ImageQuality.from(level: 2), .low)
        XCTAssertEqual(ImageQuality.from(level: 3), .minimum)
        // 범위를 벗어난 값이 와도 크래시하지 않고 원본으로 떨어져야 한다.
        XCTAssertEqual(ImageQuality.from(level: 99), .original)
        XCTAssertEqual(ImageQuality.from(level: -1), .original)
    }

    func testSizeScaleFactorMapping() {
        XCTAssertEqual(ImageSize.scaleFactor(for: 0), 1.0)
        XCTAssertEqual(ImageSize.scaleFactor(for: 1), 0.75)
        XCTAssertEqual(ImageSize.scaleFactor(for: 2), 0.5)
        XCTAssertEqual(ImageSize.scaleFactor(for: 3), 0.25)
        XCTAssertEqual(ImageSize.scaleFactor(for: 99), 1.0)
    }

    func testCompressionRatioGuardsAgainstZeroDivision() {
        let empty = CompressedImage(name: "x", originalData: Data(), compressedData: Data())
        XCTAssertEqual(empty.compressionRatio, 1.0, "0바이트 원본에서 NaN이 나오면 안 된다")
    }

    /// 저장 파일명은 원본 확장자가 아니라 실제 출력 포맷의 확장자를 써야 한다.
    func testConversionResultReplacesFileExtension() {
        let result = ConversionResult(
            originalName: "IMG_0001.HEIC",
            convertedData: Data([0x01]),
            originalSize: 100,
            convertedSize: 40,
            format: .jpeg
        )
        XCTAssertEqual(result.outputFilename, "IMG_0001.jpeg")
        XCTAssertEqual(result.savedPercentage, 60, accuracy: 0.001)
    }

    func testConversionProgressGuardsAgainstZeroTotal() {
        let progress = ConversionProgress(current: 0, total: 0, currentFileName: "")
        XCTAssertEqual(progress.fraction, 0, "총 개수가 0일 때 NaN이 나오면 안 된다")
    }
}

// MARK: - 이미지 처리 (ImageIO)

final class ImageProcessingRepositoryTests: XCTestCase {

    private let sut = DefaultImageProcessingRepository()

    func testGetImageSizeReadsDimensions() {
        let data = Fixture.jpeg(width: 640, height: 480)
        let size = sut.getImageSize(from: data)
        XCTAssertEqual(size?.width, 640)
        XCTAssertEqual(size?.height, 480)
    }

    func testGetImageSizeReturnsNilForGarbage() {
        XCTAssertNil(sut.getImageSize(from: Data([0x00, 0x01, 0x02])))
        XCTAssertNil(sut.getImageSize(from: Data()))
    }

    /// 원본 품질 + 원본 크기 + 포맷 일치면 재인코딩 없이 원본 바이트를 그대로 돌려줘야 한다.
    func testOriginalQualityAndSizeReturnsUntouchedData() {
        let data = Fixture.jpeg(width: 320, height: 240)
        let result = sut.compress(data, quality: .original, size: ImageSize(width: 320, height: 240), format: .jpeg)

        guard case .success(let output) = result else { return XCTFail("압축 실패") }
        XCTAssertEqual(output, data, "패스스루 경로에서 데이터가 변형되면 안 된다")
    }

    func testResizeProducesRequestedDimensions() {
        let data = Fixture.jpeg(width: 800, height: 600)
        let result = sut.compress(data, quality: .normal, size: ImageSize(width: 400, height: 300), format: .jpeg)

        guard case .success(let output) = result else { return XCTFail("압축 실패") }
        let size = sut.getImageSize(from: output)
        XCTAssertEqual(size?.width, 400)
        XCTAssertEqual(size?.height, 300)
    }

    /// "원본" 품질을 골랐는데 몰래 0.8로 재인코딩하던 문제.
    func testOriginalQualityDoesNotSilentlyDegrade() {
        let data = Fixture.jpeg(width: 600, height: 600)
        let half = ImageSize(width: 300, height: 300)

        guard case .success(let atOriginal) = sut.compress(data, quality: .original, size: half, format: .jpeg),
              case .success(let atMinimum) = sut.compress(data, quality: .minimum, size: half, format: .jpeg) else {
            return XCTFail("압축 실패")
        }

        XCTAssertGreaterThan(
            atOriginal.count, atMinimum.count,
            "원본 품질이 최소 품질보다 큰 파일이어야 한다"
        )
    }

    func testPngOutputIsActuallyPng() {
        let data = Fixture.jpeg(width: 200, height: 200)
        let result = sut.compress(data, quality: .normal, size: ImageSize(width: 200, height: 200), format: .png)

        guard case .success(let output) = result else { return XCTFail("압축 실패") }
        XCTAssertEqual(Fixture.typeIdentifier(of: output), UTType.png.identifier)
    }

    func testLowerQualityProducesSmallerFiles() {
        let data = Fixture.jpeg(width: 500, height: 500)
        let size = ImageSize(width: 500, height: 500)

        let sizes: [Int] = [ImageQuality.high, .normal, .low, .minimum].compactMap {
            guard case .success(let output) = sut.compress(data, quality: $0, size: size, format: .jpeg) else { return nil }
            return output.count
        }

        XCTAssertEqual(sizes.count, 4)
        XCTAssertEqual(sizes, sizes.sorted(by: >), "품질을 낮출수록 파일이 작아져야 한다: \(sizes)")
    }

    /// 압축 결과물은 CGImage에서 새로 쓰기 때문에 EXIF/GPS가 남지 않아야 한다.
    func testCompressedOutputCarriesNoExifOrGps() {
        let data = Fixture.jpeg(width: 400, height: 400, withMetadata: true)
        XCTAssertNotNil(Fixture.properties(of: data)[kCGImagePropertyGPSDictionary], "픽스처에 GPS가 있어야 함")

        guard case .success(let output) = sut.compress(
            data, quality: .normal, size: ImageSize(width: 200, height: 200), format: .jpeg
        ) else { return XCTFail("압축 실패") }

        let properties = Fixture.properties(of: output)
        XCTAssertNil(properties[kCGImagePropertyGPSDictionary], "GPS 정보가 남아 있으면 안 된다")
        XCTAssertNil(
            (properties[kCGImagePropertyExifDictionary] as? [CFString: Any])?[kCGImagePropertyExifUserComment],
            "EXIF 사용자 코멘트가 남아 있으면 안 된다"
        )
    }

    /// nil properties를 넘기면 원본 메타데이터가 그대로 복사되던 버그.
    func testRemoveMetadataActuallyStripsGps() {
        let data = Fixture.jpeg(width: 300, height: 300, withMetadata: true)
        XCTAssertNotNil(Fixture.properties(of: data)[kCGImagePropertyGPSDictionary])

        guard let cleaned = sut.removeMetadata(from: data) else { return XCTFail("메타데이터 제거 실패") }

        XCTAssertNil(Fixture.properties(of: cleaned)[kCGImagePropertyGPSDictionary], "GPS가 제거되지 않았다")
        XCTAssertEqual(sut.getImageSize(from: cleaned)?.width, 300, "픽셀 크기는 유지되어야 한다")
    }

    func testCompressRejectsInvalidData() {
        let result = sut.compress(
            Data([0xFF, 0xD8]), quality: .normal, size: ImageSize(width: 10, height: 10), format: .jpeg
        )
        guard case .failure(let error) = result else { return XCTFail("실패해야 한다") }
        XCTAssertEqual(error, .invalidImageData)
    }
}

// MARK: - 압축 UseCase

final class ImageCompressUseCaseTests: XCTestCase {

    private func makeSUT(format: ImageFormat = .jpeg) -> ImageCompressUseCase {
        DefaultImageCompressUseCase(
            imageProcessingRepository: DefaultImageProcessingRepository(),
            settingsRepository: StubSettingsRepository(imageFormat: format)
        )
    }

    /// 결과는 언제나 originalData에서 새로 만들어야 한다.
    /// 직전 결과에 덧씌우면 품질을 낮췄다가 다시 올렸을 때 원래대로 돌아오지 못한다.
    func testProcessIsRecoverableFromOriginal() {
        let sut = makeSUT()
        let image = Fixture.compressedImage(width: 500, height: 500)

        guard case .success(let degraded) = sut.process(image, qualityLevel: 3, sizeLevel: 3),
              case .success(let restored) = sut.process(degraded, qualityLevel: 0, sizeLevel: 0) else {
            return XCTFail("처리 실패")
        }

        XCTAssertEqual(restored.compressedData, image.originalData, "원본 설정으로 되돌리면 원본 바이트여야 한다")
        XCTAssertEqual(restored.size.width, 500)
        XCTAssertLessThan(degraded.compressedData.count, image.originalData.count)
        XCTAssertEqual(degraded.size.width, 125, "500 * 0.25")
    }

    func testProcessAppliesSettingsFormat() {
        let sut = makeSUT(format: .png)
        let image = Fixture.compressedImage(width: 200, height: 200)

        guard case .success(let output) = sut.process(image, qualityLevel: 1, sizeLevel: 0) else {
            return XCTFail("처리 실패")
        }

        XCTAssertEqual(output.format, .png)
        XCTAssertEqual(Fixture.typeIdentifier(of: output.compressedData), UTType.png.identifier)
    }

    /// 배치 처리는 메인 스레드에서, 순서와 개수를 그대로 유지한 채 완료돼야 한다.
    func testBatchProcessPreservesOrderAndCountOnMainThread() {
        let sut = makeSUT()
        let images = (0..<5).map { Fixture.compressedImage(width: 100 + $0 * 20, height: 100) }
        let expectedIDs = images.map(\.id)

        let expectation = expectation(description: "배치 완료")
        var output: [CompressedImage] = []
        var completedOnMain = false

        sut.process(images, qualityLevel: 2, sizeLevel: 2) { result in
            completedOnMain = Thread.isMainThread
            output = result
            expectation.fulfill()
        }

        wait(for: [expectation], timeout: 30)

        XCTAssertTrue(completedOnMain, "completion은 메인 스레드에서 호출돼야 한다")
        XCTAssertEqual(output.count, images.count, "개수가 보존돼야 한다")
        XCTAssertEqual(output.map(\.id), expectedIDs, "순서가 보존돼야 한다")
    }

    /// 깨진 이미지가 섞여 있어도 배열 길이와 순서가 무너지면 안 된다.
    func testBatchKeepsSlotForFailedItem() {
        let sut = makeSUT()
        let broken = CompressedImage(
            name: "broken.jpg",
            originalData: Data([0xFF, 0xD8, 0x00]),
            compressedData: Data([0xFF, 0xD8, 0x00])
        )
        let images = [Fixture.compressedImage(), broken, Fixture.compressedImage()]

        let expectation = expectation(description: "배치 완료")
        var output: [CompressedImage] = []
        sut.process(images, qualityLevel: 1, sizeLevel: 1) { output = $0; expectation.fulfill() }
        wait(for: [expectation], timeout: 30)

        XCTAssertEqual(output.count, 3)
        XCTAssertEqual(output[1].id, broken.id, "실패한 항목은 직전 상태를 유지해야 한다")
    }

    func testEmptyBatchStillCallsCompletion() {
        let sut = makeSUT()
        let expectation = expectation(description: "빈 배치 완료")
        sut.process([], qualityLevel: 0, sizeLevel: 0) { result in
            XCTAssertTrue(result.isEmpty)
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 5)
    }
}

// MARK: - Observable

final class ObservableTests: XCTestCase {

    func testObserveDeliversCurrentValueImmediately() {
        let sut = Observable(42)
        let owner = NSObject()
        var received: [Int] = []

        sut.observe(on: owner) { received.append($0) }
        XCTAssertEqual(received, [42])

        sut.value = 7
        XCTAssertEqual(received, [42, 7])
        _ = owner
    }

    /// 관찰자가 해제되면 더 이상 통지 대상이 아니어야 한다.
    func testDeallocatedObserverStopsReceiving() {
        let sut = Observable(0)
        var received = 0

        autoreleasepool {
            let owner = NSObject()
            sut.observe(on: owner) { _ in received += 1 }
            sut.value = 1
            XCTAssertEqual(received, 2)
            _ = owner
        }

        sut.value = 2
        XCTAssertEqual(received, 2, "해제된 관찰자에게 통지가 가면 안 된다")
    }

    func testRemoveObserverStopsDelivery() {
        let sut = Observable("a")
        let owner = NSObject()
        var received: [String] = []

        sut.observe(on: owner) { received.append($0) }
        sut.remove(observer: owner)
        sut.value = "b"

        XCTAssertEqual(received, ["a"])
        _ = owner
    }

    /// 백그라운드에서 값을 바꿔도 관찰 블록은 메인 스레드에서 실행돼야 한다.
    func testNotificationIsDeliveredOnMainThread() {
        let sut = Observable(0)
        let owner = NSObject()
        let expectation = expectation(description: "메인 스레드 통지")
        var deliveredOnMain: Bool?

        sut.observe(on: owner) { value in
            guard value == 99 else { return }
            deliveredOnMain = Thread.isMainThread
            expectation.fulfill()
        }

        DispatchQueue.global().async { sut.value = 99 }

        wait(for: [expectation], timeout: 5)
        XCTAssertEqual(deliveredOnMain, true)
        _ = owner
    }

    /// 여러 스레드에서 동시에 읽고 써도 크래시하지 않아야 한다.
    func testConcurrentAccessDoesNotCrash() {
        let sut = Observable(0)

        DispatchQueue.concurrentPerform(iterations: 500) { index in
            sut.value = index
            _ = sut.value
        }

        XCTAssertGreaterThanOrEqual(sut.value, 0)
    }
}

// MARK: - 저장 결과 집계

final class BatchSaveResultTests: XCTestCase {

    func testCompleteSuccess() {
        let result = BatchSaveResult(savedCount: 3, failedCount: 0)
        XCTAssertTrue(result.isCompleteSuccess)
        XCTAssertEqual(result.total, 3)
    }

    func testPartialFailureIsNotCompleteSuccess() {
        let result = BatchSaveResult(savedCount: 2, failedCount: 1)
        XCTAssertFalse(result.isCompleteSuccess)
        XCTAssertEqual(result.total, 3)
    }

    func testZeroSavedIsNotSuccess() {
        XCTAssertFalse(BatchSaveResult(savedCount: 0, failedCount: 0).isCompleteSuccess)
        XCTAssertFalse(BatchSaveResult(savedCount: 0, failedCount: 5).isCompleteSuccess)
    }
}

// MARK: - 현지화 / Info.plist

final class LocalizationTests: XCTestCase {

    private let appBundle = Bundle(for: DefaultImageRepository.self)

    /// 코드에서 참조하는 키가 모든 지원 언어에 존재해야 한다.
    /// 없으면 사용자에게 "heic_conversion_title" 같은 키 문자열이 그대로 노출된다.
    func testAllUsedKeysExistInEverySupportedLanguage() {
        let keys = [
            "add_photo_title", "add_photo_body", "image_weight", "image_weight_body",
            "image_size", "image_size_body", "original", "normal", "low", "minimum",
            "compress", "setting", "heic_convert", "heic_conversion_title", "heic_conversion_desc",
            "select_images", "output_format", "image_quality", "high", "convert",
            "save_all", "save_complete", "download_complete", "download_complete_body",
            "images_saved_format", "images_saved_partial_format", "save_failed_body",
            "heic_selection_summary_format", "conversion_result_format",
            "conversion_partial_failed_format", "error", "ok", "cancel", "go_setting",
            "photo_permission_title", "photo_permission_body",
            "error_invalid_image", "error_conversion_failed", "error_unsupported_format", "error_save_failed",
            "compress_empty_title", "compress_empty_body", "save", "share", "add_photos", "remove_photo",
            "previous_photo", "next_photo", "total_summary_format", "app_info",
            "presets_title", "preset_original", "preset_email", "preset_social", "preset_smallest",
            "target_size_title", "target_size_body", "target_off", "compare_hint", "compare_original",
            "share_current", "share_all_format", "save_to_files", "strip_metadata", "strip_metadata_footer",
            "advanced_settings", "heic_empty_title"
        ]
        let languages = ["ko", "en", "ja", "de", "fr", "vi", "ms"]

        for language in languages {
            guard let path = appBundle.path(forResource: language, ofType: "lproj"),
                  let bundle = Bundle(path: path) else {
                XCTFail("\(language).lproj 번들을 찾을 수 없음")
                continue
            }

            for key in keys {
                let value = bundle.localizedString(forKey: key, value: "@@MISSING@@", table: nil)
                XCTAssertNotEqual(value, "@@MISSING@@", "[\(language)] '\(key)' 번역 누락")
            }
        }
    }

    /// Info.plist 권한 문구는 비어 있으면 안 된다. (앱스토어 리젝 사유)
    func testPhotoAddUsageDescriptionIsNotEmpty() {
        let description = appBundle.object(forInfoDictionaryKey: "NSPhotoLibraryAddUsageDescription") as? String
        XCTAssertNotNil(description, "NSPhotoLibraryAddUsageDescription이 없음")
        XCTAssertFalse((description ?? "").trimmingCharacters(in: .whitespaces).isEmpty, "권한 문구가 비어 있음")
    }

    /// 사진 읽기 권한은 더 이상 요청하지 않으므로 키가 남아 있으면 안 된다.
    func testPhotoLibraryReadUsageDescriptionIsAbsent() {
        XCTAssertNil(
            appBundle.object(forInfoDictionaryKey: "NSPhotoLibraryUsageDescription"),
            "PHPicker만 쓰므로 읽기 권한 문구는 없어야 한다"
        )
    }
}

// MARK: - 목표 용량 압축

private final class StubImageRepository: ImageRepository {
    func saveToPhotoLibrary(_ image: CompressedImage, completion: @escaping (Result<Void, ImageRepositoryError>) -> Void) {
        completion(.success(()))
    }
}

final class TargetSizeCompressionTests: XCTestCase {

    private let sut = DefaultImageProcessingRepository()

    private func original(_ width: Int = 1200, _ height: Int = 900) -> (data: Data, size: ImageSize) {
        (Fixture.jpeg(width: width, height: height), ImageSize(width: Double(width), height: Double(height)))
    }

    func testResultFitsUnderTarget() {
        let (data, size) = original()
        let target = data.count / 4

        guard case .success(let output) = sut.compress(data, targetBytes: target, size: size, format: .jpeg) else {
            return XCTFail("압축 실패")
        }
        XCTAssertLessThanOrEqual(output.count, target, "목표 용량 이하여야 한다")
        XCTAssertNotNil(sut.getImageSize(from: output), "결과는 유효한 이미지여야 한다")
    }

    /// 목표를 맞추는 가장 높은 품질을 찾아야 한다. 목표보다 한참 작게 만들면 화질을 낭비한 것이다.
    func testResultIsCloseToTargetNotWastefullySmall() {
        let (data, size) = original()
        let target = data.count / 3

        guard case .success(let output) = sut.compress(data, targetBytes: target, size: size, format: .jpeg) else {
            return XCTFail("압축 실패")
        }
        XCTAssertGreaterThan(output.count, target / 3, "목표의 1/3보다 작아지면 품질을 너무 깎은 것")
    }

    func testAlreadySmallEnoughReturnsOriginalBytes() {
        let (data, size) = original(400, 300)

        guard case .success(let output) = sut.compress(data, targetBytes: data.count + 1000, size: size, format: .jpeg) else {
            return XCTFail("압축 실패")
        }
        XCTAssertEqual(output, data, "이미 목표 이하면 재인코딩하지 않는다")
    }

    /// 품질을 최저로 낮춰도 못 맞추면 해상도를 줄여서라도 맞춰야 한다.
    func testShrinksDimensionsWhenQualityAloneIsNotEnough() {
        let (data, size) = original(1600, 1200)
        let target = 6_000

        guard case .success(let output) = sut.compress(data, targetBytes: target, size: size, format: .jpeg),
              let outputSize = sut.getImageSize(from: output) else {
            return XCTFail("압축 실패")
        }
        XCTAssertLessThanOrEqual(output.count, target)
        XCTAssertLessThan(outputSize.width, size.width, "해상도가 줄어야 한다")
    }

    func testImpossibleTargetStillReturnsSmallestResult() {
        let (data, size) = original(400, 300)

        guard case .success(let output) = sut.compress(data, targetBytes: 10, size: size, format: .jpeg) else {
            return XCTFail("못 맞춰도 실패 대신 가장 작은 결과를 돌려줘야 한다")
        }
        XCTAssertLessThan(output.count, data.count)
    }

    func testPngTargetReducesDimensionsOnly() {
        let (data, size) = original(800, 600)

        guard case .success(let png) = sut.compress(data, quality: .original, size: size, format: .png),
              case .success(let output) = sut.compress(png, targetBytes: png.count / 3, size: size, format: .png) else {
            return XCTFail("압축 실패")
        }
        XCTAssertEqual(Fixture.typeIdentifier(of: output), UTType.png.identifier)
        XCTAssertLessThanOrEqual(output.count, png.count / 3)
    }

    func testInvalidInputsFail() {
        XCTAssertThrowsError(try sut.compress(Data([1, 2, 3]), targetBytes: 1000, size: ImageSize(width: 10, height: 10), format: .jpeg).get())
        let (data, size) = original(100, 100)
        XCTAssertThrowsError(try sut.compress(data, targetBytes: 0, size: size, format: .jpeg).get(), "0 이하 목표는 거부한다")
    }

    func testUseCaseAppliesTargetAndReportsActualSize() {
        let useCase = DefaultImageCompressUseCase(
            imageProcessingRepository: sut,
            settingsRepository: StubSettingsRepository()
        )
        let image = Fixture.compressedImage(width: 1600, height: 1200)

        guard case .success(let output) = useCase.process(image, qualityLevel: 0, sizeLevel: 0, targetBytes: 6_000) else {
            return XCTFail("처리 실패")
        }
        XCTAssertLessThanOrEqual(output.compressedDataSize, 6_000)
        XCTAssertLessThan(output.size.width, 1600, "줄어든 해상도가 결과 크기에 반영돼야 한다")
    }

    func testHEICOutputIsHEICWhenSupported() throws {
        try XCTSkipUnless(ImageFormat.supportedOutputFormats.contains(.heic), "이 환경은 HEIC 인코딩 미지원")
        let (data, size) = original(400, 300)

        guard case .success(let output) = sut.compress(data, quality: .normal, size: size, format: .heic) else {
            return XCTFail("HEIC 압축 실패")
        }
        XCTAssertEqual(Fixture.typeIdentifier(of: output), UTType.heic.identifier)
    }
}

// MARK: - 메타데이터 내보내기

final class MetadataExportTests: XCTestCase {

    private let processing = DefaultImageProcessingRepository()

    private func makeUseCase(removesMetadata: Bool) -> ImageSaveUseCase {
        let settings = StubSettingsRepository()
        settings.removesMetadata = removesMetadata
        return DefaultImageSaveUseCase(
            imageRepository: StubImageRepository(),
            imageProcessingRepository: processing,
            settingsRepository: settings
        )
    }

    private func compressedSample() -> CompressedImage {
        var image = Fixture.compressedImage(width: 600, height: 400)
        if case .success(let data) = processing.compress(
            image.originalData, quality: .normal,
            size: ImageSize(width: 300, height: 200), format: .jpeg
        ) {
            image.compressedData = data
        }
        return image
    }

    func testApplyMetadataBringsGpsBack() {
        let image = compressedSample()
        XCTAssertNil(Fixture.properties(of: image.compressedData)[kCGImagePropertyGPSDictionary], "전제: 압축 결과엔 GPS가 없다")

        guard let restored = processing.applyMetadata(from: image.originalData, to: image.compressedData) else {
            return XCTFail("메타데이터 적용 실패")
        }
        let properties = Fixture.properties(of: restored)
        XCTAssertNotNil(properties[kCGImagePropertyGPSDictionary], "원본 GPS가 복원돼야 한다")
        XCTAssertEqual(properties[kCGImagePropertyPixelWidth] as? Int, 300, "픽셀 크기는 처리 결과 그대로여야 한다")
    }

    func testApplyMetadataDoesNotDoubleRotate() {
        let image = compressedSample()
        guard let restored = processing.applyMetadata(from: image.originalData, to: image.compressedData) else {
            return XCTFail("메타데이터 적용 실패")
        }
        let orientation = Fixture.properties(of: restored)[kCGImagePropertyOrientation] as? Int ?? 1
        XCTAssertEqual(orientation, 1)
    }

    func testExportStripsGpsWhenSettingIsOn() {
        let image = Fixture.compressedImage()   // 원본 그대로(패스스루) + GPS 포함
        let data = makeUseCase(removesMetadata: true).exportData(for: image)
        XCTAssertNil(Fixture.properties(of: data)[kCGImagePropertyGPSDictionary])
    }

    func testExportKeepsGpsWhenSettingIsOff() {
        let image = compressedSample()
        let data = makeUseCase(removesMetadata: false).exportData(for: image)
        XCTAssertNotNil(Fixture.properties(of: data)[kCGImagePropertyGPSDictionary])
    }

    func testExportOfUntouchedOriginalIsUnchangedWhenKeeping() {
        let image = Fixture.compressedImage()
        let data = makeUseCase(removesMetadata: false).exportData(for: image)
        XCTAssertEqual(data, image.originalData)
    }
}

// MARK: - 프리셋 / 옵션

final class CompressionOptionsTests: XCTestCase {

    func testTargetOptionsMapping() {
        XCTAssertNil(CompressionTarget.bytes(forLevel: 0))
        XCTAssertEqual(CompressionTarget.bytes(forLevel: 2), 1_000_000)
        XCTAssertNil(CompressionTarget.bytes(forLevel: 99), "범위 밖은 목표 없음으로 취급")
        XCTAssertEqual(CompressionTarget.shortTitle(forLevel: 1), "500 KB")
        XCTAssertEqual(CompressionTarget.shortTitle(forLevel: 4), "5 MB")
    }

    func testEveryPresetIsMatchedByItsOwnValues() {
        for preset in CompressionPreset.allCases {
            XCTAssertEqual(
                CompressionPreset.matching(quality: preset.qualityLevel, size: preset.sizeLevel, target: preset.targetLevel),
                preset
            )
        }
        XCTAssertNil(CompressionPreset.matching(quality: 2, size: 1, target: 3))
    }

    func testPresetLevelsStayInsideValidRanges() {
        for preset in CompressionPreset.allCases {
            XCTAssertTrue((0...3).contains(preset.qualityLevel))
            XCTAssertTrue((0...3).contains(preset.sizeLevel))
            XCTAssertTrue(CompressionTarget.options.indices.contains(preset.targetLevel))
        }
    }

    func testSettingsDefaultsToStrippingMetadata() {
        let defaults = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        let repository = DefaultSettingsRepository(userDefaults: defaults)
        XCTAssertTrue(repository.removesMetadata, "기본값은 개인정보 보호를 위해 제거")
        repository.removesMetadata = false
        XCTAssertFalse(repository.removesMetadata)
    }

    func testStoredUnsupportedFormatFallsBackToJpeg() {
        XCTAssertEqual(ImageFormat.from(storedValue: "bogus"), .jpeg)
        XCTAssertEqual(ImageFormat.from(storedValue: nil), .jpeg)
        XCTAssertEqual(ImageFormat.from(storedValue: "png"), .png)
    }

    func testConversionTargetsExcludeHEIC() {
        XCTAssertEqual(Array(ImageFormat.conversionTargets.prefix(2)), [.jpeg, .png])
    }
}
