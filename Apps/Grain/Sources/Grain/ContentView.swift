import SwiftUI
import UniformTypeIdentifiers

private enum P {
  static let app = Color(hex: 0xF9F9F8)
  static let well = Color(hex: 0xEFEFEC)
  static let plate = Color(hex: 0xE4E4E0), ink = Color(hex: 0x17181A)
  static let secondary = Color(hex: 0x4A4A46), muted = Color(hex: 0x78786F)
  static let subtle = Color(hex: 0x93938D), faint = Color(hex: 0xA8A8A2)
  static let border = Color(hex: 0xD9D9D4), divider = Color(hex: 0xECECE9)
  static let fail = Color(hex: 0x8A4A40), failBG = Color(hex: 0xE6D8D5)
}

struct ContentView: View {
  @State private var model = GrainModel()
  @State private var importer = false
  @State private var targeted = false
  @State private var pan = CGSize.zero
  @State private var originalChoiceID: UUID?

  var body: some View {
    ZStack {
      VStack(spacing: 0) {
        toolbar
        workspace
        if !model.images.isEmpty {
          analysisShelf
        }
        if !model.images.isEmpty, model.view != .scores {
          candidateStrip
          statusBar
        }
      }
      .background(P.app)
      .overlay { overlays }
    }
    .preferredColorScheme(.light)
    .foregroundStyle(P.ink)
    .fileImporter(
      isPresented: $importer, allowedContentTypes: [.image], allowsMultipleSelection: true
    ) {
      if case .success(let urls) = $0 { Task { await model.load(urls) } }
    }
    .dropDestination(for: URL.self) { urls, _ in
      guard !model.isBusy else { return false }
      Task { await model.load(urls) }
      return true
    } isTargeted: {
      targeted = $0
    }
    .alert(
      "Grain couldn’t finish",
      isPresented: Binding(
        get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
    ) {
      Button("OK") { model.errorMessage = nil }
    } message: {
      Text(model.errorMessage ?? "Unknown error")
    }
    .sheet(isPresented: originalPickerPresented) {
      OriginalPicker(
        images: model.images,
        currentOriginalID: model.originalID,
        selectedID: originalChoiceID,
        select: { originalChoiceID = $0 },
        cancel: model.original == nil ? nil : { originalChoiceID = nil },
        confirm: confirmOriginalChoice
      )
      .frame(width: 660)
      .interactiveDismissDisabled(model.original == nil)
    }
  }

  private var toolbar: some View {
    HStack(spacing: 10) {
      HStack(spacing: 3) {
        ForEach(ComparisonView.allCases) { view in
          Button(view.rawValue) { model.view = view }.buttonStyle(
            TabStyle(selected: model.view == view)
          ).disabled(
            model.images.isEmpty
              || (view == .scores
                && model.candidates.allSatisfy { $0.researchAnalysis == nil })
          )
        }
      }.padding(3).background(P.well, in: RoundedRectangle(cornerRadius: 9))
      Spacer(minLength: 8)
      HStack(spacing: 3) {
        compact("minus") { zoom(model.zoom / 1.25) }
        Text("\(Int(model.zoom * 100))%").font(.system(size: 11, weight: .medium)).monospacedDigit()
          .frame(width: 46)
        compact("plus") { zoom(model.zoom * 1.25) }
        Button("FIT") { zoom(1) }.buttonStyle(CompactStyle(width: 34)).keyboardShortcut(
          "0", modifiers: [.command])
        Button("1:1") { zoom(2) }.buttonStyle(CompactStyle(width: 34))
      }.disabled(model.images.isEmpty)
      compact("questionmark") { model.showingMethodology.toggle() }
      analysisSettings
      Button("Sample set") { importer = true }.buttonStyle(QuietStyle()).disabled(model.isBusy)
    }
    .padding(.horizontal, 14).frame(height: 44).background(P.app)
    .overlay(alignment: .bottom) { Rectangle().fill(P.divider).frame(height: 1) }
  }

  private var analysisSettings: some View {
    Menu {
      Section("Local analysis pack") {
        ForEach(AnalysisTier.allCases) { tier in
          Button {
            Task { await model.selectAnalysisTier(tier) }
          } label: {
            if model.analysisTier == tier {
              Label("\(tier.title) · \(tier.downloadSize)", systemImage: "checkmark")
            } else {
              Text("\(tier.title) · \(tier.downloadSize)")
            }
          }
        }
      }
    } label: {
      Image(systemName: "gearshape").font(.system(size: 11, weight: .semibold)).frame(
        width: 26, height: 26)
    }
    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    .help("Analysis pack settings")
    .disabled(model.isBusy)
  }

  @ViewBuilder private var workspace: some View {
    if model.images.isEmpty {
      DropZone(targeted: targeted) { importer = true }
    } else if model.view == .scores {
      ScoresView(model: model)
    } else {
      imageWorkspace
    }
  }

  private var imageWorkspace: some View {
    GeometryReader { geometry in
      let plates = visiblePlates
      HStack(spacing: 14) {
        ForEach(plates, id: \.0.id) { image, difference in
          ImagePlate(
            image: image, original: model.original, keeper: image.id == model.keeperID,
            zoom: model.zoom, pan: pan, difference: difference
          )
          .frame(
            width: (geometry.size.width - CGFloat(max(0, plates.count - 1)) * 14)
              / CGFloat(max(1, plates.count))
          )
          .onTapGesture { if image.id != model.originalID { model.keeperID = image.id } }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
      .overlay {
        TrackpadNavigationView(
          zoom: model.zoom,
          onMagnify: { zoom(ImageNavigation.magnified(zoom: model.zoom, by: $0)) },
          onScroll: {
            pan = ImageNavigation.panned(
              from: pan, by: $0, zoom: model.zoom,
              viewport: imageViewport(in: geometry.size, plateCount: plates.count))
          })
      }
      .onChange(of: model.zoom) { _, newZoom in
        pan = ImageNavigation.panned(
          from: pan, by: .zero, zoom: newZoom,
          viewport: imageViewport(in: geometry.size, plateCount: plates.count))
      }
      .overlay(alignment: .topTrailing) {
        if model.view == .flicker {
          Button(model.flickerShowsKeeper ? "KEEPER" : "ORIGINAL") {
            model.flickerShowsKeeper.toggle()
          }
          .buttonStyle(QuietStyle()).padding(12).keyboardShortcut(.space, modifiers: [])
        }
      }
    }
    .padding(14).background(P.well)
  }

  private var visiblePlates: [(LoadedImage, Bool)] {
    switch model.view {
    case .grid: model.images.prefix(3).map { ($0, false) }
    case .pair: [model.original, model.keeper].compactMap { $0 }.map { ($0, false) }
    case .flicker:
      [((model.flickerShowsKeeper ? model.keeper : model.original) ?? model.images[0], false)]
    case .difference:
      ([model.original].compactMap { $0 } + model.candidates.prefix(2)).map {
        ($0, $0.id != model.originalID)
      }
    case .scores: []
    }
  }

  private var candidateStrip: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(model.images) { image in
          CandidateCard(
            image: image, original: image.id == model.originalID,
            keeper: image.id == model.keeperID, recommended: image.id == model.recommendedID,
            passes: model.passes(image), researchSelected: model.analysisTier != nil,
            awaitingOriginal: model.originalID == nil,
            canSetOriginal: !model.isBusy && image.id != model.originalID,
            setOriginal: { originalChoiceID = image.id },
            setKeeper: { if image.id != model.originalID { model.keeperID = image.id } })
        }
      }.padding(.horizontal, 12).padding(.vertical, 8)
    }
    .frame(height: 74).background(Color(hex: 0xF6F6F4))
    .overlay(alignment: .top) { Rectangle().fill(P.divider).frame(height: 1) }
  }

