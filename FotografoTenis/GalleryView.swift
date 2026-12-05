import SwiftUI

struct GalleryView: View {
    @ObservedObject var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    @State private var showAll = false
    @State private var confirmDelete = false
    @State private var viewer: ViewerRequest?
    @State private var filter = 0   // 0 todos, 1 fotos, 2 vídeos

    private var items: [PhotoRecord] {
        let all = store.ranked(includeAll: showAll)
        switch filter {
        case 1: return all.filter { !$0.isVideo }
        case 2: return all.filter { $0.isVideo }
        default: return all
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 6)], spacing: 6) {
                    ForEach(items) { r in
                        Button {
                            viewer = ViewerRequest(items: items, startID: r.id)
                        } label: {
                            ThumbCell(store: store, record: r)
                        }
                        .buttonStyle(.plain)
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
            .navigationTitle("\(items.count)")
            .navigationBarTitleDisplayMode(.inline)
            .fullScreenCover(item: $viewer) { req in
                PhotoPagerView(store: store, items: req.items, selection: req.startID)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Fechar") { dismiss() } }
                ToolbarItem(placement: .principal) {
                    Picker("Tipo", selection: $filter) {
                        Text("Tudo").tag(0)
                        Text("Fotos").tag(1)
                        Text("Vídeos").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                }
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
            Text("\(record.isFavorite ? "★ " : "")\(record.isVideo ? "▶︎ " + String(format: "%.1fs · ", record.duration ?? 0) : "")\(Int(record.score * 100)) · \(record.category.label)")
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

/// Leva a lista e a foto inicial juntas para a tela cheia (evita abrir com a lista vazia).
struct ViewerRequest: Identifiable {
    let id = UUID()
    let items: [PhotoRecord]
    let startID: UUID
}
