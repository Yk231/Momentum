import SwiftUI
import SwiftData
import PhotosUI

/// Progress photos for one day only. Adding a photo saves it to that day.
struct PhotoGalleryCard: View {
    let day: Date

    @Environment(\.modelContext) private var context
    @Query(sort: \ProgressPhoto.date) private var allPhotos: [ProgressPhoto]

    private var photos: [ProgressPhoto] {
        allPhotos.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }
    }

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var selectedPhoto: ProgressPhoto?
    @State private var isImporting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Progress photos", systemImage: "photo.on.rectangle")
                    .font(.headline)
                Spacer()
                if isImporting { ProgressView().controlSize(.small) }
                // PhotosPicker runs out-of-process: no photo-library permission prompt needed.
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .images) {
                    Text("Add").font(.subheadline.weight(.semibold))
                }
            }

            if photos.isEmpty {
                Text("No progress photos on this day.")
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 10) {
                        ForEach(photos) { photo in
                            Button { selectedPhoto = photo } label: {
                                PhotoThumbnail(photo: photo)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .card()
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task { await importPhotos(items) }
        }
        .fullScreenCover(item: $selectedPhoto) { photo in
            PhotoViewer(photo: photo)
        }
    }

    private func importPhotos(_ items: [PhotosPickerItem]) async {
        isImporting = true
        defer {
            isImporting = false
            pickerItems = []
        }
        let targetDay = day   // the user could change days while photos load
        var sequence = photos.count
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let jpeg = ImageProcessing.downsampledJPEG(from: data)
            else { continue }
            context.insert(ProgressPhoto(date: DayLogging.date(on: targetDay, sequence: sequence), imageData: jpeg))
            sequence += 1
        }
    }
}

struct PhotoThumbnail: View {
    let photo: ProgressPhoto

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Group {
                if let image = UIImage(data: photo.imageData) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Color.secondary.opacity(0.2)
                }
            }
            .frame(width: 90, height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            Text(photo.date, format: .dateTime.month(.abbreviated).day())
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityLabel("Progress photo from \(photo.date.formatted(date: .abbreviated, time: .omitted))")
    }
}

struct PhotoViewer: View {
    let photo: ProgressPhoto
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var confirmingDelete = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let image = UIImage(data: photo.imageData) {
                    Image(uiImage: image).resizable().scaledToFit()
                }
            }
            .navigationTitle(photo.date.formatted(date: .abbreviated, time: .omitted))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Image(systemName: "trash")
                    }
                }
            }
            .confirmationDialog("Delete this photo?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    context.delete(photo)
                    dismiss()
                }
            }
        }
    }
}