  private func confirmOriginalChoice() {
    guard let id = originalChoiceID else { return }
    originalChoiceID = nil
    Task {
      await model.setOriginal(id)
    }
  }

  private var originalPickerPresented: Binding<Bool> {
    Binding(
      get: { !model.images.isEmpty && (model.original == nil || originalChoiceID != nil) },
      set: { presented in
        if !presented, model.original != nil {
          originalChoiceID = nil
        }
      })
  }

  private var statusBar: some View {
    HStack(spacing: 9) {
      Circle().fill(P.faint).frame(width: 6, height: 6)
      Text(model.status).font(.system(size: 11)).foregroundStyle(P.muted).lineLimit(1)
      Spacer()
      Button("REVIEW TAGS") { model.showingMetadata.toggle() }.buttonStyle(QuietStyle()).disabled(
        model.original == nil)
      Button("Merge metadata") { model.showingTransferConfirmation = true }.buttonStyle(DarkStyle())
        .disabled(!model.canTransfer).keyboardShortcut(.return, modifiers: [.command])
    }
    .padding(.horizontal, 14).frame(height: 44).background(P.app)
    .overlay(alignment: .top) { Rectangle().fill(P.divider).frame(height: 1) }
  }

  @ViewBuilder private var overlays: some View {
    if model.showingMethodology {
      scrim { model.showingMethodology = false }
      MethodologyPanel(thresholds: model.thresholds) { model.showingMethodology = false }.frame(
        maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading
      ).padding(.leading, 54).padding(.top, 104)
    }
    if model.showingMetadata {
      scrim { model.showingMetadata = false }
      MetadataPanel(image: model.original) { model.showingMetadata = false }.frame(
        maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing
      ).padding(.trailing, 54).padding(.bottom, 88)
    }
    if model.showingTransferConfirmation {
      scrim { model.showingTransferConfirmation = false }
      TransferPanel(model: model)
    }
  }

