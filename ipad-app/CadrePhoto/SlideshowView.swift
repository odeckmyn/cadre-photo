import SwiftUI

struct SlideshowView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var cache: DailyCache
    /// True during the night hours: the photos stop changing.
    var paused = false

    @State private var order: [CachedPhoto] = []
    @State private var index = 0
    /// Photos on screen (2 when two are side by side).
    @State private var shown = 1
    @State private var slide: Slide?
    /// 1 forward, -1 backward: the side a sliding photo comes from.
    @State private var direction = 1
    @State private var screen: CGSize = .zero
    @State private var showControls = false
    @State private var showSettings = false
    /// Changed on every photo change, which restarts the timer.
    @State private var timerToken = UUID()
    /// Bumped on every change, so a slow load cannot replace a newer photo.
    @State private var loadToken = 0

    var body: some View {
        ZStack {
            if let slide {
                SlideView(slide: slide, framing: settings.framing, kenBurns: settings.kenBurns,
                          showPlace: settings.showPlace, showDate: settings.showDate,
                          duration: settings.interval + transitionDuration)
                    .id(slide.id)
                    .transition(transition)
                    // Newest on top. Without an explicit zIndex, SwiftUI draws a leaving view
                    // under its siblings, so the old photo vanished at once instead of fading.
                    .zIndex(Double(slide.sequence))
            } else {
                StatusView(showSettings: $showSettings)
            }

            if showControls {
                ControlsOverlay(
                    position: order.isEmpty ? nil : (index + 1, order.count),
                    previous: { step(-1) },
                    next: { step(1) },
                    openSettings: { showSettings = true }
                )
                .transition(.opacity)
                .zIndex(.greatestFiniteMagnitude)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .ignoresSafeArea()
        .onGeometryChange(for: CGSize.self, of: { $0.size }, action: { screen = $0 })
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeInOut(duration: 0.25)) { showControls.toggle() } }
        .gesture(
            DragGesture(minimumDistance: 40).onEnded { drag in
                step(drag.translation.width < 0 ? 1 : -1)
            }
        )
        .task(id: timerToken) {
            try? await Task.sleep(for: .seconds(settings.interval))
            guard !Task.isCancelled, !paused else { return }
            step(1)
        }
        .onAppear(perform: reshuffle)
        .onChange(of: cache.photos) { _, _ in reshuffle() }
        .onChange(of: settings.interval) { _, _ in timerToken = UUID() }
        // The iPad turned: pairs depend on the orientation, so lay the current photo out again.
        .onChange(of: screen.width > screen.height) { _, _ in show() }
        // Morning: a new photo straight away, then the usual rhythm.
        .onChange(of: paused) { _, paused in if !paused { step(1) } }
        .onChange(of: settings.folderBookmark) { _, _ in
            Task { await cache.refreshIfNeeded(settings: settings, force: true) }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .onAppear {
            if settings.folderBookmark == nil { showSettings = true }
        }
        #if DEBUG
        .task {
            guard UserDefaults.standard.bool(forKey: "demoSettings") else { return }
            try? await Task.sleep(for: .seconds(3))
            showSettings = true
        }
        #endif
    }

    // MARK: - Transitions

    private var transitionDuration: Double { settings.transition == .slide ? 1.1 : 2.2 }

    /// The new photo fades in over the old one, which stays opaque underneath (fading both
    /// would darken the middle of the transition). The old one leaves with an animatable but
    /// invisible change, so it stays on screen until the new one covers it.
    private var transition: AnyTransition {
        switch settings.transition {
        case .fade:
            .asymmetric(insertion: .opacity, removal: .scale(scale: 1.0001))
        case .zoom:
            // The old photo keeps growing under the new one, as if the frame moved through it.
            .asymmetric(insertion: .opacity, removal: .scale(scale: 1.12))
        case .slide:
            .asymmetric(insertion: .move(edge: direction > 0 ? .trailing : .leading),
                        removal: .move(edge: direction > 0 ? .leading : .trailing))
        }
    }

    // MARK: - Order

    private func reshuffle() {
        order = cache.photos.shuffled()
        index = 0
        show()
    }

    private func step(_ delta: Int) {
        guard !order.isEmpty else { return }
        direction = delta >= 0 ? 1 : -1
        if delta >= 0 {
            index += shown
            if index >= order.count {
                // One full round done: new random order, avoiding an immediate repeat.
                let last = order[order.count - 1]
                order.shuffle()
                if order.count > 1, order[0] == last { order.swapAt(0, order.count - 1) }
                index = 0
            }
        } else {
            index -= 1
            if index < 0 { index = order.count - 1 }
            // Back onto the second photo of a pair: show the pair again.
            if index > 0, wantsPair(order[index]), wantsPair(order[index - 1]) { index -= 1 }
        }
        show()
    }

    /// A photo the other way round from the screen (portrait on a landscape screen) is
    /// shown next to another such photo rather than alone with wide margins.
    private func wantsPair(_ photo: CachedPhoto) -> Bool {
        guard settings.framing != .fit, screen.width > 0, let aspect = photo.aspect else { return false }
        return screen.width > screen.height ? aspect < 0.9 : aspect > 1.1
    }

    private func show() {
        timerToken = UUID()
        guard order.indices.contains(index) else {
            withAnimation { slide = nil }
            return
        }
        var picked = [order[index]]
        if wantsPair(order[index]),
           let partner = order.indices.dropFirst(index + 1).first(where: { wantsPair(order[$0]) }) {
            order.swapAt(index + 1, partner)
            picked.append(order[index + 1])
        }
        shown = picked.count
        let items = picked.compactMap { photo in cache.url(for: photo).map { (photo, $0) } }
        guard !items.isEmpty else {
            withAnimation { slide = nil }
            return
        }
        loadToken += 1
        let token = loadToken
        let animation = Animation.easeInOut(duration: transitionDuration)
        Task {
            guard let loaded = await Slide.load(items, sequence: token), token == loadToken else { return }
            withAnimation(animation) { slide = loaded }
        }
    }
}

