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

    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB]
        formatter.countStyle = .file
        return formatter
    }()

    // MARK: - UI Components

    private lazy var scrollView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        return scrollView
    }()

    private lazy var contentStackView: UIStackView = {
        let stackView = UIStackView()
        stackView.axis = .vertical
        stackView.spacing = 16
        stackView.translatesAutoresizingMaskIntoConstraints = false
        return stackView
    }()

    private lazy var adView: UIView = {
        let view = UIView()
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.text = NSLocalizedString("heic_conversion_title", comment: "")
        label.font = .systemFont(ofSize: 24, weight: .bold)
        label.textColor = .label
        label.numberOfLines = 0
        return label
    }()

    private lazy var descriptionLabel: UILabel = {
        let label = UILabel()
        label.text = NSLocalizedString("heic_conversion_desc", comment: "")
        label.font = .systemFont(ofSize: 14)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        return label
    }()

    private lazy var selectButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle(NSLocalizedString("select_images", comment: ""), for: .normal)
        button.setImage(UIImage(systemName: "photo.on.rectangle.angled"), for: .normal)
        button.backgroundColor = .speedMain0
        button.setTitleColor(.white, for: .normal)
        button.tintColor = .white
        button.layer.cornerRadius = 12
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        button.addTarget(self, action: #selector(selectImagesTapped), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 50).isActive = true
        return button
    }()

    private lazy var selectedCountLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 14)
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()

    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 80, height: 80)
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.register(ImageThumbnailCell.self, forCellWithReuseIdentifier: ImageThumbnailCell.reuseIdentifier)
        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.heightAnchor.constraint(equalToConstant: 90).isActive = true
        return collectionView
    }()

    private lazy var settingsView: UIView = {
        let view = UIView()
        view.backgroundColor = .secondarySystemBackground
        view.layer.cornerRadius = 12
        return view
    }()

    private lazy var formatSegment: UISegmentedControl = {
        let segment = UISegmentedControl(items: ImageFormat.allCases.map { $0.rawValue.uppercased() })
        segment.selectedSegmentIndex = 0
        segment.addTarget(self, action: #selector(formatChanged), for: .valueChanged)
        return segment
    }()

    /// 세그먼트 인덱스 ↔ 품질 매핑
    private let qualityOptions: [ImageQuality] = [.high, .normal, .low]

    private lazy var qualitySegment: UISegmentedControl = {
        let segment = UISegmentedControl(items: [
            NSLocalizedString("high", comment: ""),
            NSLocalizedString("normal", comment: ""),
            NSLocalizedString("low", comment: "")
        ])
        segment.selectedSegmentIndex = 0
        segment.addTarget(self, action: #selector(qualityChanged), for: .valueChanged)
        return segment
    }()

    private lazy var progressView: UIProgressView = {
        let progressView = UIProgressView(progressViewStyle: .default)
        progressView.progressTintColor = .speedMain0
        progressView.isHidden = true
        return progressView
    }()

    private lazy var progressLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 12)
        label.textColor = .secondaryLabel
        label.textAlignment = .center
        label.isHidden = true
        return label
    }()

    private lazy var resultLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 14)
        label.textColor = .speedMain0
        label.textAlignment = .center
        label.numberOfLines = 0
        label.isHidden = true
        return label
    }()

    private lazy var convertButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle(NSLocalizedString("convert", comment: ""), for: .normal)
        button.backgroundColor = .speedMain0
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = 25
        button.titleLabel?.font = .systemFont(ofSize: 18, weight: .bold)
        button.addTarget(self, action: #selector(convertTapped), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 50).isActive = true
        return button
    }()

    private lazy var saveButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle(NSLocalizedString("save_all", comment: ""), for: .normal)
        button.backgroundColor = .systemGreen
        button.setTitleColor(.white, for: .normal)
        button.layer.cornerRadius = 25
        button.titleLabel?.font = .systemFont(ofSize: 18, weight: .bold)
        button.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        button.isHidden = true
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 50).isActive = true
        return button
    }()

    private lazy var buttonStackView: UIStackView = {
        let stackView = UIStackView(arrangedSubviews: [convertButton, saveButton])
        stackView.axis = .horizontal
        stackView.spacing = 12
        stackView.distribution = .fillEqually
        return stackView
    }()

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        setupConstraints()
        bind()
        viewModel.viewDidLoad()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        effectiveAdService.configureBanner(in: adView, from: self, type: .mainBanner)
    }

    // MARK: - Setup

    private func setupUI() {
        view.backgroundColor = .systemBackground

        view.addSubview(scrollView)
        scrollView.addSubview(contentStackView)

        let formatLabel = UILabel()
        formatLabel.text = NSLocalizedString("output_format", comment: "")
        formatLabel.font = .systemFont(ofSize: 14, weight: .medium)

        let qualityLabel = UILabel()
        qualityLabel.text = NSLocalizedString("image_quality", comment: "")
        qualityLabel.font = .systemFont(ofSize: 14, weight: .medium)

        let settingsStack = UIStackView(arrangedSubviews: [
            formatLabel, formatSegment,
            qualityLabel, qualitySegment
        ])
        settingsStack.axis = .vertical
        settingsStack.spacing = 8
        settingsStack.translatesAutoresizingMaskIntoConstraints = false

        settingsView.addSubview(settingsStack)
        NSLayoutConstraint.activate([
            settingsStack.topAnchor.constraint(equalTo: settingsView.topAnchor, constant: 16),
            settingsStack.leadingAnchor.constraint(equalTo: settingsView.leadingAnchor, constant: 16),
            settingsStack.trailingAnchor.constraint(equalTo: settingsView.trailingAnchor, constant: -16),
            settingsStack.bottomAnchor.constraint(equalTo: settingsView.bottomAnchor, constant: -16)
        ])

        contentStackView.addArrangedSubview(adView)
        contentStackView.addArrangedSubview(titleLabel)
        contentStackView.addArrangedSubview(descriptionLabel)
        contentStackView.addArrangedSubview(selectButton)
        contentStackView.addArrangedSubview(selectedCountLabel)
        contentStackView.addArrangedSubview(collectionView)
        contentStackView.addArrangedSubview(settingsView)
        contentStackView.addArrangedSubview(progressView)
        contentStackView.addArrangedSubview(progressLabel)
        contentStackView.addArrangedSubview(resultLabel)
        contentStackView.addArrangedSubview(buttonStackView)

        collectionView.isHidden = true
        settingsView.isHidden = true
        selectedCountLabel.isHidden = true
    }

    private func setupConstraints() {
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            contentStackView.topAnchor.constraint(equalTo: scrollView.topAnchor, constant: 16),
            contentStackView.leadingAnchor.constraint(equalTo: scrollView.leadingAnchor, constant: 20),
            contentStackView.trailingAnchor.constraint(equalTo: scrollView.trailingAnchor, constant: -20),
            contentStackView.bottomAnchor.constraint(equalTo: scrollView.bottomAnchor, constant: -16),
            contentStackView.widthAnchor.constraint(equalTo: scrollView.widthAnchor, constant: -40),

            adView.heightAnchor.constraint(equalToConstant: 55)
        ])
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
            self?.saveButton.alpha = isSaving ? 0.5 : 1.0
        }

        // 1회성 이벤트는 클로저로 받는다. (Observable이면 화면 재진입 시 지난 알럿이 다시 뜬다)
        viewModel.onError = { [weak self] message in
            self?.showAlert(title: NSLocalizedString("error", comment: ""), message: message)
        }

        viewModel.onSaveCompleted = { [weak self] result in
            guard let self else { return }
            let message = result.isCompleteSuccess
                ? String(format: NSLocalizedString("images_saved_format", comment: ""), result.savedCount)
                : String(format: NSLocalizedString("images_saved_partial_format", comment: ""), result.savedCount, result.total)
            self.showAlert(title: NSLocalizedString("save_complete", comment: ""), message: message)
        }
    }

    // MARK: - Actions

    @objc private func selectImagesTapped() {
        viewModel.selectImages(self)
    }

    @objc private func formatChanged() {
        let formats = ImageFormat.allCases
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

    private func render(selectedImages images: [PickedImage]) {
        let hasImages = !images.isEmpty

        collectionView.isHidden = !hasImages
        settingsView.isHidden = !hasImages
        selectedCountLabel.isHidden = !hasImages

        if hasImages {
            let heicCount = images.filter(\.isHEIC).count
            let totalSize = Self.byteFormatter.string(fromByteCount: Int64(images.reduce(0) { $0 + $1.byteCount }))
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
        saveButton.isHidden = !hasResults
        resultLabel.isHidden = !hasResults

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
            Self.byteFormatter.string(fromByteCount: Int64(originalSize)),
            Self.byteFormatter.string(fromByteCount: Int64(convertedSize)),
            savedPercentage
        )
    }

    private func render(progress: ConversionProgress?) {
        let hasProgress = progress != nil
        progressView.isHidden = !hasProgress
        progressLabel.isHidden = !hasProgress

        guard let progress else { return }
        progressView.progress = Float(progress.fraction)
        progressLabel.text = "\(progress.current)/\(progress.total) · \(progress.currentFileName)"
    }

    private func render(isConverting: Bool) {
        selectButton.isEnabled = !isConverting
        formatSegment.isEnabled = !isConverting
        qualitySegment.isEnabled = !isConverting
        updateConvertButtonState(isConverting: isConverting)
    }

    private func updateConvertButtonState(isConverting: Bool? = nil) {
        let converting = isConverting ?? viewModel.isConverting.value
        let enabled = !viewModel.selectedImages.value.isEmpty && !converting
        convertButton.isEnabled = enabled
        convertButton.alpha = enabled ? 1.0 : 0.5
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
        imageView.layer.cornerRadius = 8
        imageView.backgroundColor = .secondarySystemFill
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()

    private lazy var heicBadge: UILabel = {
        let label = UILabel()
        label.text = "HEIC"
        label.font = .systemFont(ofSize: 8, weight: .bold)
        label.textColor = .white
        label.backgroundColor = .systemOrange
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