  @ViewBuilder private var analysisShelf: some View {
    if model.analysisTier == nil {
      AnalysisPackPicker { tier in Task { await model.selectAnalysisTier(tier) } }
    } else if let failure = model.runtimePreparationFailure {
      AnalysisFailureBar(
        message: failure, retry: { Task { await model.retryAnalysis() } },
        changePack: model.chooseAnotherAnalysisTier)
    } else if let message = model.runtimePreparationMessage, let tier = model.analysisTier {
      AnalysisProgressBar(
        tier: tier, message: message, progress: model.runtimePreparationProgress)
    }
  }

  private func scrim(_ action: @escaping () -> Void) -> some View {
    Color.black.opacity(0.24).contentShape(Rectangle()).onTapGesture(perform: action)
  }
  private func compact(_ icon: String, action: @escaping () -> Void) -> some View {
    Button(action: action) { Image(systemName: icon).font(.system(size: 10, weight: .semibold)) }
      .buttonStyle(CompactStyle(width: 26))
  }
  private func zoom(_ value: Double) {
    model.zoom = min(ImageNavigation.maximumZoom, max(1, value))
    if model.zoom == 1 {
      pan = .zero
    }
  }

  private func imageViewport(in workspace: CGSize, plateCount: Int) -> CGSize {
    let spacing = CGFloat(max(0, plateCount - 1)) * 14
    return CGSize(
      width: (workspace.width - spacing) / CGFloat(max(1, plateCount)),
      height: max(0, workspace.height - 30))
  }
}

private struct DropZone: View {
  let targeted: Bool
  let choose: () -> Void
  var body: some View {
    Button(action: choose) {
      VStack(spacing: 10) {
        Text("DROP ZONE").font(.system(size: 10, weight: .semibold)).tracking(1.5).foregroundStyle(
          P.subtle)
        Text("Drop the original and its variants").font(.system(size: 16, weight: .semibold))
        Text(
          "Start with the old image that owns the metadata, then add every enhanced output you want to compare."
        ).font(.system(size: 13)).foregroundStyle(P.muted).multilineTextAlignment(.center).frame(
          maxWidth: 340)
      }.frame(maxWidth: .infinity, maxHeight: .infinity).background(
        targeted ? Color.white.opacity(0.8) : Color(hex: 0xF4F4F1)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 10).stroke(
          targeted ? P.ink : Color(hex: 0xD5D5D0), style: StrokeStyle(lineWidth: 1.2, dash: [6, 6])
        ).padding(18)
      }
    }.buttonStyle(.plain)
  }
}

private struct OriginalPicker: View {
  let images: [LoadedImage]
  let currentOriginalID: UUID?
  let selectedID: UUID?
  let select: (UUID) -> Void
  let cancel: (() -> Void)?
  let confirm: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(alignment: .leading, spacing: 4) {
        Text(currentOriginalID == nil ? "Choose the original" : "Change the original")
          .font(.system(size: 18, weight: .semibold))
        Text(
          "Select the old source image that owns the metadata. Analysis starts after you confirm."
        ).font(.system(size: 11)).foregroundStyle(P.muted)
      }

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 12) {
          ForEach(images) { image in
            Button {
              select(image.id)
            } label: {
              VStack(alignment: .leading, spacing: 8) {
                Image(nsImage: image.image).resizable().aspectRatio(contentMode: .fill)
                  .frame(width: 140, height: 140).clipped()
                VStack(alignment: .leading, spacing: 3) {
                  Text(image.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                  Text("\(image.width)×\(image.height)").font(.system(size: 9))
                    .foregroundStyle(P.subtle)
                  Text(
                    image.metadata.count == 0
                      ? "NO TRANSFERABLE TAGS" : "\(image.metadata.count) TRANSFERABLE TAGS"
                  ).font(.system(size: 7, weight: .bold)).tracking(0.5).foregroundStyle(P.muted)
                }.padding(.horizontal, 9).padding(.bottom, 9)
              }
              .frame(width: 140, alignment: .leading).background(Color.white)
              .clipShape(RoundedRectangle(cornerRadius: 8))
              .overlay {
                RoundedRectangle(cornerRadius: 8).stroke(
                  selectedID == image.id ? P.ink : P.border,
                  lineWidth: selectedID == image.id ? 2 : 1)
              }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Use \(image.name) as the original")
            .accessibilityValue(selectedID == image.id ? "Selected" : "Not selected")
          }
        }.padding(.vertical, 2)
      }

      HStack {
        Text(
          selectedID == nil
            ? "Select one image to continue"
            : "Analysis will start only after confirmation"
        ).font(.system(size: 10)).foregroundStyle(P.subtle)
        Spacer()
        if let cancel {
          Button("CANCEL", action: cancel).buttonStyle(QuietStyle())
        }
        Button("USE AS ORIGINAL & ANALYZE", action: confirm).buttonStyle(DarkStyle()).disabled(
          selectedID == nil)
      }
    }
    .padding(20).background(P.app)
  }
}

