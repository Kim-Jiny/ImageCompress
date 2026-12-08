//
//  CompressTabViewController.swift
//  ImageCompress
//
//  Created by 김미진 on 10/8/24.
//  Refactored for Clean Architecture
//

import UIKit

final class CompressTabViewController: UIViewController, StoryboardInstantiable {

    // MARK: - Dependencies
    var viewModel: MainViewModel?
    var adService: AdService?

    private var effectiveAdService: AdService {
        adService ?? AdmobService.shared
    }

    // MARK: - Storyboard Outlets
    @IBOutlet weak var mainStackView: UIStackView!
    @IBOutlet weak var adView: UIView!
    @IBOutlet weak var emptyView: UIView!
    @IBOutlet weak var emptyTitle: UILabel!
    @IBOutlet weak var emptyBody: UILabel!

    @IBOutlet weak var infoView: UIStackView!

    @IBOutlet weak var settingView: UIView!
    @IBOutlet weak var qualityTitle: UILabel!
    @IBOutlet weak var qualityBody: UILabel!
    @IBOutlet weak var sizeTitle: UILabel!
    @IBOutlet weak var sizeBody: UILabel!

    @IBOutlet weak var selectedImgView: UIImageView!
    @IBOutlet weak var imgNameLB: UILabel!
    @IBOutlet weak var imgTimeLB: UILabel!
    @IBOutlet weak var imgSizeLB: UILabel!
    @IBOutlet weak var changePhotoBtn: UIButton!
    @IBOutlet weak var saveView: UIStackView!
    @IBOutlet weak var shareBtn: UIButton!
    @IBOutlet weak var saveBtn: UIButton!
    @IBOutlet weak var qualityLevel: UISegmentedControl!
    @IBOutlet weak var sizeLevel: UISegmentedControl!

