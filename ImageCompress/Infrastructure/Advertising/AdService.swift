//
//  AdService.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import UIKit

/// 광고 타입
enum AdType {
    case mainBanner
    case settingBanner
    case rewardedInterstitial

    var unitId: String {
        #if DEBUG
        switch self {
        case .mainBanner, .settingBanner:
            return "ca-app-pub-3940256099942544/2934735716"
        case .rewardedInterstitial:
            return "ca-app-pub-3940256099942544/6978759866"
        }
        #else
        switch self {
        case .mainBanner:
            return "ca-app-pub-2707874353926722/8134156830"
        case .settingBanner:
            return "ca-app-pub-2707874353926722/5450247191"
        case .rewardedInterstitial:
            return "ca-app-pub-2707874353926722/2498686773"
        }
        #endif
    }
}

/// 광고 서비스 프로토콜
/// Infrastructure Layer - 광고 SDK 추상화
protocol AdService {
    /// 배너 광고 설정. 같은 뷰에 여러 번 호출해도 배너는 하나만 유지된다.
    func configureBanner(in view: UIView, from viewController: UIViewController, type: AdType)

    /// 리워드 광고 미리 로드
    func loadRewardedAd(type: AdType)

    /// 리워드 광고를 띄운다.
    ///
    /// completion은 **광고가 완전히 닫힌 뒤**(또는 광고를 띄울 수 없을 때 즉시)
    /// 메인 스레드에서 **정확히 한 번** 호출된다.
    /// 따라서 호출부는 completion 안에서 안심하고 알럿을 띄우거나 화면을 전환할 수 있다.
    /// - Parameter earnedReward: 사용자가 리워드를 획득했는지 여부
    func showRewardedAd(from viewController: UIViewController, completion: @escaping (_ earnedReward: Bool) -> Void)

    /// ATT 권한 요청
    func requestTrackingAuthorization()
}
