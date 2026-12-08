//
//  ImageFormat.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import Foundation
import ImageIO

/// 이미지 포맷을 나타내는 enum
/// Domain Layer - Pure Swift, UIKit 무의존
enum ImageFormat: String, CaseIterable {
    case jpeg = "jpeg"
    case png = "png"
    case heic = "heic"

    /// 파일 확장자
    var fileExtension: String {
        return self.rawValue
    }

    /// MIME 타입
    var mimeType: String {
        switch self {
        case .jpeg: return "image/jpeg"
        case .png: return "image/png"
        case .heic: return "image/heic"
        }
    }

    /// 이 기기에서 인코딩할 수 있는 포맷 (HEIC는 기기/OS에 따라 다르다)
    static var supportedOutputFormats: [ImageFormat] {
        let identifiers = (CGImageDestinationCopyTypeIdentifiers() as? [String]) ?? []
        return allCases.filter { format in
            switch format {
            case .jpeg, .png: return true
            case .heic: return identifiers.contains("public.heic")
            }
        }
    }

    /// 확장자 변환 화면에서 고를 수 있는 목적 포맷 (HEIC는 지원 기기에서만)
    static var conversionTargets: [ImageFormat] { supportedOutputFormats }

    /// UserDefaults 저장용 키 값으로부터 생성
    static func from(storedValue: String?) -> ImageFormat {
        guard let value = storedValue,
              let format = ImageFormat(rawValue: value),
              supportedOutputFormats.contains(format) else { return .jpeg }
        return format
    }
}