    // MARK: - Programmatic UI
    private lazy var thumbnailCollectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 60, height: 60)
        layout.minimumInteritemSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.register(ThumbnailCell.self, forCellWithReuseIdentifier: ThumbnailCell.reuseIdentifier)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.isHidden = true
        return collectionView
    }()

    private lazy var imageCountLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        label.textAlignment = .center
        label.layer.cornerRadius = 12
        label.clipsToBounds = true
        label.translatesAutoresizingMaskIntoConstraints = false
        label.isHidden = true
        return label
    }()

    private lazy var prevButton = makeNavigationButton(systemName: "chevron.left.circle.fill", action: #selector(prevImageTapped))
    private lazy var nextButton = makeNavigationButton(systemName: "chevron.right.circle.fill", action: #selector(nextImageTapped))

    private lazy var processingIndicator: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .large)
        indicator.color = .white
        indicator.backgroundColor = UIColor.black.withAlphaComponent(0.35)
        indicator.hidesWhenStopped = true
        indicator.translatesAutoresizingMaskIntoConstraints = false
        return indicator
    }()

    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useBytes, .useKB, .useMB]
        formatter.countStyle = .file
        return formatter
    }()

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        setupStaticText()
        setupMultiImageUI()

        if let viewModel {
            bind(to: viewModel)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        changePhotoBtn.layer.cornerRadius = changePhotoBtn.bounds.height / 2

        // 배너 크기는 실제 레이아웃이 끝난 뒤에야 정확하다.
        // configureBanner는 멱등이라 반복 호출해도 배너가 중복 생성되지 않는다.
        effectiveAdService.configureBanner(in: adView, from: self, type: .mainBanner)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        effectiveAdService.loadRewardedAd(type: .rewardedInterstitial)
    }

    // MARK: - Setup

    private func setupStaticText() {
        infoView.isHidden = true
        settingView.isHidden = true
        emptyView.layer.cornerRadius = 35
        shareBtn.layer.cornerRadius = 35
        saveBtn.layer.cornerRadius = 35
        navigationController?.navigationBar.isHidden = true

        emptyTitle.text = NSLocalizedString("add_photo_title", comment: "")
        emptyBody.text = NSLocalizedString("add_photo_body", comment: "")
        qualityTitle.text = NSLocalizedString("image_weight", comment: "")
        qualityBody.text = NSLocalizedString("image_weight_body", comment: "")
        sizeTitle.text = NSLocalizedString("image_size", comment: "")
        sizeBody.text = NSLocalizedString("image_size_body", comment: "")

        qualityLevel.setTitle(NSLocalizedString("original", comment: ""), forSegmentAt: 0)
        qualityLevel.setTitle(NSLocalizedString("normal", comment: ""), forSegmentAt: 1)
        qualityLevel.setTitle(NSLocalizedString("low", comment: ""), forSegmentAt: 2)
        qualityLevel.setTitle(NSLocalizedString("minimum", comment: ""), forSegmentAt: 3)

        sizeLevel.setTitle(NSLocalizedString("original", comment: ""), forSegmentAt: 0)
    }

    private func setupMultiImageUI() {
        thumbnailCollectionView.delegate = self
        thumbnailCollectionView.dataSource = self

        guard let container = selectedImgView.superview else { return }

        container.addSubview(thumbnailCollectionView)
        container.addSubview(imageCountLabel)
        container.addSubview(prevButton)
        container.addSubview(nextButton)
        container.addSubview(processingIndicator)

        NSLayoutConstraint.activate([
            thumbnailCollectionView.leadingAnchor.constraint(equalTo: selectedImgView.leadingAnchor),
            thumbnailCollectionView.trailingAnchor.constraint(equalTo: selectedImgView.trailingAnchor),
            thumbnailCollectionView.bottomAnchor.constraint(equalTo: selectedImgView.bottomAnchor, constant: -8),
            thumbnailCollectionView.heightAnchor.constraint(equalToConstant: 70),

            imageCountLabel.topAnchor.constraint(equalTo: selectedImgView.topAnchor, constant: 8),
            imageCountLabel.trailingAnchor.constraint(equalTo: selectedImgView.trailingAnchor, constant: -8),
            imageCountLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 50),
            imageCountLabel.heightAnchor.constraint(equalToConstant: 24),

            prevButton.leadingAnchor.constraint(equalTo: selectedImgView.leadingAnchor, constant: 8),
            prevButton.centerYAnchor.constraint(equalTo: selectedImgView.centerYAnchor),
            prevButton.widthAnchor.constraint(equalToConstant: 44),
            prevButton.heightAnchor.constraint(equalToConstant: 44),

            nextButton.trailingAnchor.constraint(equalTo: selectedImgView.trailingAnchor, constant: -8),
            nextButton.centerYAnchor.constraint(equalTo: selectedImgView.centerYAnchor),
            nextButton.widthAnchor.constraint(equalToConstant: 44),
            nextButton.heightAnchor.constraint(equalToConstant: 44),

            processingIndicator.centerXAnchor.constraint(equalTo: selectedImgView.centerXAnchor),
            processingIndicator.centerYAnchor.constraint(equalTo: selectedImgView.centerYAnchor),
            processingIndicator.widthAnchor.constraint(equalToConstant: 64),
            processingIndicator.heightAnchor.constraint(equalToConstant: 64)
        ])

        processingIndicator.layer.cornerRadius = 12
        processingIndicator.clipsToBounds = true
    }

    private func makeNavigationButton(systemName: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setImage(UIImage(systemName: systemName), for: .normal)
        button.tintColor = .white
        button.translatesAutoresizingMaskIntoConstraints = false
        button.isHidden = true
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    // MARK: - Binding

    private func bind(to viewModel: MainViewModel) {
        viewModel.images.observe(on: self) { [weak self] images in
            self?.render(images: images)
        }

        viewModel.currentImage.observe(on: self) { [weak self] image in
            self?.render(currentImage: image)
        }

        viewModel.currentIndex.observe(on: self) { [weak self] index in
            self?.render(currentIndex: index)
        }

        viewModel.isProcessing.observe(on: self) { [weak self] isProcessing in
            self?.render(isProcessing: isProcessing)
        }

        viewModel.qualityLevel.observe(on: self) { [weak self] level in
            self?.qualityLevel.selectedSegmentIndex = level
        }

        viewModel.sizeLevel.observe(on: self) { [weak self] level in
            self?.sizeLevel.selectedSegmentIndex = level
        }
    }

    // MARK: - Rendering

    private func render(images: [CompressedImage]) {
        let hasImages = !images.isEmpty
        let hasMultiple = images.count > 1

        emptyView.isHidden = hasImages
        infoView.isHidden = !hasImages
        settingView.isHidden = !hasImages
        saveView.isUserInteractionEnabled = hasImages
        saveView.alpha = hasImages ? 1 : 0.5

        thumbnailCollectionView.isHidden = !hasMultiple
        prevButton.isHidden = !hasMultiple
        nextButton.isHidden = !hasMultiple
        imageCountLabel.isHidden = !hasImages

        thumbnailCollectionView.reloadData()
        updateCountLabel()
    }

    private func render(currentImage image: CompressedImage?) {
        guard let image else {
            selectedImgView.image = nil
            return
        }

        // 미리보기는 화면 크기면 충분하다. 원본 해상도를 통째로 디코딩하지 않는다.
        let previewSide = max(selectedImgView.bounds.width, selectedImgView.bounds.height)
        ThumbnailLoader.shared.thumbnail(
            for: image.compressedData,
            key: "preview-\(image.id.uuidString)-\(image.compressedData.count)",
            pointSize: previewSide > 0 ? previewSide : UIScreen.main.bounds.width
        ) { [weak self] preview in
            // 로딩이 끝나는 사이 다른 이미지로 넘어갔을 수 있다.
            guard let self, self.viewModel?.currentImage.value?.id == image.id else { return }
            self.selectedImgView.image = preview
        }

        renderInfo(for: image)
    }

    private func renderInfo(for image: CompressedImage) {
        imgNameLB.isHidden = false
        imgNameLB.text = image.name

        // 숨김 상태를 항상 양방향으로 설정한다. (한 번 숨으면 영영 안 나오던 문제)
        if let creationDate = image.metadata.creationDate,
           let formatted = viewModel?.formatImageDate(creationDate) {
            imgTimeLB.isHidden = false
            imgTimeLB.text = formatted
        } else {
            imgTimeLB.isHidden = true
            imgTimeLB.text = nil
        }

        imgSizeLB.isHidden = false
        imgSizeLB.text = sizeDescription(for: image)
    }

    /// "1920 x 1080 · 4.2 MB → 820 KB (-80%)"
    private func sizeDescription(for image: CompressedImage) -> String {
        let dimensions = "\(Int(image.size.width.rounded())) x \(Int(image.size.height.rounded()))"
        let original = Self.byteFormatter.string(fromByteCount: Int64(image.originalDataSize))
        let compressed = Self.byteFormatter.string(fromByteCount: Int64(image.compressedDataSize))

        guard image.originalDataSize > 0, image.compressedDataSize != image.originalDataSize else {
            return "\(dimensions) · \(compressed)"
        }

        let savedRatio = 1 - image.compressionRatio
        let percent = Int((savedRatio * 100).rounded())
        return "\(dimensions) · \(original) → \(compressed) (\(percent > 0 ? "-" : "+")\(abs(percent))%)"
    }

    private func render(currentIndex index: Int) {
        guard let viewModel else { return }
        let total = viewModel.images.value.count

        updateCountLabel()

        prevButton.isEnabled = index > 0
        prevButton.alpha = index > 0 ? 1.0 : 0.5
        nextButton.isEnabled = index < total - 1
        nextButton.alpha = index < total - 1 ? 1.0 : 0.5

        // 전체 reload 대신 보이는 셀의 선택 표시만 갱신한다.
        for indexPath in thumbnailCollectionView.indexPathsForVisibleItems {
            let cell = thumbnailCollectionView.cellForItem(at: indexPath) as? ThumbnailCell
            cell?.setSelectedState(indexPath.item == index)
        }

        guard total > 0, index < total else { return }
        thumbnailCollectionView.scrollToItem(
            at: IndexPath(item: index, section: 0),
            at: .centeredHorizontally,
            animated: true
        )
    }

    private func render(isProcessing: Bool) {
        if isProcessing {
            processingIndicator.startAnimating()
        } else {
            processingIndicator.stopAnimating()
        }

        // 처리 중에는 입력을 막아 중복 요청과 어긋난 상태를 방지한다.
        qualityLevel.isEnabled = !isProcessing
        sizeLevel.isEnabled = !isProcessing
        saveBtn.isEnabled = !isProcessing
        shareBtn.isEnabled = !isProcessing
        saveView.alpha = isProcessing ? 0.5 : (viewModel?.images.value.isEmpty == false ? 1 : 0.5)
    }

    private func updateCountLabel() {
        guard let viewModel else { return }
        let total = viewModel.images.value.count
        guard total > 0 else {
            imageCountLabel.isHidden = true
            return
        }
        imageCountLabel.text = " \(min(viewModel.currentIndex.value + 1, total)) / \(total) "
    }

    // MARK: - Actions

    @objc private func prevImageTapped() {
        guard let viewModel, viewModel.currentIndex.value > 0 else { return }
        viewModel.selectImage(at: viewModel.currentIndex.value - 1)
    }

    @objc private func nextImageTapped() {
        guard let viewModel else { return }
        let next = viewModel.currentIndex.value + 1
        guard next < viewModel.images.value.count else { return }
        viewModel.selectImage(at: next)
    }

    @IBAction func addPhotoBtn(_ sender: Any) {
        // PHPicker는 사진 라이브러리 권한이 필요 없다.
        viewModel?.openImagePicker(self)
    }

    @IBAction func changePhotoBtn(_ sender: Any) {
        viewModel?.openImagePicker(self)
    }

    @IBAction func shareBtn(_ sender: Any) {
        viewModel?.shareCurrentImage(from: self)
    }

    @IBAction func saveBtn(_ sender: Any) {
        guard let viewModel, !viewModel.images.value.isEmpty else { return }

        saveBtn.isEnabled = false

        // completion은 광고가 완전히 닫힌 뒤 정확히 한 번만 불린다.
        // 따라서 알럿이 두 번 뜨거나 광고 위에 가려질 일이 없다.
        effectiveAdService.showRewardedAd(from: self) { [weak self] _ in
            guard let self else { return }

            viewModel.save { [weak self] outcome in
                guard let self else { return }
                // 저장하는 동안 재압축이 시작됐다면 계속 비활성으로 둔다.
                self.saveBtn.isEnabled = !viewModel.isProcessing.value
                self.present(outcome: outcome)
            }
        }
    }

    @IBAction func qualitySg(_ sender: Any) {
        guard let segmentedControl = sender as? UISegmentedControl else { return }
        viewModel?.changeQuality(level: segmentedControl.selectedSegmentIndex)
    }

    @IBAction func sizeSg(_ sender: Any) {
        guard let segmentedControl = sender as? UISegmentedControl else { return }
        viewModel?.changeSize(level: segmentedControl.selectedSegmentIndex)
    }

    // MARK: - Alerts

    private func present(outcome: SaveOutcome) {
        switch outcome {
        case .nothingToSave:
            return

        case .permissionDenied:
            showPermissionAlert()

        case .success(let count):
            showAlert(
                title: NSLocalizedString("download_complete", comment: "Download Complete"),
                message: count > 1
                    ? String(format: NSLocalizedString("images_saved_format", comment: ""), count)
                    : NSLocalizedString("download_complete_body", comment: "")
            )

        case .partial(let saved, let total):
            showAlert(
                title: NSLocalizedString("download_complete", comment: ""),
                message: String(format: NSLocalizedString("images_saved_partial_format", comment: ""), saved, total)
            )

        case .failed:
            showAlert(
                title: NSLocalizedString("error", comment: ""),
                message: NSLocalizedString("save_failed_body", comment: "")
            )
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: NSLocalizedString("ok", comment: "OK"), style: .default))
        present(alert, animated: true)
    }

    private func showPermissionAlert() {
        let alert = UIAlertController(
            title: NSLocalizedString("photo_permission_title", comment: ""),
            message: NSLocalizedString("photo_permission_body", comment: ""),
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: NSLocalizedString("cancel", comment: "Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(
            title: NSLocalizedString("go_setting", comment: "Go to Settings"),
            style: .default,
            handler: { [weak self] _ in self?.viewModel?.openAppSettings() }
        ))
        present(alert, animated: true)
    }
}

