//
//  TemporaryProfileFormSheet.swift
//  Challenge-5
//
//  Created by Team Challenge-5 on 28/10/26.
//

import PhotosUI
import SwiftUI
import SwiftData
import UIKit

/// A temporary profile configuration sheet allowing developers and testers
/// to choose and persist the user's `ColorSeason`, `BodyType`, `TorsoBalance`, Face Scan photo, Front Profile Body Scan photo, and Side Profile Body Scan photo.
///
/// Data saved here is written to the persistent SwiftData `UserProfile` and feeds directly
/// into `OutfitPromptBuilder`, `OutfitGenerationPipeline`, and Image Playground.
struct TemporaryProfileFormSheet: View {
    
    private enum CameraCaptureTarget: Identifiable {
        case face
        case frontBody
        case sideBody
        var id: Int { hashValue }
    }
    
    // MARK: - Environment & SwiftData Query
    
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \UserProfile.createdAt, order: .forward) private var userProfiles: [UserProfile]
    
    // MARK: - Form State
    
    @State private var selectedBodyType: BodyType = .hourglass
    @State private var selectedTorsoBalance: TorsoBalance = .balanced
    @State private var selectedColorSeason: ColorSeason = .trueAutumn
    @State private var selectedFacePhotoData: Data? = nil
    @State private var facePhotoPickerItem: PhotosPickerItem? = nil
    @State private var isProcessingFacePhoto: Bool = false
    @State private var selectedFrontBodyPhotoData: Data? = nil
    @State private var frontPhotoPickerItem: PhotosPickerItem? = nil
    @State private var selectedSideBodyPhotoData: Data? = nil
    @State private var sidePhotoPickerItem: PhotosPickerItem? = nil
    @State private var activeCameraTarget: CameraCaptureTarget? = nil
    @State private var isProcessingFrontPhoto: Bool = false
    @State private var isProcessingSidePhoto: Bool = false
    @State private var isShowingPromptPreview: Bool = false
    @State private var isShowingJSONInjector: Bool = false
    @State private var pastedLLMJSON: String = ""
    @State private var isSavedToastVisible: Bool = false
    
    // MARK: - Callback
    
    var onSave: ((UserProfile) -> Void)? = nil
    
    // MARK: - Initializer
    
    init(onSave: ((UserProfile) -> Void)? = nil) {
        self.onSave = onSave
    }
    
    // MARK: - Body
    
    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                // Background
                AppColors.sheetBackground
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Top Drag Handle Indicator
                    SheetDragHandle()
                    
                    // Header Bar
                    ModalHeaderBar(
                        title: "Profile Setup",
                        leadingIconSystemName: "xmark",
                        trailingIconSystemName: "checkmark",
                        isTrailingFilled: true,
                        isTrailingEnabled: true,
                        onLeadingAction: { dismiss() },
                        onTrailingAction: handleSave
                    )
                    .padding(.horizontal, AppDimensions.screenHorizontalPadding)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
                    
                    // Scrollable Form Content
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 20) {
                            // Informational Notice Banner
                            bannerNoticeView
                            
                            // 1. Color Season Picker Section
                            colorSeasonSection
                            
                            // 2. Body Type Picker Section
                            bodyTypeSection
                            
                            // 3. Torso Balance Picker Section
                            torsoBalanceSection
                            
                            // 4. Face Scan Photo Section
                            faceScanSection
                            
                            // 5. Front Profile Body Scan Picture Section
                            frontBodyScanSection
                            
                            // 6. Side Profile Body Scan Picture Section
                            sideBodyScanSection
                            
                            // 7. Live Prompt Inspector (Collapsible)
                            promptInspectorSection
                            
                            // 8. LLM JSON Response Injector (Collapsible - Prompt Testing)
                            jsonInjectorSection
                            
                            // 9. Save Button
                            PrimaryPillButton(
                                title: "Save Profile to Device",
                                iconSystemName: "checkmark"
                            ) {
                                handleSave()
                            }
                            .padding(.top, 8)
                        }
                        .padding(.horizontal, AppDimensions.screenHorizontalPadding)
                        .padding(.bottom, 48)
                    }
                }
                
                // Saved Confirmation Toast
                if isSavedToastVisible {
                    savedToastView
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .padding(.bottom, 24)
                }
            }
            .onAppear(perform: loadCurrentProfile)
            .onChange(of: facePhotoPickerItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    await loadPickedFacePhoto(from: newItem)
                }
            }
            .onChange(of: frontPhotoPickerItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    await loadPickedFrontPhoto(from: newItem)
                }
            }
            .onChange(of: sidePhotoPickerItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    await loadPickedSidePhoto(from: newItem)
                }
            }
            .fullScreenCover(item: $activeCameraTarget) { target in
                DebugCameraPicker(
                    preferredCameraDevice: target == .face ? .front : .rear
                ) { capturedImage in
                    Task {
                        switch target {
                        case .face:
                            await processSelectedFaceUIImage(capturedImage)
                        case .frontBody:
                            await processSelectedFrontUIImage(capturedImage)
                        case .sideBody:
                            await processSelectedSideUIImage(capturedImage)
                        }
                    }
                }
                .ignoresSafeArea()
            }
        }
    }
    
    // MARK: - Subviews: Banner Notice
    
    private var bannerNoticeView: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(AppColors.espressoTitle)
                .frame(width: 32, height: 32)
                .background(AppColors.cardBackground)
                .clipShape(Circle())
            
            VStack(alignment: .leading, spacing: 4) {
                Text("Temporary Profile Config")
                    .font(AppTypography.cardHeadline)
                    .foregroundStyle(AppColors.espressoTitle)
                
                Text("Select your physical attributes below. The on-device outfit prompt builder will immediately inject tailored rulesets and color hex palettes based on this profile.")
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColors.bodyText.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            Spacer()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: AppDimensions.cardCornerRadius, style: .continuous)
                .fill(AppColors.cardBackground.opacity(0.65))
                .overlay(
                    RoundedRectangle(cornerRadius: AppDimensions.cardCornerRadius, style: .continuous)
                        .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                )
        )
    }
    
    // MARK: - Subviews: Body Type Section
    
    private var bodyTypeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "Body Type",
                subtitle: "Determines cuts, necklines, sleeves, and visual silhouette balancing"
            )
            
            // Picker Input Container
            HStack {
                Image(systemName: "figure.stand")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AppColors.espressoTitle)
                    .frame(width: 24)
                
                Text("Shape")
                    .font(AppTypography.cardHeadline)
                    .foregroundStyle(AppColors.espressoTitle)
                
                Spacer()
                
                Picker("Body Type", selection: $selectedBodyType) {
                    ForEach(BodyType.allCases) { type in
                        Text(type.displayName).tag(type)
                    }
                }
                .pickerStyle(.menu)
                .tint(AppColors.espressoTitle)
            }
            .pillInputContainer()
            
            // Helpful summary card
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Text("Tops & Outerwear:")
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColors.espressoTitle)
                    Text(selectedBodyType.suitableGarments.topsAndJackets)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColors.bodyText)
                        .lineLimit(2)
                }
                HStack(alignment: .top) {
                    Text("Bottoms:")
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColors.espressoTitle)
                    Text(selectedBodyType.suitableGarments.bottoms)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColors.bodyText)
                        .lineLimit(2)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppColors.cardBackground.opacity(0.45))
            )
        }
    }
    
    // MARK: - Subviews: Torso Balance Section
    
    private var torsoBalanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "Torso Balance",
                subtitle: "Guides waistband rises, hemlines, and tucking strategies"
            )
            
            // Picker Input Container
            HStack {
                Image(systemName: "arrow.up.and.down")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AppColors.espressoTitle)
                    .frame(width: 24)
                
                Text("Proportion")
                    .font(AppTypography.cardHeadline)
                    .foregroundStyle(AppColors.espressoTitle)
                
                Spacer()
                
                Picker("Torso Balance", selection: $selectedTorsoBalance) {
                    ForEach(TorsoBalance.allCases) { torso in
                        Text(torso.displayName).tag(torso)
                    }
                }
                .pickerStyle(.menu)
                .tint(AppColors.espressoTitle)
            }
            .pillInputContainer()
            
            // Helpful summary card
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Text("Top Rise & Tucking:")
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColors.espressoTitle)
                    Text(selectedTorsoBalance.suitableGarments.top)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColors.bodyText)
                        .lineLimit(2)
                }
                HStack(alignment: .top) {
                    Text("Bottoms & Rise:")
                        .font(AppTypography.caption.weight(.semibold))
                        .foregroundStyle(AppColors.espressoTitle)
                    Text(selectedTorsoBalance.suitableGarments.bottom)
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColors.bodyText)
                        .lineLimit(2)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppColors.cardBackground.opacity(0.45))
            )
        }
    }
    
    // MARK: - Subviews: Color Season Section
    
    private var colorSeasonSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "Personal Color Season",
                subtitle: "Supplies verified seasonal palette hex codes and contrast directives"
            )
            
            // Picker Input Container
            HStack {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(AppColors.espressoTitle)
                    .frame(width: 24)
                
                Text("Season")
                    .font(AppTypography.cardHeadline)
                    .foregroundStyle(AppColors.espressoTitle)
                
                Spacer()
                
                Picker("Color Season", selection: $selectedColorSeason) {
                    Section("Spring (Warm & Clear)") {
                        Text(ColorSeason.lightSpring.rawValue).tag(ColorSeason.lightSpring)
                        Text(ColorSeason.trueSpring.rawValue).tag(ColorSeason.trueSpring)
                        Text(ColorSeason.brightSpring.rawValue).tag(ColorSeason.brightSpring)
                    }
                    Section("Summer (Cool & Soft)") {
                        Text(ColorSeason.lightSummer.rawValue).tag(ColorSeason.lightSummer)
                        Text(ColorSeason.trueSummer.rawValue).tag(ColorSeason.trueSummer)
                        Text(ColorSeason.softSummer.rawValue).tag(ColorSeason.softSummer)
                    }
                    Section("Autumn (Warm & Rich)") {
                        Text(ColorSeason.softAutumn.rawValue).tag(ColorSeason.softAutumn)
                        Text(ColorSeason.trueAutumn.rawValue).tag(ColorSeason.trueAutumn)
                        Text(ColorSeason.darkAutumn.rawValue).tag(ColorSeason.darkAutumn)
                    }
                    Section("Winter (Cool & Vivid)") {
                        Text(ColorSeason.darkWinter.rawValue).tag(ColorSeason.darkWinter)
                        Text(ColorSeason.trueWinter.rawValue).tag(ColorSeason.trueWinter)
                        Text(ColorSeason.brightWinter.rawValue).tag(ColorSeason.brightWinter)
                    }
                }
                .pickerStyle(.menu)
                .tint(AppColors.espressoTitle)
            }
            .pillInputContainer()
            
            // Palette Swatches Preview Row
            VStack(alignment: .leading, spacing: 8) {
                Text(selectedColorSeason.act)
                    .font(AppTypography.caption)
                    .foregroundStyle(AppColors.bodyText)
                    .lineLimit(2)
                
                ColorPaletteSwatchRow(
                    hexColors: selectedColorSeason.sampleSwatches.map(\.hex),
                    dotSize: 22
                )
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(AppColors.cardBackground.opacity(0.45))
            )
        }
    }
    
    // MARK: - Subviews: Live Prompt Inspector
    
    private var promptInspectorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isShowingPromptPreview.toggle()
                }
            } label: {
                HStack {
                    Image(systemName: isShowingPromptPreview ? "chevron.down" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppColors.espressoTitle)
                    
                    Text("Live Prompt Directives Preview")
                        .font(AppTypography.cardHeadline)
                        .foregroundStyle(AppColors.espressoTitle)
                    
                    Spacer()
                    
                    Text(isShowingPromptPreview ? "Hide" : "Show")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColors.bodyText.opacity(0.6))
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            
            if isShowingPromptPreview {
                let previewPrompt = generatePromptPreview()
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(previewPrompt)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(AppColors.espressoTitle)
                        .padding(12)
                }
                .frame(maxHeight: 180)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.black.opacity(0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                )
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppColors.cardBackground.opacity(0.35))
        )
    }
    
    // MARK: - Subviews: LLM JSON Response Injector
    
    private var jsonInjectorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isShowingJSONInjector.toggle()
                }
            } label: {
                HStack {
                    Image(systemName: isShowingJSONInjector ? "chevron.down" : "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppColors.espressoTitle)
                    
                    Text("Inject LLM JSON Response")
                        .font(AppTypography.cardHeadline)
                        .foregroundStyle(AppColors.espressoTitle)
                    
                    Spacer()
                    
                    if !pastedLLMJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text("Active")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color(hex: "#007AFF")))
                    } else {
                        Text(isShowingJSONInjector ? "Hide" : "Paste")
                            .font(AppTypography.caption)
                            .foregroundStyle(AppColors.bodyText.opacity(0.6))
                    }
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            
            if isShowingJSONInjector {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Paste raw JSON output produced by your LLM below. When saved, all looks and garment colors will be driven 100% by the LLM.")
                        .font(AppTypography.caption)
                        .foregroundStyle(AppColors.bodyText.opacity(0.75))
                    
                    TextEditor(text: $pastedLLMJSON)
                        .font(.system(size: 11, design: .monospaced))
                        .frame(minHeight: 120, maxHeight: 180)
                        .padding(6)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.black.opacity(0.04))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                        )
                    
                    if !pastedLLMJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            pastedLLMJSON = ""
                            OutfitGenerationPipeline.injectedLLMResponseJSON = nil
                        } label: {
                            Text("Clear Injected JSON")
                                .font(AppTypography.caption.weight(.semibold))
                                .foregroundStyle(Color(hex: "#FF3B30"))
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(AppColors.cardBackground.opacity(0.35))
        )
    }
    
    // MARK: - Subviews: Saved Toast
    
    private var savedToastView: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color(hex: "#34C759"))
            Text("Profile saved successfully!")
                .font(AppTypography.cardHeadline)
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(
            Capsule()
                .fill(AppColors.primaryBlack.opacity(0.92))
                .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
        )
    }
    
    // MARK: - Section Header Helper
    
    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(AppTypography.cardHeadline)
                .foregroundStyle(AppColors.espressoTitle)
            Text(subtitle)
                .font(AppTypography.caption)
                .foregroundStyle(AppColors.bodyText.opacity(0.65))
        }
        .padding(.leading, 4)
    }
    
    // MARK: - Subviews: Face Scan Photo Section

    private var faceScanSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "Face Scan Photo",
                subtitle: "Select or capture a face portrait for your Color Season wheel and fit rationale"
            )

            HStack(alignment: .center, spacing: 14) {
                // Circular Portrait Preview
                ZStack {
                    Circle()
                        .fill(AppColors.cardBackground)
                        .overlay(
                            Circle()
                                .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                        )

                    if isProcessingFacePhoto {
                        ProgressView()
                            .tint(AppColors.espressoTitle)
                    } else if let data = selectedFacePhotoData,
                              let uiImage = UIImage(data: data) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 96, height: 96)
                            .clipShape(Circle())
                    } else {
                        VStack(spacing: 4) {
                            Image(systemName: "person.crop.circle")
                                .font(.system(size: 28))
                                .foregroundStyle(AppColors.mutedCaption.opacity(0.6))
                            Text("No Photo")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(AppColors.mutedCaption)
                        }
                    }
                }
                .frame(width: 96, height: 96)

                // Picker Actions
                VStack(alignment: .leading, spacing: 8) {
                    PhotosPicker(
                        selection: $facePhotoPickerItem,
                        matching: .images
                    ) {
                        HStack(spacing: 8) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Choose from Photos")
                                .font(.system(size: 13.5, weight: .semibold))
                            Spacer()
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(AppColors.primaryBlack)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            activeCameraTarget = .face
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "camera")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Take Photo")
                                    .font(.system(size: 13.5, weight: .semibold))
                                Spacer()
                            }
                            .foregroundStyle(AppColors.espressoTitle)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(AppColors.cardBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        Button {
                            if let sampleImg = UIImage(named: "mock_result_2") ?? UIImage(named: "mock_result_1"),
                               let jpeg = sampleImg.jpegData(compressionQuality: 0.85) {
                                selectedFacePhotoData = jpeg
                            }
                        } label: {
                            Text("Use Sample")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AppColors.espressoTitle)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(AppColors.circularButtonBackground)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        if selectedFacePhotoData != nil {
                            Button {
                                selectedFacePhotoData = nil
                            } label: {
                                Text("Clear")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(AppColors.destructiveRed)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AppColors.cardBackground.opacity(0.55))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                    )
            )
        }
    }

    // MARK: - Subviews: Front Profile Body Scan Section

    private var frontBodyScanSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "Front Profile Body Scan",
                subtitle: "Select or capture a front full-body photo for your profile and Image Playground"
            )

            HStack(alignment: .center, spacing: 14) {
                // Thumbnail Preview
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(AppColors.cardBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                        )

                    if isProcessingFrontPhoto {
                        ProgressView()
                            .tint(AppColors.espressoTitle)
                    } else if let data = selectedFrontBodyPhotoData,
                              let uiImage = UIImage(data: data) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .padding(4)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "figure.stand")
                                .font(.system(size: 28))
                                .foregroundStyle(AppColors.mutedCaption.opacity(0.6))
                            Text("No Photo")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(AppColors.mutedCaption)
                        }
                    }
                }
                .frame(width: 96, height: 132)

                // Picker Actions
                VStack(alignment: .leading, spacing: 8) {
                    PhotosPicker(
                        selection: $frontPhotoPickerItem,
                        matching: .images
                    ) {
                        HStack(spacing: 8) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Choose from Photos")
                                .font(.system(size: 13.5, weight: .semibold))
                            Spacer()
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(AppColors.primaryBlack)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            activeCameraTarget = .frontBody
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "camera")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Take Photo")
                                    .font(.system(size: 13.5, weight: .semibold))
                                Spacer()
                            }
                            .foregroundStyle(AppColors.espressoTitle)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(AppColors.cardBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        Button {
                            if let sampleImg = UIImage(named: "mock_result_2") ?? UIImage(named: "mock_result_1"),
                               let png = sampleImg.pngData() {
                                selectedFrontBodyPhotoData = png
                            }
                        } label: {
                            Text("Use Sample")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AppColors.espressoTitle)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(AppColors.circularButtonBackground)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        if selectedFrontBodyPhotoData != nil {
                            Button {
                                selectedFrontBodyPhotoData = nil
                            } label: {
                                Text("Clear")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(AppColors.destructiveRed)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AppColors.cardBackground.opacity(0.55))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                    )
            )
        }
    }

    // MARK: - Subviews: Side Profile Body Scan Section

    private var sideBodyScanSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "Side Profile Body Scan",
                subtitle: "Select or capture a side full-body photo for body analysis and profile preview"
            )

            HStack(alignment: .center, spacing: 14) {
                // Thumbnail Preview
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(AppColors.cardBackground)
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                        )

                    if isProcessingSidePhoto {
                        ProgressView()
                            .tint(AppColors.espressoTitle)
                    } else if let data = selectedSideBodyPhotoData,
                              let uiImage = UIImage(data: data) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .padding(4)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "figure.walk")
                                .font(.system(size: 28))
                                .foregroundStyle(AppColors.mutedCaption.opacity(0.6))
                            Text("No Photo")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(AppColors.mutedCaption)
                        }
                    }
                }
                .frame(width: 96, height: 132)

                // Picker Actions
                VStack(alignment: .leading, spacing: 8) {
                    PhotosPicker(
                        selection: $sidePhotoPickerItem,
                        matching: .images
                    ) {
                        HStack(spacing: 8) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 13, weight: .semibold))
                            Text("Choose from Photos")
                                .font(.system(size: 13.5, weight: .semibold))
                            Spacer()
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(AppColors.primaryBlack)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    if UIImagePickerController.isSourceTypeAvailable(.camera) {
                        Button {
                            activeCameraTarget = .sideBody
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "camera")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("Take Photo")
                                    .font(.system(size: 13.5, weight: .semibold))
                                Spacer()
                            }
                            .foregroundStyle(AppColors.espressoTitle)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(AppColors.cardBackground)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 8) {
                        Button {
                            if let sampleImg = UIImage(named: "mock_result_2") ?? UIImage(named: "mock_result_1"),
                               let jpeg = sampleImg.jpegData(compressionQuality: 0.85) {
                                selectedSideBodyPhotoData = jpeg
                            }
                        } label: {
                            Text("Use Sample")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AppColors.espressoTitle)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(AppColors.circularButtonBackground)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        if selectedSideBodyPhotoData != nil {
                            Button {
                                selectedSideBodyPhotoData = nil
                            } label: {
                                Text("Clear")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(AppColors.destructiveRed)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(AppColors.cardBackground.opacity(0.55))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(AppColors.inputBorder, lineWidth: 1)
                    )
            )
        }
    }

    // MARK: - Logic & Actions
    
    /// Loads values from the persistent SwiftData UserProfile if one already exists.
    private func loadCurrentProfile() {
        if let injected = OutfitGenerationPipeline.injectedLLMResponseJSON {
            pastedLLMJSON = injected
        }
        if let existing = userProfiles.first {
            if let body = existing.bodyType {
                selectedBodyType = body
            }
            if let torso = existing.torsoBalance {
                selectedTorsoBalance = torso
            }
            if let season = existing.colorSeason {
                selectedColorSeason = season
            }
            if let faceData = existing.facePhotoData {
                selectedFacePhotoData = faceData
            }
            if let frontData = existing.frontBodyPhotoData {
                selectedFrontBodyPhotoData = frontData
            }
            if let sideData = existing.sideBodyPhotoData {
                selectedSideBodyPhotoData = sideData
            }
        }
    }

    private func loadPickedFacePhoto(from item: PhotosPickerItem) async {
        defer { facePhotoPickerItem = nil }
        isProcessingFacePhoto = true
        defer { isProcessingFacePhoto = false }

        guard let rawData = try? await item.loadTransferable(type: Data.self) else { return }
        if let encodedData = ReferenceImageEncoder.makeJPEGData(from: rawData) {
            selectedFacePhotoData = encodedData
        } else if let uiImage = UIImage(data: rawData) {
            await processSelectedFaceUIImage(uiImage)
        }
    }

    private func processSelectedFaceUIImage(_ uiImage: UIImage) async {
        isProcessingFacePhoto = true
        let normalized = ImageOrientationHelper.fixOrientation(image: uiImage)
        selectedFacePhotoData = normalized.jpegData(compressionQuality: 0.85)
            ?? normalized.pngData()
        isProcessingFacePhoto = false
    }

    private func loadPickedFrontPhoto(from item: PhotosPickerItem) async {
        defer { frontPhotoPickerItem = nil }
        guard let rawData = try? await item.loadTransferable(type: Data.self),
              let uiImage = UIImage(data: rawData) else { return }
        await processSelectedFrontUIImage(uiImage)
    }

    private func processSelectedFrontUIImage(_ uiImage: UIImage) async {
        isProcessingFrontPhoto = true
        let processedData = await OutfitAttributeMapper.removeBackground(from: uiImage)
            ?? uiImage.jpegData(compressionQuality: 0.88)
            ?? uiImage.pngData()
        selectedFrontBodyPhotoData = processedData
        isProcessingFrontPhoto = false
    }

    private func loadPickedSidePhoto(from item: PhotosPickerItem) async {
        defer { sidePhotoPickerItem = nil }
        isProcessingSidePhoto = true
        defer { isProcessingSidePhoto = false }

        guard let rawData = try? await item.loadTransferable(type: Data.self) else { return }
        if let encodedData = ReferenceImageEncoder.makeJPEGData(from: rawData) {
            selectedSideBodyPhotoData = encodedData
        } else if let uiImage = UIImage(data: rawData) {
            await processSelectedSideUIImage(uiImage)
        }
    }

    private func processSelectedSideUIImage(_ uiImage: UIImage) async {
        isProcessingSidePhoto = true
        let normalized = ImageOrientationHelper.fixOrientation(image: uiImage)
        selectedSideBodyPhotoData = normalized.jpegData(compressionQuality: 0.85)
            ?? normalized.pngData()
        isProcessingSidePhoto = false
    }
    
    /// Generates a snippet showing the exact directives the model will receive.
    private func generatePromptPreview() -> String {
        let sampleOccasion = OccasionItem(title: "Sample Occasion", date: Date())
        let sampleProfile = UserProfile(
            colorSeason: selectedColorSeason,
            bodyType: selectedBodyType,
            torsoBalance: selectedTorsoBalance
        )
        let builder = OutfitPromptBuilder()
        return builder.buildUserPrompt(occasion: sampleOccasion, profile: sampleProfile)
    }
    
    /// Saves the selected attributes into SwiftData `UserProfile`.
    private func handleSave() {
        let trimmedJSON = pastedLLMJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        OutfitGenerationPipeline.injectedLLMResponseJSON = trimmedJSON.isEmpty ? nil : trimmedJSON

        let profile: UserProfile
        if let existing = userProfiles.first {
            profile = existing
        } else {
            profile = UserProfile()
            modelContext.insert(profile)
        }
        
        profile.bodyType = selectedBodyType
        profile.torsoBalance = selectedTorsoBalance
        profile.colorSeason = selectedColorSeason
        profile.facePhotoData = selectedFacePhotoData
        profile.frontBodyPhotoData = selectedFrontBodyPhotoData
        profile.sideBodyPhotoData = selectedSideBodyPhotoData
        if profile.styleVision == nil {
            profile.styleVision = .confident
        }
        
        // Ensure default body measurements exist so hasCompletedProfileSetup is valid
        if profile.measurements == nil {
            profile.measurements = UserProfile.mockSample.measurements
        }
        
        profile.updatedAt = Date()
        
        do {
            try modelContext.save()
            print("✅ [TemporaryProfileFormSheet] Saved Profile: Body=\(selectedBodyType.rawValue), Torso=\(selectedTorsoBalance.rawValue), ColorSeason=\(selectedColorSeason.rawValue), FaceScan=\(selectedFacePhotoData?.count ?? 0) bytes, FrontBodyScan=\(selectedFrontBodyPhotoData?.count ?? 0) bytes, SideBodyScan=\(selectedSideBodyPhotoData?.count ?? 0) bytes")
            
            onSave?(profile)
            
            withAnimation {
                isSavedToastVisible = true
            }
            
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                dismiss()
            }
        } catch {
            print("❌ [TemporaryProfileFormSheet] Failed to save profile: \(error.localizedDescription)")
            dismiss()
        }
    }
}

// MARK: - Native Camera Wrapper for Debug Scan Photos

private struct DebugCameraPicker: UIViewControllerRepresentable {
    var preferredCameraDevice: UIImagePickerController.CameraDevice = .rear
    var onImagePicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        if UIImagePickerController.isCameraDeviceAvailable(preferredCameraDevice) {
            picker.cameraDevice = preferredCameraDevice
        }
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: DebugCameraPicker

        init(parent: DebugCameraPicker) {
            self.parent = parent
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImagePicked(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

// MARK: - Preview

#Preview {
    TemporaryProfileFormSheet()
        .modelContainer(for: [UserProfile.self, OccasionItem.self], inMemory: true)
}