private struct ImagePlate: View {
  let image: LoadedImage
  let original: LoadedImage?
  let keeper: Bool
  let zoom: Double
  let pan: CGSize
  let difference: Bool
  var body: some View {
    VStack(spacing: 0) {
      GeometryReader { geometry in
        ZStack {
          P.plate
          if difference, let original {
            Image(nsImage: original.image).resizable().aspectRatio(contentMode: .fit)
            Image(nsImage: image.image).resizable().aspectRatio(contentMode: .fit).blendMode(
              .difference)
          } else {
            Image(nsImage: image.image).resizable().aspectRatio(contentMode: .fit)
          }
        }.scaleEffect(zoom).offset(pan).frame(
          width: geometry.size.width, height: geometry.size.height
        ).clipped()
      }
      HStack {
        Text(image.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
        Spacer()
        Text("\(image.width)×\(image.height)").font(.system(size: 10)).foregroundStyle(P.subtle)
      }
      .padding(.horizontal, 10).frame(height: 30).background(P.app)
    }.background(P.plate).clipShape(RoundedRectangle(cornerRadius: 8))
      .overlay {
        RoundedRectangle(cornerRadius: 8).stroke(
          keeper ? P.ink : P.border, lineWidth: keeper ? 2 : 1
        ).shadow(color: keeper ? .black.opacity(0.14) : .clear, radius: 0, x: 3, y: 3)
      }
  }
}

private struct CandidateCard: View {
  let image: LoadedImage
  let original: Bool
  let keeper: Bool
  let recommended: Bool
  let passes: Bool
  let researchSelected: Bool
  let awaitingOriginal: Bool
  let canSetOriginal: Bool
  let setOriginal: () -> Void
  let setKeeper: () -> Void
  var body: some View {
    HStack(spacing: 8) {
      Image(nsImage: image.image).resizable().aspectRatio(contentMode: .fill).frame(
        width: 40, height: 40
      ).clipped().clipShape(RoundedRectangle(cornerRadius: 5))
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 5) {
          Text(image.name).font(.system(size: 10, weight: .semibold)).lineLimit(1)
          Text(verdict).font(.system(size: 8, weight: .bold)).foregroundStyle(
            passes || original ? P.muted : P.fail)
        }
        Text(
          "\(image.width)×\(image.height) · \(ByteCountFormatter.string(fromByteCount: image.byteCount, countStyle: .file))"
        ).font(.system(size: 9)).foregroundStyle(P.subtle)
        if awaitingOriginal {
          Text("AWAITING ORIGINAL · NOT SCORED").font(.system(size: 7, weight: .bold))
            .foregroundStyle(P.faint)
        } else if original {
          Text("REFERENCE · NOT SCORED").font(.system(size: 7, weight: .bold))
            .foregroundStyle(P.faint)
        } else {
          HStack(spacing: 6) {
            bar("CLOSE", closeness)
            bar("LOOKS", appearance)
            bar("OVERALL", overall)
          }
        }
      }
      HStack(spacing: 3) {
        Button("ORIG", action: setOriginal).buttonStyle(MicroStyle(selected: original)).disabled(
          !canSetOriginal)
        Button("KEEP", action: setKeeper).buttonStyle(MicroStyle(selected: keeper)).disabled(
          original)
      }
    }
    .padding(.horizontal, 7).frame(width: 310, height: 56).background(keeper ? Color.white : P.app)
    .clipShape(RoundedRectangle(cornerRadius: 7))
    .overlay {
      RoundedRectangle(cornerRadius: 7).stroke(
        keeper ? P.ink : P.border, lineWidth: keeper ? 1.4 : 1)
    }
  }
  private var verdict: String {
    original
      ? "SOURCE"
      : awaitingOriginal
        ? "WAITING"
        : image.researchAnalysis == nil
          ? (researchSelected ? "MEASURING" : "PREVIEW")
          : !passes
            ? fidelityWarningTitle(image.researchAnalysis?.fidelityWarning)
            : recommended ? "BEST PICK" : "WITHIN GATE"
  }
  private var closeness: Int {
    guard let a = image.researchAnalysis else { return original ? 100 : 0 }
    return ResearchDisplayScore.closeness(a)
  }
  private var appearance: Int { image.researchAnalysis.map(ResearchDisplayScore.appearance) ?? 0 }
  private var overall: Int {
    guard let analysis = image.researchAnalysis else { return original ? 100 : 0 }
    return ResearchDisplayScore.overall(analysis)
  }
  private func bar(_ label: String, _ value: Int) -> some View {
    VStack(spacing: 1) {
      HStack(spacing: 2) {
        Text(label).font(.system(size: 6, weight: .bold)).foregroundStyle(P.faint)
        Spacer(minLength: 0)
        Text("\(value)").font(.system(size: 6, weight: .semibold)).foregroundStyle(P.subtle)
          .monospacedDigit()
      }
      GeometryReader { g in
        ZStack(alignment: .leading) {
          Capsule().fill(P.border)
          Capsule().fill(P.ink).frame(width: g.size.width * CGFloat(value) / 100)
        }
      }.frame(height: 3)
    }
    .frame(width: 44, height: 10)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(label) index \(value)")
  }
}

