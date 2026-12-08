//
//  HEICConversionViewController.swift
//  ImageCompress
//
//  Created by Clean Architecture
//

import UIKit

/// HEIC → JPEG/PNG 일괄 변환 화면
final class HEICConversionViewController: UIViewController {

    // MARK: - Properties
    var viewModel: HEICConversionViewModel!
    var adService: AdService?

    private var effectiveAdService: AdService {
        adService ?? AdmobService.shared
    }

    /// 세그먼트 인덱스 ↔ 품질 매핑
    private let qualityOptions: [ImageQuality] = [.high, .normal, .low]

    // MARK: - Header

    private lazy var titleLabel: UILabel = {
        let label = Theme.label(.largeTitle, weight: .bold)
        label.text = NSLocalizedString("heic_convert", comment: "")
        label.accessibilityTraits = .header
        return label
    }()

    private lazy var addButton: UIButton = {
        let button = Theme.secondaryButton(symbol: "plus")
        button.accessibilityLabel = NSLocalizedString("add_photos", comment: "")
        button.addTarget(self, action: #selector(selectImagesTapped), for: .touchUpInside)
        button.isHidden = true
        return button
    }()

    private lazy var headerRow: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [titleLabel, UIView(), addButton])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 12
        return stack
    }()

    // MARK: - Empty state

    private lazy var emptyCard: DashedCardView = {
        let card = DashedCardView()

        let iconBackground = UIView()
        iconBackground.backgroundColor = Theme.brand
        iconBackground.layer.cornerRadius = 44
        iconBackground.translatesAutoresizingMaskIntoConstraints = false

        let icon = UIImageView(image: UIImage(
            systemName: "arrow.triangle.2.circlepath",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 34, weight: .semibold)
        ))
        icon.tintColor = Theme.onBrand
        icon.contentMode = .scaleAspectFit
        icon.translatesAutoresizingMaskIntoConstraints = false
        iconBackground.addSubview(icon)

        NSLayoutConstraint.activate([
            iconBackground.widthAnchor.constraint(equalToConstant: 88),
            iconBackground.heightAnchor.constraint(equalToConstant: 88),
            icon.centerXAnchor.constraint(equalTo: iconBackground.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: iconBackground.centerYAnchor)
        ])

        let title = Theme.label(.title3, weight: .bold, lines: 0, alignment: .center)
        title.text = NSLocalizedString("heic_empty_title", comment: "")

        let body = Theme.label(.subheadline, color: .secondaryLabel, lines: 0, alignment: .center)
        body.text = NSLocalizedString("heic_conversion_desc", comment: "")

        let button = Theme.primaryButton(
            title: NSLocalizedString("select_images", comment: ""),
            symbol: "photo.badge.plus"
        )
        button.addTarget(self, action: #selector(selectImagesTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [iconBackground, title, body, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.setCustomSpacing(22, after: body)

        card.embed(stack, insets: UIEdgeInsets(top: 36, left: 24, bottom: 32, right: 24))
        card.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(selectImagesTapped)))
        return card
    }()

    // MARK: - Selection

    private let selectedCountLabel = Theme.label(.footnote, weight: .medium, color: .secondaryLabel, lines: 0)

    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 80, height: 80)
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 4, left: 2, bottom: 4, right: 2)

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.register(ImageThumbnailCell.self, forCellWithReuseIdentifier: ImageThumbnailCell.reuseIdentifier)
        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.heightAnchor.constraint(equalToConstant: 92).isActive = true
        return collectionView
    }()

    private lazy var selectionCard: CardView = {
        let card = CardView()
        let stack = UIStackView(arrangedSubviews: [selectedCountLabel, collectionView])
        stack.axis = .vertical
        stack.spacing = 12
        card.embed(stack, insets: UIEdgeInsets(top: 16, left: 16, bottom: 12, right: 16))
        card.isHidden = true
        return card
    }()

    // MARK: - Settings

    private lazy var formatSegment: UISegmentedControl = {
        let segment = UISegmentedControl(items: ImageFormat.conversionTargets.map { $0.rawValue.uppercased() })
        segment.selectedSegmentIndex = 0
        Self.style(segment)
        segment.addTarget(self, action: #selector(formatChanged), for: .valueChanged)
        return segment
    }()

    private lazy var qualitySegment: UISegmentedControl = {
        let segment = UISegmentedControl(items: [
            NSLocalizedString("high", comment: ""),
            NSLocalizedString("normal", comment: ""),
            NSLocalizedString("low", comment: "")
        ])
        segment.selectedSegmentIndex = 0
        Self.style(segment)
        segment.addTarget(self, action: #selector(qualityChanged), for: .valueChanged)
        return segment
    }()

    private lazy var settingsCard: CardView = {
        let card = CardView()

        let formatLabel = Theme.label(.subheadline, weight: .semibold)
        formatLabel.text = NSLocalizedString("output_format", comment: "")

        let qualityLabel = Theme.label(.subheadline, weight: .semibold)
        qualityLabel.text = NSLocalizedString("image_quality", comment: "")

        let stack = UIStackView(arrangedSubviews: [formatLabel, formatSegment, qualityLabel, qualitySegment])
        stack.axis = .vertical
        stack.spacing = 10
        stack.setCustomSpacing(18, after: formatSegment)

        card.embed(stack, insets: UIEdgeInsets(top: 18, left: 18, bottom: 18, right: 18))
        card.isHidden = true
        return card
    }()

    // MARK: - Progress / Result

    private lazy var progressView: UIProgressView = {
        let progressView = UIProgressView(progressViewStyle: .default)
        progressView.progressTintColor = Theme.brand
        progressView.trackTintColor = .tertiarySystemFill
        return progressView
    }()

    private let progressLabel = Theme.label(.footnote, color: .secondaryLabel, alignment: .center)

    private lazy var progressCard: CardView = {
        let card = CardView()
        let stack = UIStackView(arrangedSubviews: [progressView, progressLabel])
        stack.axis = .vertical
        stack.spacing = 10
        card.embed(stack, insets: UIEdgeInsets(top: 18, left: 18, bottom: 16, right: 18))
        card.isHidden = true
        return card
    }()

    private lazy var resultLabel: UILabel = {
        let label = Theme.label(.subheadline, weight: .medium, color: Theme.positive, lines: 0, alignment: .center)
        return label
    }()

    private lazy var resultCard: CardView = {
        let card = CardView()
        card.backgroundColor = Theme.positiveSoft
        card.embed(resultLabel, insets: UIEdgeInsets(top: 14, left: 16, bottom: 14, right: 16))
        card.isHidden = true
        return card
    }()

    // MARK: - Actions bar

    private lazy var convertButton: UIButton = {
        let button = Theme.primaryButton(
            title: NSLocalizedString("convert", comment: ""),
            symbol: "arrow.triangle.2.circlepath"
        )
        button.addTarget(self, action: #selector(convertTapped), for: .touchUpInside)
        return button
    }()

    private lazy var saveButton: UIButton = {
        let button = Theme.primaryButton(
            title: NSLocalizedString("save_all", comment: ""),
            symbol: "arrow.down.to.line"
        )
        button.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        button.isHidden = true
        return button
    }()

    private lazy var actionBar: UIView = {
        let bar = UIView()
        bar.backgroundColor = Theme.background

        let stack = UIStackView(arrangedSubviews: [convertButton, saveButton])
        stack.axis = .horizontal
        stack.spacing = 12
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: bar.topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: bar.leadingAnchor, constant: Theme.margin),
            stack.trailingAnchor.constraint(equalTo: bar.trailingAnchor, constant: -Theme.margin),
            stack.bottomAnchor.constraint(equalTo: bar.bottomAnchor, constant: -10),
            stack.heightAnchor.constraint(greaterThanOrEqualToConstant: Theme.controlHeight)
        ])
        bar.isHidden = true
        return bar
    }()

    private lazy var adView: UIView = {
        let view = UIView()
        view.heightAnchor.constraint(equalToConstant: 56).isActive = true
        return view
    }()

    private lazy var bottomStack: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [actionBar, adView])
        stack.axis = .vertical
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    private lazy var scrollView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        return scrollView
    }()

    private lazy var contentStackView: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [
            headerRow, emptyCard, selectionCard, settingsCard, progressCard, resultCard
        ])
        stack.axis = .vertical
        stack.spacing = 16
        stack.setCustomSpacing(20, after: headerRow)
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        navigationController?.navigationBar.isHidden = true

        setupLayout()
        bind()
        viewModel.viewDidLoad()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        effectiveAdService.configureBanner(in: adView, from: self, type: .mainBanner)
    }

    // MARK: - Setup

    private func setupLayout() {
        view.addSubview(scrollView)
        view.addSubview(bottomStack)
        scrollView.addSubview(contentStackView)

        NSLayoutConstraint.activate([
            bottomStack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomStack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomStack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomStack.topAnchor),

            contentStackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: Theme.margin),
            contentStackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -Theme.margin),
            contentStackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStackView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -Theme.margin * 2)
        ])
    }

    private static func style(_ segment: UISegmentedControl) {
        segment.selectedSegmentTintColor = Theme.brand
        segment.setTitleTextAttributes([.foregroundColor: Theme.onBrand], for: .selected)
        segment.setTitleTextAttributes([.foregroundColor: UIColor.label], for: .normal)
        segment.heightAnchor.constraint(greaterThanOrEqualToConstant: 38).isActive = true
    }

    private func bind() {
        viewModel.selectedImages.observe(on: self) { [weak self] images in
            self?.render(selectedImages: images)
        }

        viewModel.conversionResults.observe(on: self) { [weak self] results in
            self?.render(results: results)
        }

        viewModel.conversionProgress.observe(on: self) { [weak self] progress in
            self?.render(progress: progress)
        }

        viewModel.isConverting.observe(on: self) { [weak self] isConverting in
            self?.render(isConverting: isConverting)
        }

        viewModel.isSaving.observe(on: self) { [weak self] isSaving in
            self?.saveButton.isEnabled = !isSaving
            self?.saveButton.configuration?.showsActivityIndicator = isSaving
        }

        // 1회성 이벤트는 클로저로 받는다. (Observable이면 화면 재진입 시 지난 알럿이 다시 뜬다)
        viewModel.onError = { [weak self] message in
            Haptics.warning()
            self?.showAlert(title: NSLocalizedString("error", comment: ""), message: message)
        }

        viewModel.onSaveCompleted = { [weak self] result in
            guard let self else { return }
            let message = result.isCompleteSuccess
                ? String(format: NSLocalizedString("images_saved_format", comment: ""), result.savedCount)
                : String(format: NSLocalizedString("images_saved_partial_format", comment: ""), result.savedCount, result.total)
            result.isCompleteSuccess ? Haptics.success() : Haptics.warning()
            self.showAlert(title: NSLocalizedString("save_complete", comment: ""), message: message)
        }
    }

    // MARK: - Actions

    @objc private func selectImagesTapped() {
        viewModel.selectImages(self)
    }

    @objc private func formatChanged() {
        let formats = ImageFormat.conversionTargets
        guard formats.indices.contains(formatSegment.selectedSegmentIndex) else { return }
        viewModel.setOutputFormat(formats[formatSegment.selectedSegmentIndex])
    }

    @objc private func qualityChanged() {
        guard qualityOptions.indices.contains(qualitySegment.selectedSegmentIndex) else { return }
        viewModel.setQuality(qualityOptions[qualitySegment.selectedSegmentIndex])
    }

    @objc private func convertTapped() {
        viewModel.convertAll()
    }

    @objc private func saveTapped() {
        viewModel.saveAll()
    }

    // MARK: - Rendering

    private func animate(_ changes: @escaping () -> Void) {
        guard view.window != nil else {
            changes()
            return
        }
        UIView.animate(withDuration: 0.25) {
            changes()
            self.view.layoutIfNeeded()
        }
    }

    private func render(selectedImages images: [PickedImage]) {
        let hasImages = !images.isEmpty

        animate {
            self.emptyCard.isHidden = hasImages
            self.selectionCard.isHidden = !hasImages
            self.settingsCard.isHidden = !hasImages
            self.addButton.isHidden = !hasImages
            self.actionBar.isHidden = !hasImages
        }

        if hasImages {
            let heicCount = images.filter(\.isHEIC).count
            let totalSize = SizeFormatter.string(images.reduce(0) { $0 + $1.byteCount })
            selectedCountLabel.text = String(
                format: NSLocalizedString("heic_selection_summary_format", comment: ""),
                images.count, heicCount, totalSize
            )
        } else {
            selectedCountLabel.text = nil
        }

        collectionView.reloadData()
        updateConvertButtonState()
    }

    private func render(results: [ConversionResult]) {
        let hasResults = !results.isEmpty

        animate {
            self.saveButton.isHidden = !hasResults
            self.resultCard.isHidden = !hasResults
        }

        // 변환이 끝나면 다음에 누를 버튼은 "저장"이다. 변환 버튼은 보조 스타일로 낮춘다.
        convertButton.configuration?.baseBackgroundColor = hasResults ? Theme.brandSoft : Theme.brand
        convertButton.configuration?.baseForegroundColor = hasResults ? Theme.brand : Theme.onBrand

        guard hasResults else {
            resultLabel.text = nil
            return
        }

        let originalSize = viewModel.totalOriginalSize
        let convertedSize = viewModel.totalConvertedSize

        // 0으로 나누면 NaN이 그대로 화면에 노출된다.
        let savedPercentage: Double = originalSize > 0
            ? Double(originalSize - convertedSize) / Double(originalSize) * 100
            : 0

        resultLabel.text = String(
            format: NSLocalizedString("conversion_result_format", comment: ""),
            results.count,
            SizeFormatter.string(originalSize),
            SizeFormatter.string(convertedSize),
            savedPercentage
        )
        Haptics.success()
    }

    private func render(progress: ConversionProgress?) {
        animate { self.progressCard.isHidden = progress == nil }

        guard let progress else { return }
        progressView.setProgress(Float(progress.fraction), animated: true)
        progressLabel.text = "\(progress.current)/\(progress.total) · \(progress.currentFileName)"
    }

    private func render(isConverting: Bool) {
        addButton.isEnabled = !isConverting
        formatSegment.isEnabled = !isConverting
        qualitySegment.isEnabled = !isConverting
        updateConvertButtonState(isConverting: isConverting)
    }

    private func updateConvertButtonState(isConverting: Bool? = nil) {
        let converting = isConverting ?? viewModel.isConverting.value
        convertButton.isEnabled = !viewModel.selectedImages.value.isEmpty && !converting
        convertButton.configuration?.showsActivityIndicator = converting
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: NSLocalizedString("ok", comment: ""), style: .default))
        present(alert, animated: true)
    }
}

