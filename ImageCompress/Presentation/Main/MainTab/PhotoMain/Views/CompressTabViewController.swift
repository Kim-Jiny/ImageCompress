//
//  CompressTabViewController.swift
//  ImageCompress
//
//  Created by 김미진 on 10/8/24.
//  Redesigned: 코드 기반 UI, 다크 모드 지원
//

import UIKit

final class CompressTabViewController: UIViewController {

    // MARK: - Dependencies
    var viewModel: MainViewModel?
    var adService: AdService?

    private var effectiveAdService: AdService {
        adService ?? AdmobService.shared
    }

    // MARK: - State
    private var isSaving = false
    private var shownImageIDs: [UUID] = []
    private var shownPreviewKey: String?

    // MARK: - Header

    private lazy var titleLabel: UILabel = {
        let label = Theme.label(.largeTitle, weight: .bold)
        label.text = NSLocalizedString("compress", comment: "")
        label.accessibilityTraits = .header
        return label
    }()

    private lazy var addButton: UIButton = {
        let button = Theme.secondaryButton(symbol: "plus")
        button.accessibilityLabel = NSLocalizedString("add_photos", comment: "")
        button.addTarget(self, action: #selector(pickPhotosTapped), for: .touchUpInside)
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
            systemName: "photo.on.rectangle.angled",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 36, weight: .semibold)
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
        title.text = NSLocalizedString("compress_empty_title", comment: "")

        let body = Theme.label(.subheadline, color: .secondaryLabel, lines: 0, alignment: .center)
        body.text = NSLocalizedString("compress_empty_body", comment: "")

        let button = Theme.primaryButton(
            title: NSLocalizedString("select_images", comment: ""),
            symbol: "photo.badge.plus"
        )
        button.addTarget(self, action: #selector(pickPhotosTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [iconBackground, title, body, button])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 14
        stack.setCustomSpacing(22, after: body)

        card.embed(stack, insets: UIEdgeInsets(top: 36, left: 24, bottom: 32, right: 24))

        let tap = UITapGestureRecognizer(target: self, action: #selector(pickPhotosTapped))
        card.addGestureRecognizer(tap)
        return card
    }()

    // MARK: - Preview

    private lazy var previewImageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .tertiarySystemFill
        imageView.isAccessibilityElement = true
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()

    private lazy var countBadge: PaddedLabel = {
        let label = PaddedLabel(horizontal: 12, vertical: 5)
        label.font = Theme.font(.footnote, weight: .semibold)
        label.textColor = .white
        label.backgroundColor = UIColor.black.withAlphaComponent(0.45)
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    private lazy var removeButton: UIButton = {
        let button = Theme.overlayIconButton(
            symbol: "trash",
            accessibilityLabel: NSLocalizedString("remove_photo", comment: "")
        )
        button.addTarget(self, action: #selector(removeCurrentTapped), for: .touchUpInside)
        return button
    }()

    private lazy var prevButton: UIButton = {
        let button = Theme.overlayIconButton(
            symbol: "chevron.left",
            accessibilityLabel: NSLocalizedString("previous_photo", comment: "")
        )
        button.addTarget(self, action: #selector(prevTapped), for: .touchUpInside)
        return button
    }()

    private lazy var nextButton: UIButton = {
        let button = Theme.overlayIconButton(
            symbol: "chevron.right",
            accessibilityLabel: NSLocalizedString("next_photo", comment: "")
        )
        button.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        return button
    }()

    private lazy var processingOverlay: UIVisualEffectView = {
        let overlay = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
        overlay.translatesAutoresizingMaskIntoConstraints = false
        overlay.alpha = 0
        overlay.isUserInteractionEnabled = false

        let indicator = UIActivityIndicatorView(style: .large)
        indicator.translatesAutoresizingMaskIntoConstraints = false
        indicator.startAnimating()
        overlay.contentView.addSubview(indicator)
        NSLayoutConstraint.activate([
            indicator.centerXAnchor.constraint(equalTo: overlay.contentView.centerXAnchor),
            indicator.centerYAnchor.constraint(equalTo: overlay.contentView.centerYAnchor)
        ])
        return overlay
    }()

    private lazy var previewCard: CardView = {
        let card = CardView()
        card.clipsToBounds = true

        [previewImageView, processingOverlay, countBadge, removeButton, prevButton, nextButton].forEach {
            card.addSubview($0)
        }

        NSLayoutConstraint.activate([
            previewImageView.topAnchor.constraint(equalTo: card.topAnchor),
            previewImageView.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            previewImageView.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            previewImageView.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            previewImageView.heightAnchor.constraint(equalTo: previewImageView.widthAnchor, multiplier: 0.75),

            processingOverlay.topAnchor.constraint(equalTo: card.topAnchor),
            processingOverlay.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            processingOverlay.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            processingOverlay.bottomAnchor.constraint(equalTo: card.bottomAnchor),

            removeButton.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            removeButton.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            removeButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
            removeButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),

            countBadge.centerYAnchor.constraint(equalTo: removeButton.centerYAnchor),
            countBadge.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),

            prevButton.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            prevButton.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            prevButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
            prevButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),

            nextButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            nextButton.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            nextButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
            nextButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])

        for direction in [UISwipeGestureRecognizer.Direction.left, .right] {
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(handleSwipe(_:)))
            swipe.direction = direction
            card.addGestureRecognizer(swipe)
        }
        return card
    }()

    // MARK: - Thumbnails

    private lazy var thumbnailCollectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 60, height: 60)
        layout.minimumLineSpacing = 10
        layout.sectionInset = UIEdgeInsets(top: 4, left: 2, bottom: 4, right: 2)

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.clipsToBounds = false
        collectionView.register(ThumbnailCell.self, forCellWithReuseIdentifier: ThumbnailCell.reuseIdentifier)
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        collectionView.heightAnchor.constraint(equalToConstant: 68).isActive = true
        return collectionView
    }()

    // MARK: - Summary

    private let nameLabel: UILabel = {
        let label = Theme.label(.headline, weight: .semibold)
        label.lineBreakMode = .byTruncatingMiddle
        return label
    }()

    private let dateLabel = Theme.label(.footnote, color: .secondaryLabel)

    private let resultSizeLabel = Theme.label(.title1, weight: .bold)

    private let originalSizeLabel: UILabel = {
        let label = Theme.label(.subheadline, color: .secondaryLabel)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }()

    private let savedBadge: PaddedLabel = {
        let label = PaddedLabel(horizontal: 12, vertical: 6)
        label.font = Theme.font(.subheadline, weight: .bold)
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }()

    private let infoLabel = Theme.label(.footnote, color: .secondaryLabel, lines: 0)

    private let totalLabel: UILabel = {
        let label = Theme.label(.footnote, weight: .medium, color: Theme.brand, lines: 0)
        return label
    }()

    private lazy var summaryCard: CardView = {
        let card = CardView()

        let sizeRow = UIStackView(arrangedSubviews: [resultSizeLabel, originalSizeLabel, UIView(), savedBadge])
        sizeRow.axis = .horizontal
        sizeRow.alignment = .lastBaseline
        sizeRow.spacing = 8
        savedBadge.setContentHuggingPriority(.required, for: .horizontal)

        let divider = UIView()
        divider.backgroundColor = .separator
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.heightAnchor.constraint(equalToConstant: 1 / UIScreen.main.scale).isActive = true

        let stack = UIStackView(arrangedSubviews: [nameLabel, dateLabel, sizeRow, infoLabel, totalLabel])
        stack.axis = .vertical
        stack.spacing = 4
        stack.setCustomSpacing(12, after: dateLabel)
        stack.setCustomSpacing(8, after: sizeRow)
        stack.setCustomSpacing(10, after: infoLabel)

        card.embed(stack, insets: UIEdgeInsets(top: 16, left: 18, bottom: 16, right: 18))
        return card
    }()

    // MARK: - Settings

    private lazy var qualitySegment = makeSegmentedControl(
        titles: [
            NSLocalizedString("original", comment: ""),
            NSLocalizedString("normal", comment: ""),
            NSLocalizedString("low", comment: ""),
            NSLocalizedString("minimum", comment: "")
        ],
        action: #selector(qualityChanged)
    )

    private lazy var sizeSegment = makeSegmentedControl(
        titles: [NSLocalizedString("original", comment: ""), "75%", "50%", "25%"],
        action: #selector(sizeChanged)
    )

    private lazy var settingsCard: CardView = {
        let card = CardView()

        let qualityBlock = makeSettingBlock(
            title: NSLocalizedString("image_weight", comment: ""),
            body: NSLocalizedString("image_weight_body", comment: ""),
            control: qualitySegment
        )
        let sizeBlock = makeSettingBlock(
            title: NSLocalizedString("image_size", comment: ""),
            body: NSLocalizedString("image_size_body", comment: ""),
            control: sizeSegment
        )

        let stack = UIStackView(arrangedSubviews: [qualityBlock, sizeBlock])
        stack.axis = .vertical
        stack.spacing = 20

        card.embed(stack, insets: UIEdgeInsets(top: 18, left: 18, bottom: 18, right: 18))
        return card
    }()

    // MARK: - Layout containers

    private lazy var scrollView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        // 제약이 이미 safe area를 따르므로 자동 인셋이 겹쳐 들어가지 않게 한다.
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.keyboardDismissMode = .onDrag
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        return scrollView
    }()

    private lazy var contentStack: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [
            headerRow, emptyCard, previewCard, thumbnailCollectionView, summaryCard, settingsCard
        ])
        stack.axis = .vertical
        stack.spacing = 16
        stack.setCustomSpacing(20, after: headerRow)
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    private lazy var shareButton: UIButton = {
        let button = Theme.secondaryButton(symbol: "square.and.arrow.up")
        button.accessibilityLabel = NSLocalizedString("share", comment: "")
        button.addTarget(self, action: #selector(shareTapped), for: .touchUpInside)
        button.widthAnchor.constraint(equalToConstant: Theme.controlHeight).isActive = true
        return button
    }()

    private lazy var saveButton: UIButton = {
        let button = Theme.primaryButton(
            title: NSLocalizedString("save", comment: ""),
            symbol: "arrow.down.to.line"
        )
        button.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        return button
    }()

    private lazy var actionBar: UIView = {
        let bar = UIView()
        bar.backgroundColor = Theme.background

        let stack = UIStackView(arrangedSubviews: [shareButton, saveButton])
        stack.axis = .horizontal
        stack.spacing = 12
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

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        navigationController?.navigationBar.isHidden = true

        setupLayout()
        if let viewModel {
            bind(to: viewModel)
        }
        refresh(animated: false)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // 배너 크기는 실제 레이아웃이 끝난 뒤에야 정확하다. configureBanner는 멱등이다.
        effectiveAdService.configureBanner(in: adView, from: self, type: .mainBanner)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        effectiveAdService.loadRewardedAd(type: .rewardedInterstitial)
    }

    // MARK: - Setup

    private func setupLayout() {
        view.addSubview(scrollView)
        view.addSubview(bottomStack)
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            bottomStack.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomStack.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomStack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomStack.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: Theme.margin),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -Theme.margin),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -Theme.margin * 2)
        ])
    }

    private func makeSegmentedControl(titles: [String], action: Selector) -> UISegmentedControl {
        let control = UISegmentedControl(items: titles)
        control.selectedSegmentIndex = 0
        control.selectedSegmentTintColor = Theme.brand
        control.setTitleTextAttributes([.foregroundColor: Theme.onBrand], for: .selected)
        control.setTitleTextAttributes([.foregroundColor: UIColor.label], for: .normal)
        control.addTarget(self, action: action, for: .valueChanged)
        control.translatesAutoresizingMaskIntoConstraints = false
        control.heightAnchor.constraint(greaterThanOrEqualToConstant: 38).isActive = true
        return control
    }

    private func makeSettingBlock(title: String, body: String, control: UISegmentedControl) -> UIStackView {
        let titleLabel = Theme.label(.subheadline, weight: .semibold)
        titleLabel.text = title

        let bodyLabel = Theme.label(.footnote, color: .secondaryLabel, lines: 0)
        bodyLabel.text = body

        let stack = UIStackView(arrangedSubviews: [titleLabel, control, bodyLabel])
        stack.axis = .vertical
        stack.spacing = 10
        return stack
    }

    // MARK: - Binding

    private func bind(to viewModel: MainViewModel) {
        viewModel.images.observe(on: self) { [weak self] _ in self?.refresh() }
        viewModel.currentImage.observe(on: self) { [weak self] _ in self?.refresh() }
        viewModel.currentIndex.observe(on: self) { [weak self] _ in self?.refresh() }
        viewModel.isProcessing.observe(on: self) { [weak self] _ in self?.refresh() }
        viewModel.qualityLevel.observe(on: self) { [weak self] level in
            self?.qualitySegment.selectedSegmentIndex = level
        }
        viewModel.sizeLevel.observe(on: self) { [weak self] level in
            self?.sizeSegment.selectedSegmentIndex = level
        }
    }

    // MARK: - Rendering

    /// 화면 전체를 현재 뷰모델 상태에 맞춘다. 여러 Observable이 같은 경로로 들어오므로 항상 일관된 상태가 된다.
    private func refresh(animated: Bool = true) {
        guard let viewModel else { return }

        let images = viewModel.images.value
        let index = min(viewModel.currentIndex.value, max(0, images.count - 1))
        let hasImages = !images.isEmpty
        let hasMultiple = images.count > 1
        let isProcessing = viewModel.isProcessing.value

        let applyVisibility = {
            self.emptyCard.isHidden = hasImages
            self.previewCard.isHidden = !hasImages
            self.summaryCard.isHidden = !hasImages
            self.settingsCard.isHidden = !hasImages
            self.thumbnailCollectionView.isHidden = !hasMultiple
            self.actionBar.isHidden = !hasImages
            self.addButton.isHidden = !hasImages
            self.prevButton.isHidden = !hasMultiple
            self.nextButton.isHidden = !hasMultiple
            self.countBadge.isHidden = !hasImages
            self.processingOverlay.alpha = isProcessing ? 1 : 0
        }

        if animated, view.window != nil {
            UIView.animate(withDuration: 0.25, animations: {
                applyVisibility()
                self.view.layoutIfNeeded()
            })
        } else {
            applyVisibility()
        }

        // 처리 중에는 입력을 막아 중복 요청과 어긋난 상태를 방지한다.
        qualitySegment.isEnabled = !isProcessing
        sizeSegment.isEnabled = !isProcessing
        shareButton.isEnabled = hasImages && !isProcessing
        saveButton.isEnabled = hasImages && !isProcessing && !isSaving

        guard hasImages, images.indices.contains(index) else {
            shownPreviewKey = nil
            shownImageIDs = []
            previewImageView.image = nil
            thumbnailCollectionView.reloadData()
            return
        }

        let current = images[index]

        countBadge.text = "\(index + 1) / \(images.count)"
        prevButton.isEnabled = index > 0
        prevButton.alpha = index > 0 ? 1 : 0.4
        nextButton.isEnabled = index < images.count - 1
        nextButton.alpha = index < images.count - 1 ? 1 : 0.4

        renderThumbnails(images: images, selectedIndex: index)
        renderPreview(for: current)
        renderSummary(for: current, images: images)
    }

    private func renderThumbnails(images: [CompressedImage], selectedIndex: Int) {
        let ids = images.map(\.id)
        if ids != shownImageIDs {
            shownImageIDs = ids
            thumbnailCollectionView.reloadData()
        } else {
            for indexPath in thumbnailCollectionView.indexPathsForVisibleItems {
                (thumbnailCollectionView.cellForItem(at: indexPath) as? ThumbnailCell)?
                    .setSelectedState(indexPath.item == selectedIndex)
            }
        }

        if images.count > 1 {
            thumbnailCollectionView.scrollToItem(
                at: IndexPath(item: selectedIndex, section: 0),
                at: .centeredHorizontally,
                animated: view.window != nil
            )
        }
    }

    private func renderPreview(for image: CompressedImage) {
        previewImageView.accessibilityLabel = image.name

        let key = "preview-\(image.id.uuidString)-\(image.compressedData.count)"
        guard key != shownPreviewKey else { return }
        shownPreviewKey = key

        // 미리보기는 화면 크기면 충분하다. 원본 해상도를 통째로 디코딩하지 않는다.
        let side = max(previewImageView.bounds.width, UIScreen.main.bounds.width)
        ThumbnailLoader.shared.thumbnail(for: image.compressedData, key: key, pointSize: side) { [weak self] preview in
            // 로딩이 끝나는 사이 다른 이미지로 넘어갔을 수 있다.
            guard let self, self.shownPreviewKey == key else { return }
            UIView.transition(with: self.previewImageView, duration: 0.2, options: .transitionCrossDissolve) {
                self.previewImageView.image = preview
            }
        }
    }

    private func renderSummary(for image: CompressedImage, images: [CompressedImage]) {
        nameLabel.text = image.name

        if let date = image.metadata.creationDate, let text = viewModel?.formatImageDate(date) {
            dateLabel.text = text
            dateLabel.isHidden = false
        } else {
            dateLabel.text = nil
            dateLabel.isHidden = true
        }

        let original = image.originalDataSize
        let result = image.compressedDataSize
        resultSizeLabel.text = SizeFormatter.string(result)

        if let percent = SizeFormatter.savedPercentText(original: original, result: result) {
            let isSmaller = result < original
            originalSizeLabel.text = SizeFormatter.string(original)
            originalSizeLabel.attributedText = NSAttributedString(
                string: SizeFormatter.string(original),
                attributes: [.strikethroughStyle: NSUnderlineStyle.single.rawValue]
            )
            originalSizeLabel.isHidden = false

            savedBadge.text = percent
            savedBadge.textColor = isSmaller ? Theme.positive : Theme.caution
            savedBadge.backgroundColor = isSmaller ? Theme.positiveSoft : Theme.cautionSoft
            savedBadge.isHidden = false
        } else {
            originalSizeLabel.isHidden = true
            savedBadge.isHidden = true
        }

        let width = Int(image.size.width.rounded())
        let height = Int(image.size.height.rounded())
        infoLabel.text = "\(width) × \(height) · \(image.format.fileExtension.uppercased())"

        if images.count > 1 {
            let totalOriginal = images.reduce(0) { $0 + $1.originalDataSize }
            let totalResult = images.reduce(0) { $0 + $1.compressedDataSize }
            totalLabel.text = String(
                format: NSLocalizedString("total_summary_format", comment: ""),
                images.count,
                SizeFormatter.string(totalOriginal),
                SizeFormatter.string(totalResult)
            )
            totalLabel.isHidden = false
        } else {
            totalLabel.isHidden = true
        }
    }

    // MARK: - Actions

    @objc private func pickPhotosTapped() {
        viewModel?.openImagePicker(self)
    }

    @objc private func removeCurrentTapped() {
        guard let viewModel else { return }
        Haptics.selection()
        viewModel.removeImage(at: viewModel.currentIndex.value)
    }

    @objc private func prevTapped() {
        guard let viewModel, viewModel.currentIndex.value > 0 else { return }
        Haptics.selection()
        viewModel.selectImage(at: viewModel.currentIndex.value - 1)
    }

    @objc private func nextTapped() {
        guard let viewModel else { return }
        let next = viewModel.currentIndex.value + 1
        guard next < viewModel.images.value.count else { return }
        Haptics.selection()
        viewModel.selectImage(at: next)
    }

    @objc private func handleSwipe(_ gesture: UISwipeGestureRecognizer) {
        if gesture.direction == .left {
            nextTapped()
        } else {
            prevTapped()
        }
    }

    @objc private func shareTapped() {
        viewModel?.shareCurrentImage(from: self)
    }

    @objc private func saveTapped() {
        guard let viewModel, !viewModel.images.value.isEmpty, !isSaving else { return }

        setSaving(true)

        // completion은 광고가 완전히 닫힌 뒤 정확히 한 번만 불린다.
        // 따라서 알럿이 두 번 뜨거나 광고 위에 가려질 일이 없다.
        effectiveAdService.showRewardedAd(from: self) { [weak self] _ in
            guard let self else { return }

            viewModel.save { [weak self] outcome in
                guard let self else { return }
                self.setSaving(false)
                self.present(outcome: outcome)
            }
        }
    }

    @objc private func qualityChanged() {
        viewModel?.changeQuality(level: qualitySegment.selectedSegmentIndex)
    }

    @objc private func sizeChanged() {
        viewModel?.changeSize(level: sizeSegment.selectedSegmentIndex)
    }

    private func setSaving(_ saving: Bool) {
        isSaving = saving
        saveButton.configuration?.showsActivityIndicator = saving
        refresh(animated: false)
    }

    // MARK: - Alerts

    private func present(outcome: SaveOutcome) {
        switch outcome {
        case .nothingToSave:
            return

        case .permissionDenied:
            Haptics.warning()
            showPermissionAlert()

        case .success(let count):
            Haptics.success()
            showAlert(
                title: NSLocalizedString("download_complete", comment: "Download Complete"),
                message: count > 1
                    ? String(format: NSLocalizedString("images_saved_format", comment: ""), count)
                    : NSLocalizedString("download_complete_body", comment: "")
            )

        case .partial(let saved, let total):
            Haptics.warning()
            showAlert(
                title: NSLocalizedString("download_complete", comment: ""),
                message: String(format: NSLocalizedString("images_saved_partial_format", comment: ""), saved, total)
            )

        case .failed:
            Haptics.warning()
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
        ) as? ThumbnailCell,
              let images = viewModel?.images.value,
              images.indices.contains(indexPath.item) else {
            return UICollectionViewCell()
        }

        cell.configure(with: images[indexPath.item], isSelected: indexPath.item == viewModel?.currentIndex.value)
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        Haptics.selection()
        viewModel?.selectImage(at: indexPath.item)
    }
}