private struct ScoresView: View {
  @Bindable var model: GrainModel
  @State private var metricsExpanded = false

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .firstTextBaseline) {
        Text(headline).font(.system(size: 18, weight: .semibold))
        Spacer()
        Text("indices · overall = harmonic 40% Looks / 60% How Close").font(.system(size: 10))
          .foregroundStyle(P.subtle)
      }
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 12) {
          ForEach(model.candidates) { image in
            ScoreCard(
              image: image, passes: model.passes(image),
              recommended: image.id == model.recommendedID, keeper: image.id == model.keeperID,
              metricsExpanded: $metricsExpanded
            ) { model.keeperID = image.id }
          }
        }
      }
      Text(
        "All displayed values are uncalibrated indices, not percentages. Overall is a harmonic 40% Looks / 60% How Close score; the fidelity gate always runs first and cannot be bypassed. Thresholds must be calibrated against blinded human judgments for your image collection."
      ).font(.system(size: 10)).foregroundStyle(P.subtle)
      Spacer(minLength: 0)
    }.padding(20).background(P.well)
  }
  private var headline: String {
    if model.isBusy { return "Measuring candidates…" }
    if let id = model.recommendedID, let winner = model.images.first(where: { $0.id == id }) {
      return "Best under the fidelity gate: \(winner.name)"
    }
    return "No candidate passes the fidelity gate"
  }
}

private struct ScoreCard: View {
  let image: LoadedImage
  let passes: Bool
  let recommended: Bool
  let keeper: Bool
  @Binding var metricsExpanded: Bool
  let keep: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack(spacing: 10) {
        Image(nsImage: image.image).resizable().aspectRatio(contentMode: .fill).frame(
          width: 46, height: 46
        ).clipped().clipShape(RoundedRectangle(cornerRadius: 6))
        VStack(alignment: .leading, spacing: 3) {
          Text(image.name).font(.system(size: 12, weight: .semibold)).lineLimit(1)
          Text("\(image.width)×\(image.height)").font(.system(size: 10)).foregroundStyle(P.subtle)
        }
        Spacer()
        Text(badge).font(.system(size: 9, weight: .bold)).foregroundStyle(passes ? P.ink : P.fail)
          .padding(.horizontal, 7).padding(.vertical, 4).background(passes ? P.well : P.failBG)
          .clipShape(RoundedRectangle(cornerRadius: 4))
      }
      HStack(spacing: 24) {
        score("HOW CLOSE", closeness)
        score("LOOKS", appearance)
        score("OVERALL", overall)
      }
      Text(explanation).font(.system(size: 11)).foregroundStyle(P.muted).fixedSize(
        horizontal: false, vertical: true)
      if metricsExpanded, let analysis = image.researchAnalysis {
        ScoreMetricDetails(analysis: analysis)
          .transition(.opacity.combined(with: .move(edge: .top)))
      }
      HStack {
        Button {
          withAnimation(.easeInOut(duration: 0.18)) { metricsExpanded.toggle() }
        } label: {
          HStack(spacing: 5) {
            Image(systemName: metricsExpanded ? "minus" : "plus")
            Text(metricsExpanded ? "HIDE METRICS" : "COMPARE METRICS")
          }
        }
        .buttonStyle(ScoreDisclosureStyle())
        .disabled(image.researchAnalysis == nil)
        .accessibilityLabel(
          metricsExpanded
            ? "Hide metrics for all candidates" : "Compare metrics for all candidates")
        Spacer()
        Button(keeper ? "KEEPING" : "KEEP THIS", action: keep).buttonStyle(DarkStyle()).disabled(
          keeper)
      }
    }
    .padding(16).frame(width: 420, alignment: .leading).background(Color.white).clipShape(
      RoundedRectangle(cornerRadius: 9)
    )
    .overlay {
      RoundedRectangle(cornerRadius: 9).stroke(
        recommended ? P.ink : P.border, lineWidth: recommended ? 1.5 : 1)
    }
  }
  private var badge: String {
    !passes
      ? fidelityWarningTitle(image.researchAnalysis?.fidelityWarning)
      : recommended ? "BEST PICK" : "WITHIN GATE"
  }
  private var explanation: String {
    !passes
      ? fidelityWarningExplanation(image.researchAnalysis?.fidelityWarning)
      : recommended
        ? "Within the fidelity gate and strongest on the combined Looks + How Close index."
        : "Within the fidelity gate, but another candidate scores higher on the combined index."
  }
  private var closeness: Int { image.researchAnalysis.map(ResearchDisplayScore.closeness) ?? 0 }
  private var appearance: Int { image.researchAnalysis.map(ResearchDisplayScore.appearance) ?? 0 }
  private var overall: Int { image.researchAnalysis.map(ResearchDisplayScore.overall) ?? 0 }
  private func score(_ label: String, _ value: Int) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        Text("\(value)").font(.system(size: 28, weight: .medium)).monospacedDigit()
        VStack(alignment: .leading, spacing: 1) {
          Text(label).font(.system(size: 9, weight: .bold)).foregroundStyle(P.subtle)
          Text("INDEX").font(.system(size: 7, weight: .semibold)).foregroundStyle(P.faint)
        }
      }
      GeometryReader { g in
        ZStack(alignment: .leading) {
          Capsule().fill(P.border)
          Capsule().fill(P.ink).frame(width: g.size.width * CGFloat(value) / 100)
        }
      }.frame(height: 4)
    }.frame(maxWidth: .infinity)
  }
}