// MARK: - Slide

struct Panel: Identifiable {
    let photo: CachedPhoto
    let image: UIImage
    /// Tiny copy, blurred behind a photo that does not fill its space.
    let backdrop: UIImage?
    var id: String { photo.id }
}

/// What is on screen: one photo, or two side by side.
struct Slide: Identifiable {
    let id = UUID()
    let panels: [Panel]
    /// Increases with every slide: newer slides are drawn on top.
    let sequence: Int

    static func load(_ items: [(CachedPhoto, URL)], sequence: Int) async -> Slide? {
        await Task.detached(priority: .userInitiated) {
            let panels = items.compactMap { photo, url -> Panel? in
                guard let image = UIImage(contentsOfFile: url.path) else { return nil }
                let ratio = image.size.height / max(image.size.width, 1)
                return Panel(photo: photo,
                             image: image.preparingForDisplay() ?? image,
                             backdrop: image.preparingThumbnail(of: CGSize(width: 48, height: 48 * ratio)))
            }
            return panels.isEmpty ? nil : Slide(panels: panels, sequence: sequence)
        }.value
    }
}

private struct SlideView: View {
    let slide: Slide
    let framing: Framing
    let kenBurns: Bool
    let showPlace: Bool
    let showDate: Bool
    let duration: Double

    var body: some View {
        GeometryReader { geo in
            let count = CGFloat(slide.panels.count)
            let sideBySide = geo.size.width >= geo.size.height
            let gap: CGFloat = count > 1 ? 4 : 0
            let box = sideBySide
                ? CGSize(width: (geo.size.width - gap * (count - 1)) / count, height: geo.size.height)
                : CGSize(width: geo.size.width, height: (geo.size.height - gap * (count - 1)) / count)
            let layout = sideBySide ? AnyLayout(HStackLayout(spacing: gap)) : AnyLayout(VStackLayout(spacing: gap))
            layout {
                ForEach(slide.panels) { panel in
                    PanelView(panel: panel, size: box, fill: fills(panel, box), kenBurns: kenBurns,
                              duration: duration, compact: count > 1,
                              place: showPlace ? panel.photo.place : nil,
                              date: showDate ? panel.photo.date : nil)
                }
            }
        }
        .background(Color.black)
    }

    private func fills(_ panel: Panel, _ box: CGSize) -> Bool {
        switch framing {
        case .fill: return true
        case .fit: return false
        case .auto:
            // Fill when at most about a quarter of the photo is cropped.
            let photo = panel.image.size.width / max(panel.image.size.height, 1)
            let space = box.width / max(box.height, 1)
            return min(photo / space, space / photo) >= 0.74
        }
    }
}

private struct PanelView: View {
    let panel: Panel
    let size: CGSize
    let fill: Bool
    let kenBurns: Bool
    let duration: Double
    let compact: Bool
    let place: String?
    let date: Date?

