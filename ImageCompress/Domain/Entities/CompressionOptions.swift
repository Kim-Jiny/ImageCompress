//
//  CompressionOptions.swift
//  ImageCompress
//
//  압축 화면의 목표 용량 선택지와 프리셋.
//  Domain Layer - Pure Swift, UIKit 무의존
//

import Foundation

/// 목표 용량 선택지. 0번(끄기)은 목표 없이 품질/크기 설정만 따른다.
enum CompressionTarget {

    /// nil이면 목표 용량 없음
    static let options: [Int?] = [nil, 500_000, 1_000_000, 2_000_000, 5_000_000]

    static func bytes(forLevel level: Int) -> Int? {
        options.indices.contains(level) ? options[level] : nil
    }

    /// 세그먼트에 표시할 짧은 이름. 0번(끄기)은 화면에서 현지화 문자열로 대체한다.
    static func shortTitle(forLevel level: Int) -> String? {
        guard let bytes = bytes(forLevel: level) else { return nil }
        return bytes >= 1_000_000 ? "\(bytes / 1_000_000) MB" : "\(bytes / 1_000) KB"
    }
}

/// 용도별 압축 프리셋. (품질 레벨, 크기 레벨, 목표 용량 레벨)의 묶음이다.
enum CompressionPreset: CaseIterable {
    case original
    case email
    case social
    case smallest

    var qualityLevel: Int {
        switch self {
        case .original: return 0
        case .email: return 0
        case .social: return 1
        case .smallest: return 3
        }
    }

    var sizeLevel: Int {
        switch self {
        case .original: return 0
        case .email: return 0
        case .social: return 1
        case .smallest: return 3
        }
    }

    /// CompressionTarget.options의 인덱스
    var targetLevel: Int {
        switch self {
        case .email: return 2   // 1 MB 이하
        default: return 0
        }
    }

    static func matching(quality: Int, size: Int, target: Int) -> CompressionPreset? {
        allCases.first { $0.qualityLevel == quality && $0.sizeLevel == size && $0.targetLevel == target }
    }
}