// MARK: - UICollectionViewDelegate, UICollectionViewDataSource

extension CompressTabViewController: UICollectionViewDelegate, UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        viewModel?.images.value.count ?? 0
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: ThumbnailCell.reuseIdentifier,
            for: indexPath
        ) as? ThumbnailCell else {
            return UICollectionViewCell()
        }

        guard let images = viewModel?.images.value, images.indices.contains(indexPath.item) else {
            return cell
        }

        let image = images[indexPath.item]
        cell.configure(with: image, isSelected: indexPath.item == viewModel?.currentIndex.value)
        cell.onDelete = { [weak self, weak collectionView] in
            // 셀은 재사용되므로 캡처한 indexPath 대신 현재 위치를 다시 확인한다.
            guard let self, let collectionView,
                  let current = collectionView.indexPath(for: cell) else { return }
            self.viewModel?.removeImage(at: current.item)
        }

        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        viewModel?.selectImage(at: indexPath.item)
    }
}

// MARK: - ThumbnailCell

final class ThumbnailCell: UICollectionViewCell {

    static let reuseIdentifier = "ThumbnailCell"

    var onDelete: (() -> Void)?

    /// 셀 재사용 중 늦게 도착한 썸네일이 잘못 표시되는 것을 막는 키
    private var currentKey: String?

