import SwiftUI

struct GalleryView: View {
    @ObservedObject var store: PhotoStore
    @Environment(\.dismiss) private var dismiss
    @State private var showAll = false
    @State private var confirmDelete = false
    @State private var viewer: ViewerRequest?
    @State private var filter = 0   // 0 todos, 1 fotos, 2 vídeos
    @State private var selecting = false
    @State private var selected = Set<UUID>()
    @State private var confirmDeleteSelected = false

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
                            if selecting {
                                if selected.contains(r.id) { selected.remove(r.id) } else { selected.insert(r.id) }
                            } else {
                                viewer = ViewerRequest(items: items, startID: r.id)
                            }
                        } label: {
                            ThumbCell(store: store, record: r)
                                .overlay(alignment: .topTrailing) {
                                    if selecting {
                                        Image(systemName: selected.contains(r.id) ? "checkmark.circle.fill" : "circle")
                                            .font(.title2)
                                            .foregroundStyle(selected.contains(r.id) ? Color.blue : Color.white)
                                            .background(Circle().fill(.black.opacity(0.35)))
                                            .padding(6)
                                    }
                                }
                                .overlay {
                                    if selecting && selected.contains(r.id) {
                                        Rectangle().stroke(Color.blue, lineWidth: 3)
                                    }
                                }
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
                    if selecting {
                        Button(selected.count == items.count && !items.isEmpty ? String(localized: "Desmarcar") : String(localized: "Todos")) {
                            if selected.count == items.count { selected.removeAll() } else { selected = Set(items.map { $0.id }) }
                        }
                        Button("OK") { selecting = false; selected.removeAll() }.bold()
                    } else {
                        Toggle(isOn: $showAll) { Text("Rajadas") }.toggleStyle(.button)
                        Button("Selecionar") { selecting = true }
                        Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if selecting {
                    HStack {
                        (selected.isEmpty ? Text("Toque para selecionar") : Text("\(selected.count) selecionado(s)"))
                            .font(.subheadline)
                        Spacer()
                        Button(role: .destructive) { confirmDeleteSelected = true } label: {
                            Label("Apagar", systemImage: "trash")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .disabled(selected.isEmpty)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial)
                }
            }
            .confirmationDialog("Apagar \(selected.count) item(ns) do app?", isPresented: $confirmDeleteSelected,
                                titleVisibility: .visible) {
                Button("Apagar", role: .destructive) {
                    store.deleteSelected(selected)
                    selected.removeAll()
                    selecting = false
                }
            } message: {
                Text("Não pode ser desfeito. O que já foi salvo na galeria do iPhone não é afetado.")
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