    @State private var zoomed = false
    /// Half the photos zoom in, the other half zoom out.
    @State private var zoomIn = Bool.random()

    var body: some View {
        let focus = panel.photo.focus ?? Focus(x: 0.5, y: 0.5)
        let image = panel.image.size
        let scale = fill
            ? max(size.width / image.width, size.height / image.height)
            : min(size.width / image.width, size.height / image.height)
        let shown = CGSize(width: image.width * scale, height: image.height * scale)
        // Cropped photos are shifted to bring the faces as close to the centre as the edges allow.
        let offset = CGSize(width: centring(focus.x, shown.width, size.width),
                            height: centring(focus.y, shown.height, size.height))
        let zoom: CGFloat = kenBurns ? (zoomed == zoomIn ? 1.1 : 1.0) : 1.0

        ZStack {
            if !fill {
                Image(uiImage: panel.backdrop ?? panel.image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    // Opaque: no faded edges.
                    .blur(radius: 40, opaque: true)
                    .saturation(1.3)
                    .overlay(Color.black.opacity(0.35))
            }
            Image(uiImage: panel.image)
                .resizable()
                .frame(width: shown.width, height: shown.height)
                .scaleEffect(zoom, anchor: UnitPoint(x: focus.x, y: focus.y))
                .offset(offset)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .overlay(alignment: .bottomLeading) {
            if place != nil || date != nil {
                CaptionView(place: place, date: date, compact: compact)
            }
        }
        .onAppear {
            guard kenBurns else { return }
            withAnimation(.linear(duration: duration)) { zoomed = true }
        }
    }

    /// Offset from the centred position that puts `focus` (0…1) mid-space, within the photo's edges.
    private func centring(_ focus: Double, _ length: CGFloat, _ space: CGFloat) -> CGFloat {
        let overflow = max(length - space, 0) / 2
        return min(max((0.5 - focus) * length, -overflow), overflow)
    }
}

private struct CaptionView: View {
    let place: String?
    let date: Date?
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            if let place {
                Text(place)
                    .font(.system(size: compact ? 21 : 27, weight: .semibold))
            }
            if let date {
                Text(date.formatted(.dateTime.day().month(.wide).year()))
                    .font(.system(size: compact ? 15 : 18, weight: .regular))
                    .opacity(0.85)
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.5), radius: 8, y: 1)
        .lineLimit(1)
        .padding(.horizontal, compact ? 26 : 40)
        .padding(.bottom, compact ? 24 : 34)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottom) {
            // Soft shade at the bottom so white text reads on light photos.
            LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                .frame(height: compact ? 130 : 170)
        }
        .allowsHitTesting(false)
    }
}

private struct StatusView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var cache: DailyCache
    @Binding var showSettings: Bool

    var body: some View {
        VStack(spacing: 20) {
            if settings.folderBookmark == nil {
                Text("Choisissez un dossier de photos pour commencer.")
                Button("Réglages") { showSettings = true }
                    .buttonStyle(.borderedProminent)
            } else if cache.isRefreshing {
                ProgressView(value: Double(cache.progressDone), total: Double(max(cache.progressTotal, 1)))
                    .frame(width: 320)
                Text("Récupération des photos… \(cache.progressDone)/\(cache.progressTotal)")
            } else if let error = cache.lastError {
                Text(error).multilineTextAlignment(.center)
                Button("Réessayer") {
                    Task { await cache.refreshIfNeeded(settings: settings, force: true) }
                }
                .buttonStyle(.borderedProminent)
            } else {
                ProgressView()
            }
        }
        .foregroundStyle(.white)
        .padding()
    }
}

private struct ControlsOverlay: View {
    let position: (Int, Int)?
    let previous: () -> Void
    let next: () -> Void
    let openSettings: () -> Void

    var body: some View {
        VStack {
            HStack {
                if let position {
                    Text("Photo \(position.0) sur \(position.1)")
                        .font(.headline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                Spacer()
                Button(action: openSettings) {
                    Image(systemName: "gearshape.fill")
                        .font(.title2)
                        .padding(14)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Réglages")
            }
            Spacer()
            HStack(spacing: 40) {
                Button(action: previous) {
                    Image(systemName: "chevron.left").font(.title).padding(18)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Photo précédente")
                Button(action: next) {
                    Image(systemName: "chevron.right").font(.title).padding(18)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .accessibilityLabel("Photo suivante")
            }
        }
        .foregroundStyle(.white)
        .padding(32)
    }
}