private struct ScoreMetricDetails: View {
  let analysis: ResearchAnalysisCandidateResult

  var body: some View {
    VStack(spacing: 0) {
      metric("ROUND-TRIP DISTS", value(analysis.roundTripDists, digits: 3), note: "lower")
      metric("WORST PATCH P95", value(analysis.worstPatchDists, digits: 3), note: "lower")
      metric("LPIPS-ALEXNET", value(analysis.lpips, digits: 3), note: "lower")
      metric("DREAMSIM", value(analysis.dreamsim, digits: 3), note: "lower")
      metric("ADAFACE", analysis.adaface.map { value($0, digits: 3) } ?? "—", note: "higher")
      metric("ID-SIM", value(analysis.idSim, digits: 3), note: "lower")
      metric(
        "FACES MATCHED",
        analysis.faceCheckPerformed
          ? "\(analysis.facesMatched) / \(analysis.originalFaceCount)" : "—",
        note: analysis.faceCheckPerformed
          ? "candidate \(analysis.candidateFaceCount)" : "not in pack")
      metric("TOPIQ-NR", value(analysis.topiq, digits: 3), note: "higher")
      metric("MUSIQ", value(analysis.musiq, digits: 1), note: "higher")
      metric("CLIP-IQA", value(analysis.clipiqa, digits: 3), note: "higher", divider: false)
    }
    .background(P.app.opacity(0.72), in: RoundedRectangle(cornerRadius: 7))
    .overlay { RoundedRectangle(cornerRadius: 7).stroke(P.divider) }
  }

  private func metric(_ label: String, _ metricValue: String, note: String, divider: Bool = true)
    -> some View
  {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(label).font(.system(size: 9, weight: .semibold)).foregroundStyle(P.muted)
      Spacer(minLength: 6)
      Text(metricValue).font(.system(size: 12, weight: .medium)).monospacedDigit()
      Text(note).font(.system(size: 8)).foregroundStyle(P.subtle).frame(
        width: 70, alignment: .trailing)
    }
    .frame(height: 30)
    .padding(.horizontal, 10)
    .overlay(alignment: .bottom) {
      if divider { Rectangle().fill(P.divider).frame(height: 1) }
    }
  }

  private func value(_ value: Double?, digits: Int) -> String {
    value?.formatted(.number.precision(.fractionLength(digits))) ?? "—"
  }
}

private struct ScoreDisclosureStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 9, weight: .semibold))
      .foregroundStyle(P.muted)
      .padding(.vertical, 6)
      .contentShape(Rectangle())
      .opacity(configuration.isPressed ? 0.55 : 1)
  }
}

private struct MethodologyPanel: View {
  let thresholds: FidelityThresholds
  let close: () -> Void
  var body: some View {
    grainPanel {
      panelHeader("HOW GRAIN MEASURES", close)
      Text("Fidelity gate, then combined ranking").font(.system(size: 15, weight: .semibold))
      note(
        "1. Fixed re-degradation",
        "Every candidate is transformed into the original’s view with the same operation.")
      note(
        "2. Whole image + worst region",
        "Round-trip DISTS and the 95th-percentile patch keep a small invention from being averaged away."
      )
      note(
        "3. Gate before ranking",
        "Only candidates inside the fidelity gate can rank. Overall is a harmonic index: 40% Looks and 60% How Close; it never bypasses the gate."
      )
      Rectangle().fill(P.divider).frame(height: 1)
      Text(
        "LPIPS-AlexNet · DISTS · DreamSim · AdaFace when a face is found · TOPIQ-NR · MUSIQ · CLIP-IQA"
      ).font(
        .system(size: 10)
      ).foregroundStyle(P.muted)
      Text(
        "FAST GATE  close index ≥ 55 · aspect + face checks   FULL ALSO  DISTS mean ≤ \(thresholds.meanDistance.formatted(.number.precision(.fractionLength(2)))) · patch ≤ \(thresholds.worstPatchDistance.formatted(.number.precision(.fractionLength(2))))"
      ).font(.system(size: 9, weight: .semibold)).foregroundStyle(P.subtle)
    }.frame(width: 410)
  }
  private func note(_ title: String, _ detail: String) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title).font(.system(size: 11, weight: .semibold))
      Text(detail).font(.system(size: 10)).foregroundStyle(P.muted)
    }
  }
}

private func fidelityWarningTitle(_ code: String?) -> String {
  switch code {
  case "aspect_mismatch": "ASPECT DRIFT"
  case "face_count_mismatch": "FACE COUNT DRIFT"
  case "face_check_failed", "face_model_unavailable": "FACE CHECK FAILED"
  case "content_drift": "CONTENT DRIFT"
  case "close_score_unavailable", "deep_audit_unavailable": "METRICS UNAVAILABLE"
  default: "REVIEW"
  }
}

