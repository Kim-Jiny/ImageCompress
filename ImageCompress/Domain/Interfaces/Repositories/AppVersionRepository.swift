//
//  AppVersionRepository.swift
//  ImageCompress
//
//  Created by 김미진 on 11/14/24.
//

import Foundation

protocol AppVersionRepository {
    /// 앱스토어의 최신 버전을 조회한다. 실패하면 nil을 돌려준다.
    func fetchLatestAppStoreVersion(completion: @escaping (String?) -> Void)
    func fetchCurrentAppVersion() -> String?
}

final class DefaultAppVersionRepository: AppVersionRepository {

    private static let appStoreID = "6739937905"

    func fetchLatestAppStoreVersion(completion: @escaping (String?) -> Void) {
        // 스토어별로 노출 버전이 달라 국가를 지정하지 않으면 결과가 비는 경우가 있다.
        let country = Locale.current.regionCode.map { "&country=\($0)" } ?? ""
        guard let url = URL(string: "https://itunes.apple.com/lookup?id=\(Self.appStoreID)\(country)") else {
            completion(nil)
            return
        }

        var request = URLRequest(url: url)
        // 캐시된 옛 응답을 그대로 쓰면 업데이트 안내가 뜨지 않는다.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 10

        URLSession.shared.dataTask(with: request) { data, _, error in
            guard error == nil, let data else {
                completion(nil)
                return
            }

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]],
                  let version = results.first?["version"] as? String else {
                completion(nil)
                return
            }

            completion(version)
        }.resume()
    }

    func fetchCurrentAppVersion() -> String? {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
    }
}
