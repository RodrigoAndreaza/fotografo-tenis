import SwiftUI

struct GalleryView: View {
    @ObservedObject var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    @State private var showAll = false
    @State private var confirmDelete = false

    private var items: [PhotoRecord] { store.ranked(includeAll: showAll) }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 6)], spacing: 6) {
                    ForEach(items) { r in
                        NavigationLink(value: r) {
                            ThumbCell(store: store, record: r)
                        }
                    }
                }
                .padding(6)
            }
            .overlay {
                if items.isEmpty {
                    ContentUnavailableView("Nenhuma foto ainda", systemImage: "camera",
                                           description: Text("Inicie uma sessão e deixe o fotógrafo trabalhar."))
                }
            }
            .navigationTitle("Melhores fotos (\(items.count))")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: PhotoRecord.self) { r in
                PhotoDetailView(store: store, record: r)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Fechar") { dismiss() } }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Toggle(isOn: $showAll) { Text("Todas") }.toggleStyle(.button)
                    Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                }
            }
            .confirmationDialog("Apagar todas as fotos do app?", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("Apagar tudo", role: .destructive) { store.deleteAll() }
            } message: {
                Text("Fotos com estrela são mantidas. As já salvas na galeria do iPhone não são afetadas.")
            }
        }
    }
}

struct ThumbCell: View {
    let store: PhotoStore
    let record: PhotoRecord
    @State private var image: UIImage?

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Rectangle()
                .fill(Color.gray.opacity(0.2))
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .overlay {
                    if let image = image {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                }
                .clipped()
            Text("\(record.isFavorite ? "★ " : "")\(Int(record.score * 100)) · \(record.category.label)")
                .font(.caption2.bold())
                .padding(4)
                .background(.black.opacity(0.6))
                .foregroundStyle(.white)
        }
        .task(id: record.id) {
            image = await store.thumbnail(for: record, maxPixel: 400)
        }
    }
}

struct PhotoDetailView: View {
    @ObservedObject var store: PhotoStore
    let record: PhotoRecord
    @State private var image: UIImage?
    @State private var showCrop = false
    @State private var message: String?

    var body: some View {
        HStack(spacing: 16) {
            ZStack {
                Color.black
                if let image = image {
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    ProgressView()
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(record.category.label).font(.headline)
                Text("Nota do fotógrafo: \(Int(record.score * 100))")
                if let s = record.sharpness {
                    Text("Nitidez: \(Int(s))").foregroundStyle(.secondary)
                }
                Text(record.date.formatted(date: .omitted, time: .standard)).foregroundStyle(.secondary)
                Button {
                    store.toggleFavorite(record.id)
                } label: {
                    Label(store.isFavorite(record.id) ? "Favorita (protegida)" : "Marcar como favorita",
                          systemImage: store.isFavorite(record.id) ? "star.fill" : "star")
                }
                .tint(.yellow)
                Toggle("Ver recorte 4:5", isOn: $showCrop)
                Button {
                    save(cropped: false)
                } label: { Label("Salvar original", systemImage: "square.and.arrow.down") }
                Button {
                    save(cropped: true)
                } label: { Label("Salvar recorte 4:5", systemImage: "crop") }
                ShareLink(item: store.url(for: record)) { Label("Compartilhar", systemImage: "square.and.arrow.up") }
                if let m = message { Text(m).font(.caption).foregroundStyle(.green) }
                Spacer()
            }
            .frame(width: 230)
        }
        .padding()
        .task(id: showCrop) { await load() }
    }

    private func load() async {
        if showCrop {
            let s = store, r = record
            image = await withCheckedContinuation { cont in
                DispatchQueue.global(qos: .userInitiated).async { cont.resume(returning: s.croppedImage(r)) }
            }
        } else {
            image = await store.thumbnail(for: record, maxPixel: 2400)
        }
    }

    private func save(cropped: Bool) {
        message = "Salvando…"
        store.exportToPhotos(record, cropped: cropped) { ok in
            message = ok ? "Salvo na galeria ✓" : "Não foi possível salvar (permita acesso às Fotos)."
        }
    }
}
