import SwiftUI
import Combine

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var purchases: Purchases
    @State private var showGallery = false
    @State private var showSettings = false
    @State private var showSplash = true

    var body: some View {
        GeometryReader { geo in
            let portrait = geo.size.height > geo.size.width
            ZStack {
                Color.black.ignoresSafeArea()

                if model.cameraReady {
                    CameraPreview(session: model.camera.session, rotationAngle: model.captureAngle)
                        .ignoresSafeArea()
                }
                if model.showSkeleton {
                    OverlayView(stats: model.stats).ignoresSafeArea().allowsHitTesting(false)
                }
                if model.flash {
                    Color.white.opacity(0.35).ignoresSafeArea().allowsHitTesting(false)
                }

                if portrait {
                    portraitLayout
                } else {
                    landscapeLayout
                }

                if showSplash {
                    SplashView(portrait: portrait) {
                        withAnimation(.easeInOut(duration: 0.35)) { showSplash = false }
                    }
                    .transition(.opacity)
                    .zIndex(10)
                }

                if model.cameraDenied {
                    Text("Permita o acesso à câmera em Ajustes > Smashot.")
                        .padding()
                        .background(.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .onChange(of: portrait) { _, _ in model.updateOrientation() }
            .onChange(of: geo.size) { _, _ in model.updateOrientation() }
        }
        .onAppear { model.start() }
        // Se a análise parar de atualizar, limpa o esqueleto em vez de deixá-lo congelado.
        .onReceive(Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()) { _ in
            let st = model.stats
            if (st.breakdown.hasSubject || !st.joints.isEmpty) && Date().timeIntervalSince(st.updated) > 0.8 {
                model.stats = LiveStats()
            }
        }
        .sheet(isPresented: $showGallery) { GalleryView(store: model.store) }
        .sheet(isPresented: $showSettings) {
            SettingsView(store: model.store).environmentObject(model).environmentObject(purchases)
        }
        .sheet(isPresented: $model.freeLimitReached) {
            PaywallView(reachedLimit: true).environmentObject(purchases)
        }
        .onReceive(purchases.$unlocked) { model.setUnlocked($0) }
    }

    // MARK: Layouts

    private var landscapeLayout: some View {
        HStack(alignment: .top) {
            if model.showHUD {
                ScoreHUD(stats: model.stats, shutter: model.settings.shutter)
            }
            Spacer()
            VStack(spacing: 14) {
                settingsButton
                Spacer()
                ModeSelector(mode: $model.captureMode, axis: .vertical)
                recordButton
                statusBox
                Spacer()
                galleryButton
            }
            .foregroundStyle(.white)
        }
        .padding()
    }

    private var portraitLayout: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top) {
                if model.showHUD {
                    ScoreHUD(stats: model.stats, shutter: model.settings.shutter)
                }
                Spacer()
                settingsButton
            }
            Spacer()
            statusBox
            ModeSelector(mode: $model.captureMode, axis: .horizontal)
            HStack {
                galleryButton
                Spacer()
                recordButton
                Spacer()
                Color.clear.frame(width: 52, height: 52)
            }
            .padding(.horizontal, 24)
        }
        .foregroundStyle(.white)
        .padding()
    }

    // MARK: Controles

    private var settingsButton: some View {
        Button { showSettings = true } label: {
            Image(systemName: "slider.horizontal.3").font(.title2).frame(width: 52, height: 52)
                .background(.black.opacity(0.55), in: Circle())
        }
    }

    private var galleryButton: some View {
        Button { showGallery = true } label: {
            Image(systemName: "photo.stack").font(.title2).frame(width: 52, height: 52)
                .background(.black.opacity(0.55), in: Circle())
        }
    }

    private var recordButton: some View {
        Button { model.armed.toggle() } label: {
            ZStack {
                Circle().stroke(Color.white, lineWidth: 4).frame(width: 78, height: 78)
                if model.armed {
                    RoundedRectangle(cornerRadius: 6).fill(Color.red).frame(width: 32, height: 32)
                } else {
                    Circle().fill(Color.red).frame(width: 64, height: 64)
                }
            }
        }
    }

    private var statusBox: some View {
        VStack(spacing: 2) {
            Text(statusText)
            if model.armed && !model.settings.calibrationMode {
                SessionCounter(store: model.store)
                if !model.unlocked {
                    let used = model.captureMode.photos ? model.sessionShots : model.sessionClips
                    Text("Grátis: \(min(used, Purchases.freeLimit)) de \(Purchases.freeLimit)")
                        .foregroundStyle(Color("BrandLime"))
                }
            }
        }
        .font(.caption.bold().monospacedDigit())
        .multilineTextAlignment(.center)
        .padding(6)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8))
    }

    private var statusText: String {
        if !model.armed { return String(localized: "Pronto") }
        if model.settings.calibrationMode { return String(localized: "Calibração\n\(model.simulatedShots) disparos") }
        switch model.captureMode {
        case .fotos: return String(localized: "Fotografando\n\(model.sessionShots) disparos")
        case .videos: return String(localized: "Filmando\n\(model.sessionClips) clipes")
        case .ambos: return String(localized: "Fotos e vídeos\n\(model.sessionShots) disparos · \(model.sessionClips) clipes")
        }
    }
}

/// Seletor rápido na tela principal: Foto, Vídeo ou os dois.
struct ModeSelector: View {
    @Binding var mode: CaptureMode
    var axis: Axis = .vertical