// MARK: - ThumbnailCell

final class ThumbnailCell: UICollectionViewCell {

    static let reuseIdentifier = "ThumbnailCell"

    /// 셀 재사용 중 늦게 도착한 썸네일이 잘못 표시되는 것을 막는 키
    private var currentKey: String?

    private let imageView: UIImageView = {
        let imageView = UIImageView()
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 12
        imageView.layer.cornerCurve = .continuous
        imageView.backgroundColor = .secondarySystemFill
        imageView.translatesAutoresizingMaskIntoConstraints = false
        return imageView
    }()

    private let ring: UIView = {
        let view = UIView()
        view.layer.cornerRadius = 12
        view.layer.cornerCurve = .continuous
        view.layer.borderWidth = 3
        view.isUserInteractionEnabled = false
        view.translatesAutoresizingMaskIntoConstraints = false
        view.isHidden = true
        return view
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(imageView)
        contentView.addSubview(ring)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: contentView.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),

            ring.topAnchor.constraint(equalTo: contentView.topAnchor),
            ring.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            ring.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            ring.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        ring.layer.borderColor = Theme.brand.resolvedColor(with: traitCollection).cgColor
    }

    func configure(with image: CompressedImage, isSelected: Bool) {
        setSelectedState(isSelected)
        isAccessibilityElement = true
        accessibilityLabel = image.name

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
        ring.isHidden = !isSelected
        accessibilityTraits = isSelected ? [.image, .selected] : [.image]
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        currentKey = nil
        imageView.image = nil
        ring.isHidden = true
    }
}

// MARK: - PaddedLabel

/// 안쪽 여백이 있는 캡슐형 라벨
final class PaddedLabel: UILabel {

    private let horizontal: CGFloat
    private let vertical: CGFloat

    init(horizontal: CGFloat, vertical: CGFloat) {
        self.horizontal = horizontal
        self.vertical = vertical
        super.init(frame: .zero)
        textAlignment = .center
        adjustsFontForContentSizeCategory = true
        clipsToBounds = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + horizontal * 2, height: size.height + vertical * 2)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.height / 2
    }
}
