//
//  DesignSystem.swift
//  ImageCompress
//
//  앱 전체가 공유하는 색상, 폰트, 공통 컴포넌트.
//  모든 색은 라이트/다크 모드에 따라 자동으로 바뀌는 동적 색이다.
//

import UIKit

// MARK: - Theme

enum Theme {

    // MARK: Colors

    /// 브랜드 컬러 (버튼, 강조, 탭 선택)
    static let brand = UIColor.dynamic(light: 0x2F7D74, dark: 0x5CC4B5)
    /// 브랜드 컬러 위에 올라가는 글자/아이콘
    static let onBrand = UIColor.dynamic(light: 0xFFFFFF, dark: 0x06211D)
    /// 브랜드 컬러의 옅은 배경 (칩, 아이콘 원)
    static let brandSoft = UIColor.dynamic(light: 0xE2F1EE, dark: 0x1D3A36)
    /// 화면 배경
    static let background = UIColor.systemGroupedBackground
    /// 카드 배경
    static let card = UIColor.secondarySystemGroupedBackground
    /// 절약/성공 표시
    static let positive = UIColor.dynamic(light: 0x1E8E4E, dark: 0x4CD38A)
    static let positiveSoft = UIColor.dynamic(light: 0xDDF3E6, dark: 0x1B3A29)
    /// 용량이 오히려 늘었을 때
    static let caution = UIColor.dynamic(light: 0xB35A00, dark: 0xFFB257)
    static let cautionSoft = UIColor.dynamic(light: 0xFFEBD3, dark: 0x40301A)

    // MARK: Metrics

    static let margin: CGFloat = 20
    static let cardRadius: CGFloat = 20
    static let controlHeight: CGFloat = 54

    // MARK: Fonts

    /// Dynamic Type을 따라가는 폰트
    static func font(_ style: UIFont.TextStyle, weight: UIFont.Weight = .regular) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: style)
        return UIFont.systemFont(ofSize: base.pointSize, weight: weight)
    }

    static func label(
        _ style: UIFont.TextStyle,
        weight: UIFont.Weight = .regular,
        color: UIColor = .label,
        lines: Int = 1,
        alignment: NSTextAlignment = .natural
    ) -> UILabel {
        let label = UILabel()
        label.font = font(style, weight: weight)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = lines
        label.textAlignment = alignment
        return label
    }

    // MARK: Buttons

    /// 주요 동작 버튼 (꽉 찬 캡슐)
    static func primaryButton(title: String, symbol: String? = nil) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.image = symbol.flatMap { UIImage(systemName: $0) }
        config.imagePadding = 8
        config.cornerStyle = .capsule
        config.baseBackgroundColor = brand
        config.baseForegroundColor = onBrand
        config.contentInsets = NSDirectionalEdgeInsets(top: 16, leading: 24, bottom: 16, trailing: 24)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = Theme.font(.headline, weight: .semibold)
            return attributes
        }
        return make(config)
    }

    /// 보조 동작 버튼 (옅은 배경 캡슐)
    static func secondaryButton(title: String? = nil, symbol: String? = nil) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.title = title
        config.image = symbol.flatMap { UIImage(systemName: $0) }
        config.imagePadding = 8
        config.cornerStyle = .capsule
        config.baseBackgroundColor = brandSoft
        config.baseForegroundColor = brand
        config.contentInsets = NSDirectionalEdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18)
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = Theme.font(.headline, weight: .semibold)
            return attributes
        }
        return make(config)
    }

    /// 화면 위 오버레이용 둥근 아이콘 버튼
    static func overlayIconButton(symbol: String, accessibilityLabel: String) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.image = UIImage(systemName: symbol)
        config.cornerStyle = .capsule
        config.baseBackgroundColor = UIColor.black.withAlphaComponent(0.45)
        config.baseForegroundColor = .white
        config.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8)
        let button = make(config)
        button.accessibilityLabel = accessibilityLabel
        return button
    }

    private static func make(_ config: UIButton.Configuration) -> UIButton {
        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        return button
    }
}

// MARK: - UIColor

extension UIColor {

    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    static func dynamic(light: UInt32, dark: UInt32) -> UIColor {
        UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        }
    }
}

// MARK: - CardView

/// 둥근 모서리의 카드 컨테이너
class CardView: UIView {

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Theme.card
        layer.cornerRadius = Theme.cardRadius
        layer.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 내용물을 카드 안쪽 여백에 맞춰 넣는다.
    func embed(_ content: UIView, insets: UIEdgeInsets = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)) {
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor, constant: insets.top),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.left),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.right),
            content.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -insets.bottom)
        ])
    }
}

// MARK: - DashedCardView

/// 점선 테두리 카드 (빈 상태에서 "여기에 사진을 추가" 느낌을 준다)
final class DashedCardView: CardView {

    private let borderLayer = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Theme.brandSoft.withAlphaComponent(0.55)
        borderLayer.fillColor = nil
        borderLayer.lineWidth = 1.5
        borderLayer.lineDashPattern = [7, 6]
        layer.addSublayer(borderLayer)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        borderLayer.frame = bounds
        borderLayer.path = UIBezierPath(
            roundedRect: bounds.insetBy(dx: 1, dy: 1),
            cornerRadius: Theme.cardRadius
        ).cgPath
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        borderLayer.strokeColor = Theme.brand.withAlphaComponent(0.6).resolvedColor(with: traitCollection).cgColor
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        borderLayer.strokeColor = Theme.brand.withAlphaComponent(0.6).resolvedColor(with: traitCollection).cgColor
    }
}

// MARK: - Haptics

enum Haptics {
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

// MARK: - Byte formatting

enum SizeFormatter {
    private static let formatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB]
        formatter.countStyle = .file
        return formatter
    }()

    static func string(_ bytes: Int) -> String {
        formatter.string(fromByteCount: Int64(bytes))
    }

    /// 절약 비율(%) 문자열. 줄었으면 "-80%", 늘었으면 "+12%"
    static func savedPercentText(original: Int, result: Int) -> String? {
        guard original > 0, original != result else { return nil }
        let percent = Int(((1 - Double(result) / Double(original)) * 100).rounded())
        guard percent != 0 else { return nil }
        return percent > 0 ? "-\(percent)%" : "+\(abs(percent))%"
    }
}
