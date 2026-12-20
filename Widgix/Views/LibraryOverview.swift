import SwiftUI

/// Portada del modo «Toda la biblioteca»: no hay nada que elegir, solo se explica qué pasa.
struct LibraryOverview: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                PhotoFan(assetIDs: model.recentAssetIDs)
                    .padding(.top, 30)

                VStack(spacing: 8) {
                    Text("Todas tus fotos")
                        .font(.largeTitle.weight(.bold))
                    Text("Widgix usa las \(model.libraryCount.formatted()) fotos de tu biblioteca, estén o no en algún álbum. Guarda \(model.config.poolSize) elegidas al azar para el widget y \(renewal).")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: 520)

                VStack(alignment: .leading, spacing: 14) {
                    Label("Debajo de cada foto verás en qué álbum tuyo está (si está en alguno) y su fecha.",
                          systemImage: "tag")
                    Label(model.config.excludeScreenshots
                          ? "Se saltan las capturas de pantalla y las panorámicas muy alargadas."
                          : "Se saltan las panorámicas muy alargadas.",
                          systemImage: "camera.viewfinder")
                    Label("Las fotos ocultas nunca aparecen.", systemImage: "eye.slash")
                }
                .font(.callout)
                .padding(20)
                .frame(maxWidth: 520, alignment: .leading)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))

                StatusView()
                    .frame(maxWidth: 520)

                Button("Prefiero elegir álbumes", systemImage: "rectangle.stack") {
                    model.config.source = .albums
                }
                .buttonStyle(.glass)
                .controlSize(.large)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 30)
            .padding(.bottom, 40)
        }
    }

    private var renewal: String {
        model.config.refreshPhrase.map { "las cambia por otras \($0)" } ?? "no las cambia hasta que pulses «Mezclar»"
    }
}

/// Unas cuantas fotos recientes abiertas en abanico.
private struct PhotoFan: View {
    let assetIDs: [String]
    @State private var images: [String: NSImage] = [:]

    var body: some View {
        let ids = Array(assetIDs.prefix(5))
        let middle = Double(ids.count - 1) / 2
        ZStack {
            ForEach(Array(ids.enumerated()), id: \.element) { index, id in
                let position = Double(index) - middle   // negativo a la izquierda, 0 en el centro
                Group {
                    if let image = images[id] {
                        Image(nsImage: image).resizable().scaledToFill()
                    } else {
                        Color.secondary.opacity(0.15)
                    }
                }
                .frame(width: 150, height: 150)
                .clipShape(.rect(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.8), lineWidth: 3))
                .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
                .rotationEffect(.degrees(position * 9))
                .offset(x: position * 78, y: abs(position) * 12)
                .zIndex(-abs(position))
            }
        }
        .frame(height: 200)
        .task(id: assetIDs) {
            for id in ids where images[id] == nil {
                images[id] = await ThumbnailCache.shared.image(assetID: id, side: 340)
            }
        }
    }
}