    private let imageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 8
        imageView.backgroundColor = .secondarySystemFill
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()

    private let selectionOverlay: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.3)
        view.layer.cornerRadius = 8
        view.layer.borderWidth = 2
        view.layer.borderColor = UIColor.systemBlue.cgColor
        view.translatesAutoresizingMaskIntoConstraints = false
        view.isHidden = true
        view.isUserInteractionEnabled = false
        return view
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
        contentView.addSubview(selectionOverlay)
        contentView.addSubview(deleteButton)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            selectionOverlay.topAnchor.constraint(equalTo: contentView.topAnchor),
            selectionOverlay.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            selectionOverlay.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            selectionOverlay.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            deleteButton.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2),
            deleteButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -2),
            deleteButton.widthAnchor.constraint(equalToConstant: 20),
            deleteButton.heightAnchor.constraint(equalToConstant: 20)
        ])
    }

    func configure(with image: CompressedImage, isSelected: Bool) {
        setSelectedState(isSelected)

        // 썸네일은 원본에서 만든다. 품질을 바꿔도 캐시가 무효화되지 않는다.
        let key = "thumb-\(image.id.uuidString)"
        currentKey = key

        if let cached = ThumbnailLoader.shared.cachedThumbnail(key: key) {
            imageView.image = cached
            return
        }

        imageView.image = nil
        ThumbnailLoader.shared.thumbnail(for: image.originalData, key: key, pointSize: 60) { [weak self] thumbnail in
            guard let self, self.currentKey == key else { return }
            self.imageView.image = thumbnail
        }
    }

    func setSelectedState(_ isSelected: Bool) {
        selectionOverlay.isHidden = !isSelected
    }

    @objc private func deleteTapped() {
        onDelete?()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentKey = nil
        imageView.image = nil
        selectionOverlay.isHidden = true
        onDelete = nil
    }
}