private func fidelityWarningExplanation(_ code: String?) -> String {
  switch code {
  case "aspect_mismatch":
    "The candidate changed the image shape or crop. Review it before keeping; Overall cannot override this gate."
  case "face_count_mismatch":
    "One or more faces were added, removed, or could not be matched. The weakest-person group check failed closed."
  case "face_check_failed", "face_model_unavailable":
    "The selected pack could not complete its face-identity check, so Grain will not recommend this candidate."
  case "content_drift":
    "How Close is below the current uncalibrated screening gate. Review the image and raw metrics; this is not proof of invention."
  case "close_score_unavailable", "deep_audit_unavailable":
    "A required fidelity measurement is unavailable, so Grain will not recommend this candidate."
  default:
    "Outside the current fidelity gate. Review the raw metrics and image; this is not proof of invention."
  }
}

private struct MetadataPanel: View {
  let image: LoadedImage?
  let close: () -> Void
  var body: some View {
    grainPanel {
      panelHeader("METADATA FROM ORIGINAL", close)
      Text(image?.name ?? "No original").font(.system(size: 14, weight: .semibold)).lineLimit(1)
      Rectangle().fill(P.divider).frame(height: 1)
      if let image, !image.metadata.fields.isEmpty {
        ScrollView {
          Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
            ForEach(image.metadata.fields) { field in
              GridRow {
                Text(field.label).foregroundStyle(P.subtle)
                Text(field.value).textSelection(.enabled)
              }
            }
          }.font(.system(size: 10))
        }
      } else {
        Text("No descriptive metadata found.").font(.system(size: 11)).foregroundStyle(P.muted)
      }
      Rectangle().fill(P.divider).frame(height: 1)
      Text(
        "Capture and descriptive tags move. The keeper retains its pixels, dimensions, color profile, and orientation."
      ).font(.system(size: 10)).foregroundStyle(P.muted)
    }.frame(width: 390, height: 420)
  }
}

private struct TransferPanel: View {
  @Bindable var model: GrainModel
  var body: some View {
    grainPanel {
      panelHeader("CONFIRM TRANSFER") { model.showingTransferConfirmation = false }
      Text("Copy the original’s metadata into the keeper").font(
        .system(size: 17, weight: .semibold))
      HStack(spacing: 12) {
        file(model.original, "FROM")
        Image(systemName: "arrow.right").foregroundStyle(P.subtle)
        file(model.keeper, "INTO")
      }
      Text(
        "Grain writes a new file. Both source files remain untouched; the keeper’s image data and technical color fields remain its own."
      ).font(.system(size: 11)).foregroundStyle(P.muted)
      HStack {
        Spacer()
        Button("CANCEL") { model.showingTransferConfirmation = false }.buttonStyle(QuietStyle())
        Button("CHOOSE DESTINATION") {
          model.showingTransferConfirmation = false
          model.transferMetadata()
        }.buttonStyle(DarkStyle())
      }
    }.frame(width: 590)
  }
  private func file(_ image: LoadedImage?, _ label: String) -> some View {
    HStack(spacing: 9) {
      if let image {
        Image(nsImage: image.image).resizable().aspectRatio(contentMode: .fill).frame(
          width: 66, height: 66
        ).clipped().clipShape(RoundedRectangle(cornerRadius: 6))
        VStack(alignment: .leading, spacing: 3) {
          Text(label).font(.system(size: 8, weight: .bold)).foregroundStyle(P.subtle)
          Text(image.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
          Text("\(image.width)×\(image.height) · \(image.metadata.count) tags").font(
            .system(size: 9)
          ).foregroundStyle(P.subtle)
        }
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct AnalysisPackPicker: View {
  let choose: (AnalysisTier) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline) {
        Text("CHOOSE LOCAL ANALYSIS PACK").font(.system(size: 9, weight: .bold)).tracking(1.1)
        Spacer()
        Text("Nothing downloads until you choose")
          .font(.system(size: 9)).foregroundStyle(P.subtle)
      }
      HStack(spacing: 9) {
        ForEach(AnalysisTier.allCases) { tier in
          Button {
            choose(tier)
          } label: {
            VStack(alignment: .leading, spacing: 5) {
              HStack {
                Text(tier.title).font(.system(size: 12, weight: .semibold))
                Spacer()
                if tier == .balanced {
                  Text("RECOMMENDED").font(.system(size: 7, weight: .bold)).tracking(0.7)
                    .padding(.horizontal, 5).padding(.vertical, 3).background(P.ink)
                    .foregroundStyle(Color.white).clipShape(RoundedRectangle(cornerRadius: 3))
                }
              }
              Text(tier.downloadSize).font(.system(size: 18, weight: .medium)).monospacedDigit()
              Text(tier.summary).font(.system(size: 9)).foregroundStyle(P.muted).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay { RoundedRectangle(cornerRadius: 7).stroke(P.border) }
          }.buttonStyle(.plain)
        }
      }
    }
    .padding(.horizontal, 14).padding(.vertical, 10).background(Color(hex: 0xF6F6F4))
    .overlay(alignment: .top) { Rectangle().fill(P.divider).frame(height: 1) }
  }
}

private struct AnalysisProgressBar: View {
  let tier: AnalysisTier
  let message: String
  let progress: Double

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 7) {
          Text("\(tier.shortTitle.uppercased()) PACK").font(.system(size: 8, weight: .bold))
            .tracking(
              0.8)
          Text(message).font(.system(size: 11, weight: .semibold)).lineLimit(1)
        }
        ProgressView(value: progress, total: 1).progressViewStyle(.linear).tint(P.ink)
      }
      Text("\(Int((progress * 100).rounded()))%")
        .font(.system(size: 12, weight: .semibold)).monospacedDigit().frame(width: 38)
      Text("Keep comparing while this runs").font(.system(size: 9)).foregroundStyle(P.subtle)
    }
    .padding(.horizontal, 14).frame(height: 52).background(Color(hex: 0xF6F6F4))
    .overlay(alignment: .top) { Rectangle().fill(P.divider).frame(height: 1) }
  }
}

