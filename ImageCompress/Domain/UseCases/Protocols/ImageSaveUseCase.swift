//
//  ImageSaveUseCase.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import Foundation

/// 여러 장 저장 결과
struct BatchSaveResult {
    let savedCount: Int
    let failedCount: Int

    var total: Int { savedCount + failedCount }
    var isCompleteSuccess: Bool { savedCount > 0 && failedCount == 0 }
}

/// 이미지 저장 UseCase 인터페이스
/// Domain Layer - 비즈니스 로직 정의
protocol ImageSaveUseCase {
    /// 저장/공유로 내보낼 최종 바이트. 설정에 따라 위치·촬영 정보를 제거하거나 원본 메타데이터를 유지한다.
    /// 무거운 작업이므로 메인 스레드 밖에서 호출하는 것이 좋다.
    func exportData(for image: CompressedImage) -> Data

    /// 이미지 한 장을 사진 라이브러리에 저장
    func save(_ image: CompressedImage, completion: @escaping (Result<Void, ImageRepositoryError>) -> Void)

    /// 여러 이미지를 순차 저장하고 성공/실패 건수를 돌려준다.
    /// completion은 메인 스레드에서 정확히 한 번 호출된다.
    func saveAll(_ images: [CompressedImage], completion: @escaping (BatchSaveResult) -> Void)
}
