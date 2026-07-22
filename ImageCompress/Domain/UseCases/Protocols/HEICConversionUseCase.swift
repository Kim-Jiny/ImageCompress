//
//  HEICConversionUseCase.swift
//  ImageCompress
//
//  Created by Clean Architecture
//

import Foundation

/// 변환 결과 한 건
struct ConversionResult {
    let originalName: String
    let convertedData: Data
    let originalSize: Int
    let convertedSize: Int
    let format: ImageFormat

    var compressionRatio: Double {
        guard originalSize > 0 else { return 0 }
        return Double(convertedSize) / Double(originalSize)
    }

    var savedPercentage: Double {
        guard originalSize > 0 else { return 0 }
        return (1 - compressionRatio) * 100
    }

    /// 저장될 파일명 (원본 확장자를 출력 포맷 확장자로 교체)
    var outputFilename: String {
        let base = (originalName as NSString).deletingPathExtension
        let name = base.isEmpty ? "image" : base
        return "\(name).\(format.fileExtension)"
    }
}

/// 일괄 변환 진행 상태
struct ConversionProgress {
    let current: Int
    let total: Int
    let currentFileName: String

    var fraction: Double {
        guard total > 0 else { return 0 }
        return Double(current) / Double(total)
    }
}

/// 일괄 변환 최종 결과. 일부가 실패해도 성공분은 그대로 살린다.
struct BatchConversionResult {
    let results: [ConversionResult]
    let failedNames: [String]

    var hasAnySuccess: Bool { !results.isEmpty }
}

/// HEIC 변환 UseCase 프로토콜
/// Domain Layer - HEIC를 JPEG/PNG로 변환하는 비즈니스 로직
protocol HEICConversionUseCase {
    /// 여러 이미지를 백그라운드에서 순차 변환한다.
    /// progress/completion 모두 메인 스레드에서 호출되며, completion은 정확히 한 번 호출된다.
    func convertBatch(
        images: [(data: Data, name: String)],
        to format: ImageFormat,
        quality: ImageQuality,
        progress: @escaping (ConversionProgress) -> Void,
        completion: @escaping (BatchConversionResult) -> Void
    )

    /// 변환된 이미지들을 순차 저장하고 성공/실패 건수를 돌려준다.
    func saveConvertedImages(
        results: [ConversionResult],
        completion: @escaping (BatchSaveResult) -> Void
    )
}