// MARK: - UICollectionViewDataSource / Delegate

extension HEICConversionViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        viewModel.selectedImages.value.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: ImageThumbnailCell.reuseIdentifier,
            for: indexPath
        ) as? ImageThumbnailCell else {
            return UICollectionViewCell()
        }

        let images = viewModel.selectedImages.value
        guard images.indices.contains(indexPath.item) else { return cell }

        cell.configure(with: images[indexPath.item], index: indexPath.item)
        cell.onDelete = { [weak self, weak collectionView] in
            // 셀은 재사용되므로 캡처한 indexPath 대신 현재 위치를 다시 확인한다.
            guard let self, let collectionView,
                  let current = collectionView.indexPath(for: cell) else { return }
            self.viewModel.removeImage(at: current.item)
        }

        return cell
    }
}

// MARK: - ImageThumbnailCell

final class ImageThumbnailCell: UICollectionViewCell {

    static let reuseIdentifier = "ImageThumbnailCell"

    var onDelete: (() -> Void)?

    private var currentKey: String?

    private lazy var imageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 12
        imageView.layer.cornerCurve = .continuous
        imageView.backgroundColor = .secondarySystemFill
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()

    private lazy var heicBadge: UILabel = {
        let label = UILabel()
        label.text = "HEIC"
        label.font = .systemFont(ofSize: 8, weight: .bold)
        label.textColor = .white
        label.backgroundColor = Theme.brand
        label.textColor = Theme.onBrand
        label.textAlignment = .center
        label.layer.cornerRadius = 4
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private lazy var deleteButton: UIButton = {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        button.tintColor = .white
        button.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        button.layer.cornerRadius = 10
        button.clipsToBounds = true
        button.translatesAutoresizingMaskIntoConstraints = false
        button.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)
        return button
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        contentView.addSubview(imageView)
        contentView.addSubview(heicBadge)
        contentView.addSubview(deleteButton)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            heicBadge.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4),
            heicBadge.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),
            heicBadge.widthAnchor.constraint(equalToConstant: 30),
            heicBadge.heightAnchor.constraint(equalToConstant: 14),

            deleteButton.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            deleteButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            deleteButton.widthAnchor.constraint(equalToConstant: 20),
            deleteButton.heightAnchor.constraint(equalToConstant: 20)
        ])
    }

    func configure(with image: PickedImage, index: Int) {
        heicBadge.isHidden = !image.isHEIC

        // 80pt 셀에 원본을 통째로 디코딩하지 않는다.
        let key = "heic-\(index)-\(image.name)-\(image.byteCount)"
        currentKey = key

        if let cached = ThumbnailLoader.shared.cachedThumbnail(key: key) {
            imageView.image = cached
            return
        }

        imageView.image = nil
        ThumbnailLoader.shared.thumbnail(for: image.data, key: key, pointSize: 80) { [weak self] thumbnail in
            guard let self, self.currentKey == key else { return }
            self.imageView.image = thumbnail
        }
    }

    @objc private func deleteTapped() {
        onDelete?()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentKey = nil
        imageView.image = nil
        onDelete = nil
    }
}