    var body: some View {
        let layout = axis == .vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            item(.fotos, icon: "camera.fill", label: "Foto")
            item(.videos, icon: "video.fill", label: "Vídeo")
            item(.ambos, icon: "square.stack.fill", label: "Ambos")
        }
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
    }

    private func item(_ m: CaptureMode, icon: String, label: LocalizedStringKey) -> some View {
        Button { mode = m } label: {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                Text(label).font(.system(size: 10, weight: .semibold))
            }
            .frame(width: 58, height: 40)
            .foregroundStyle(mode == m ? Color.yellow : Color.white.opacity(0.85))
            .background(mode == m ? Color.white.opacity(0.15) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

struct SessionCounter: View {
    @ObservedObject var store: PhotoStore
    var body: some View {
        Text("\(store.keptThisSession) fotos · \(store.clipsThisSession) vídeos\n\(store.discardedThisSession) descartados")
            .foregroundStyle(.secondary)
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var purchases: Purchases
    @ObservedObject var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    @State private var showPaywall = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if purchases.unlocked {
                        Label("Acesso completo liberado", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Color("BrandLime"))
                    } else {
                        Button {
                            showPaywall = true
                        } label: {
                            if let p = purchases.product {
                                Label("Liberar acesso completo (\(p.displayPrice))", systemImage: "lock.open")
                            } else {
                                Label("Liberar acesso completo", systemImage: "lock.open")
                            }
                        }
                        Button("Restaurar compras") { Task { await purchases.restore() } }
                            .disabled(purchases.busy)
                    }
                } header: {
                    Text("Smashot Completo")
                } footer: {
                    if !purchases.unlocked {
                        Text("Grátis: até \(Purchases.freeLimit) fotos por sessão. Com a compra única, sem limite e sem mensalidade.")
                    }
                }
                Section {
                    Picker("Capturar", selection: $model.captureMode) {
                        ForEach(CaptureMode.allCases) { m in Text(m.label).tag(m) }
                    }
                    .pickerStyle(.segmented)
                    if model.captureMode.videos {
                        VStack(alignment: .leading) {
                            Text("Duração do clipe: \(model.clipLength.formatted(.number.precision(.fractionLength(1)))) s (≈\((model.clipLength * 0.68).formatted(.number.precision(.fractionLength(1)))) s antes do golpe)")
                            Slider(value: $model.clipLength, in: 3...6, step: 0.5)
                        }
                        Stepper("Guardar os \(store.clipKeepCount) melhores vídeos por sessão",
                                value: $store.clipKeepCount, in: 3...30)
                    }
                } header: {
                    Text("Captura")
                } footer: {
                    Text("O vídeo é gravado continuamente e só é guardado quando um golpe é detectado: o clipe pega a corrida até a bola e a finalização. Com obturador muito rápido o movimento no vídeo fica 'picotado'; para vídeos, 1/250 ou 1/500 fica mais natural.")
                }
                Section("Câmera") {
                    Picker("Obturador", selection: $model.settings.shutter) {
                        Text("1/250 s").tag(1.0 / 250.0)
                        Text("1/500 s").tag(1.0 / 500.0)
                        Text("1/1000 s").tag(1.0 / 1000.0)
                        Text("1/2000 s").tag(1.0 / 2000.0)
                    }
                    Stepper("Fotos por rajada: \(model.settings.burstCount)",
                            value: $model.settings.burstCount, in: 1...5)
                }
                Section {
                    VStack(alignment: .leading) {
                        Text("Exigência do fotógrafo: \(Int(model.settings.baseThreshold * 100))")
                        Slider(value: $model.settings.baseThreshold, in: 0.4...0.9)
                    }
                    VStack(alignment: .leading) {
                        Text("Sensibilidade ao golpe: \(model.settings.actionSensitivity.formatted(.number.precision(.fractionLength(1))))×")
                        Slider(value: $model.settings.actionSensitivity, in: 0.5...2.0)
                    }
                } header: {
                    Text("Decisão")
                } footer: {
                    Text("Exigência maior = menos fotos, só os melhores momentos. Aumente a sensibilidade se golpes não estiverem sendo reconhecidos.")
                }
                Section {
                    Toggle("Curadoria automática", isOn: $store.autoClean)
                    Stepper("Guardar as \(store.keepCount) melhores por sessão",
                            value: $store.keepCount, in: 10...100, step: 5)
                        .disabled(!store.autoClean)
                } header: {
                    Text("Seleção das fotos")
                } footer: {
                    Text("Durante a sessão o app fica só com a foto mais nítida de cada rajada, apaga as tremidas e mantém as melhores, variando entre golpes, saques e expressões. Fotos marcadas com estrela nunca são apagadas.")
                }
                Section {
                    Toggle("Painel de indicadores", isOn: $model.showHUD)
                    Toggle("Esqueleto e linhas dos terços", isOn: $model.showSkeleton)
                } header: {
                    Text("Tela")
                } footer: {
                    Text("O painel mostra as notas que o fotógrafo calcula (Total, Qualidade, Momento…). Ligue os dois para calibrar; desligue para usar a câmera limpa.")
                }
                Section {
                    Toggle("Modo calibração (não fotografa)", isOn: $model.settings.calibrationMode)
                } footer: {
                    Text("Na calibração o app só pisca a tela onde teria disparado. Use para ajustar a exigência antes de gastar memória.")
                }
            }
            .navigationTitle("Ajustes")
            .sheet(isPresented: $showPaywall) { PaywallView().environmentObject(purchases) }
            .alert("Smashot", isPresented: Binding(get: { purchases.errorMessage != nil && !showPaywall },
                                                   set: { if !$0 { purchases.errorMessage = nil } })) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(purchases.errorMessage ?? "")
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
        }
    }
}