private struct AnalysisFailureBar: View {
  let message: String
  let retry: () -> Void
  let changePack: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "exclamationmark.circle").foregroundStyle(P.fail)
      VStack(alignment: .leading, spacing: 2) {
        Text("LOCAL ANALYSIS PAUSED").font(.system(size: 8, weight: .bold)).tracking(0.8)
          .foregroundStyle(P.fail)
        Text(message).font(.system(size: 10)).foregroundStyle(P.muted).lineLimit(2)
      }
      Spacer()
      Button("CHOOSE ANOTHER PACK", action: changePack).buttonStyle(QuietStyle())
      Button("TRY AGAIN", action: retry).buttonStyle(DarkStyle())
    }
    .padding(.horizontal, 14).frame(minHeight: 58).background(P.failBG.opacity(0.45))
    .overlay(alignment: .top) { Rectangle().fill(P.divider).frame(height: 1) }
  }
}

private func grainPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
  VStack(alignment: .leading, spacing: 13, content: content).padding(18).background(P.app)
    .clipShape(RoundedRectangle(cornerRadius: 10)).overlay {
      RoundedRectangle(cornerRadius: 10).stroke(P.border)
    }.shadow(color: .black.opacity(0.16), radius: 22, y: 9)
}

private func panelHeader(_ title: String, _ close: (() -> Void)? = nil) -> some View {
  HStack {
    Text(title).font(.system(size: 9, weight: .bold)).tracking(1.1).foregroundStyle(P.subtle)
    Spacer()
    if let close {
      Button(action: close) { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
        .buttonStyle(CompactStyle(width: 24))
    }
  }
}

private struct TabStyle: ButtonStyle {
  let selected: Bool
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 11, weight: selected ? .semibold : .regular))
      .foregroundStyle(selected ? P.ink : P.muted).padding(.horizontal, 11).padding(.vertical, 5)
      .background(selected ? Color.white : Color.clear).clipShape(RoundedRectangle(cornerRadius: 7))
      .shadow(color: selected ? .black.opacity(0.08) : .clear, radius: 2, y: 1).opacity(
        configuration.isPressed ? 0.7 : 1)
  }
}
private struct CompactStyle: ButtonStyle {
  let width: CGFloat
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 9, weight: .semibold)).foregroundStyle(P.secondary)
      .frame(width: width, height: 26).background(configuration.isPressed ? P.border : P.app)
      .clipShape(RoundedRectangle(cornerRadius: 6)).overlay {
        RoundedRectangle(cornerRadius: 6).stroke(P.border)
      }
  }
}
private struct QuietStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 10, weight: .semibold)).foregroundStyle(P.secondary)
      .padding(.horizontal, 10).frame(height: 28).background(
        configuration.isPressed ? P.border : P.app
      ).clipShape(RoundedRectangle(cornerRadius: 7)).overlay {
        RoundedRectangle(cornerRadius: 7).stroke(P.border)
      }
  }
}
private struct DarkStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.white)
      .padding(.horizontal, 12).frame(height: 28).background(
        P.ink.opacity(configuration.isPressed ? 0.76 : 1)
      ).clipShape(RoundedRectangle(cornerRadius: 7))
  }
}
private struct MicroStyle: ButtonStyle {
  let selected: Bool
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.system(size: 7, weight: .bold)).foregroundStyle(
      selected ? Color.white : P.muted
    ).frame(width: 31, height: 20).background(selected ? P.ink : P.well).clipShape(
      RoundedRectangle(cornerRadius: 4)
    ).opacity(configuration.isPressed ? 0.7 : 1)
  }
}

extension Color {
  fileprivate init(hex: UInt32) {
    self.init(
      red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255)
  }
}

#Preview { ContentView().frame(width: 1180, height: 800) }
