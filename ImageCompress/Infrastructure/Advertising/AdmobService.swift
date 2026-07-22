//
//  AdmobService.swift
//  ImageCompress
//
//  Created by Clean Architecture Refactoring
//

import UIKit
import GoogleMobileAds
import AppTrackingTransparency

/// Google AdMob 광고 서비스 구현체
/// Infrastructure Layer - GoogleMobileAds SDK 사용
///
/// 모든 상태 변경은 메인 스레드에서만 일어난다.
final class AdmobService: NSObject, AdService {

    // MARK: - Singleton
    static let shared = AdmobService()

    // MARK: - Properties
    private var rewardedInterstitialAd: GADRewardedInterstitialAd?
    private var isLoadingRewardedAd = false
    private let isFreeApp: Bool

    /// 현재 진행 중인 리워드 광고 세션. completion 중복 호출을 막는 단일 소유권 지점이다.
    private var pendingCompletion: ((Bool) -> Void)?
    private var didEarnReward = false

    private static let bannerViewTag = 77_001

    // MARK: - Init
    init(isFreeApp: Bool = true) {
        self.isFreeApp = isFreeApp
        super.init()
        GADMobileAds.sharedInstance().start(completionHandler: nil)
    }

    // MARK: - AdService

    func requestTrackingAuthorization() {
        // 앱이 active 상태가 아니면 시스템이 요청을 무시한다.
        guard UIApplication.shared.applicationState == .active else { return }
        ATTrackingManager.requestTrackingAuthorization { _ in }
    }

    func configureBanner(in view: UIView, from viewController: UIViewController, type: AdType) {
        guard isFreeApp else {
            view.isHidden = true
            return
        }

        view.isHidden = false

        // 레이아웃 전이라 폭이 0이면 화면 폭으로 대체한다.
        // (0을 넘기면 adaptive 배너 크기가 무효가 되어 광고가 표시되지 않는다.)
        let width = view.bounds.width > 0 ? view.bounds.width : UIScreen.main.bounds.width
        let adaptiveSize = GADCurrentOrientationAnchoredAdaptiveBannerAdSizeWithWidth(width)

        // 이미 배너가 붙어 있으면 크기만 갱신한다. (viewDidLayoutSubviews에서 반복 호출됨)
        if let existing = view.viewWithTag(Self.bannerViewTag) as? GADBannerView {
            if existing.adSize.size.width != adaptiveSize.size.width {
                existing.adSize = adaptiveSize
            }
            return
        }

        let bannerView = GADBannerView(adSize: adaptiveSize)
        bannerView.tag = Self.bannerViewTag
        bannerView.translatesAutoresizingMaskIntoConstraints = false
        bannerView.adUnitID = type.unitId
        bannerView.rootViewController = viewController

        view.addSubview(bannerView)
        NSLayoutConstraint.activate([
            bannerView.topAnchor.constraint(equalTo: view.topAnchor),
            bannerView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bannerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bannerView.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])

        bannerView.load(GADRequest())
    }

    func loadRewardedAd(type: AdType) {
        guard isFreeApp, rewardedInterstitialAd == nil, !isLoadingRewardedAd else { return }

        isLoadingRewardedAd = true

        // @MainActor를 붙여 프로퍼티 변경이 항상 메인 스레드에서 일어나도록 보장한다.
        Task { @MainActor [weak self] in
            defer { self?.isLoadingRewardedAd = false }
            do {
                let ad = try await GADRewardedInterstitialAd.load(
                    withAdUnitID: type.unitId,
                    request: GADRequest()
                )
                self?.rewardedInterstitialAd = ad
            } catch {
                self?.rewardedInterstitialAd = nil
            }
        }
    }

    func showRewardedAd(from viewController: UIViewController, completion: @escaping (Bool) -> Void) {
        // 이전 세션이 아직 안 끝났으면 새로 띄우지 않는다.
        guard pendingCompletion == nil else {
            completion(false)
            return
        }

        guard isFreeApp, let ad = rewardedInterstitialAd else {
            loadRewardedAd(type: .rewardedInterstitial)
            completion(false)
            return
        }

        // 같은 광고 인스턴스를 두 번 present하면 SDK가 실패를 반환한다. 즉시 소유권을 넘긴다.
        rewardedInterstitialAd = nil
        pendingCompletion = completion
        didEarnReward = false

        ad.fullScreenContentDelegate = self
        ad.present(fromRootViewController: viewController) { [weak self] in
            self?.didEarnReward = true
        }
    }

    // MARK: - Private

    /// 리워드 광고 세션을 끝내고 completion을 정확히 한 번 호출한다.
    private func finishRewardedSession() {
        guard let completion = pendingCompletion else { return }
        pendingCompletion = nil

        let earned = didEarnReward
        didEarnReward = false

        // 다음 표시를 위해 미리 로드해 둔다.
        loadRewardedAd(type: .rewardedInterstitial)

        completion(earned)
    }
}

// MARK: - GADFullScreenContentDelegate

extension AdmobService: GADFullScreenContentDelegate {

    func ad(_ ad: GADFullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        // 표시 자체가 실패했으므로 dismiss 콜백은 오지 않는다. 여기서 세션을 마감한다.
        finishRewardedSession()
    }

    func adDidDismissFullScreenContent(_ ad: GADFullScreenPresentingAd) {
        // 광고가 완전히 사라진 뒤라 이 시점부터는 알럿을 띄워도 안전하다.
        finishRewardedSession()
    }
}
