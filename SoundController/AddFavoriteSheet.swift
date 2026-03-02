import SwiftUI

struct AddFavoriteSheet: View {
    @ObservedObject var audioManager: AudioManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Text("添加音量控制应用")
                .font(.headline)
                .accessibilityIdentifier("AddFavorite.sheetTitle")
                .padding(.bottom, 12)

            AddFavoriteAppList(
                apps: audioManager.favoriteCandidatesForPicker(),
                onSelect: { app in
                    audioManager.addFavorite(app)
                    dismiss()
                }
            )

            HStack {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(.top, 12)
        }
        .padding(20)
        .frame(width: 360)
    }
}

private struct AddFavoriteAppList: View {
    let apps: [FavoriteAppCandidate]
    let onSelect: (FavoriteAppCandidate) -> Void

    var body: some View {
        if apps.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "checkmark.circle")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
                Text("暂无可添加的应用")
                    .accessibilityIdentifier("AddFavorite.emptyState")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(40)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(apps) { app in
                    Button {
                        onSelect(app)
                    } label: {
                            HStack(spacing: 10) {
                                if let icon = app.icon {
                                    Image(nsImage: icon)
                                        .resizable()
                                        .aspectRatio(contentMode: .fit)
                                        .frame(width: 32, height: 32)
                                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                } else {
                                    Image(systemName: "app.fill")
                                        .font(.title2)
                                        .foregroundStyle(.secondary)
                                        .frame(width: 32, height: 32)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(app.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                    Text(app.bundleIdentifier)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                Image(systemName: "plus.circle.fill")
                                    .foregroundStyle(.blue)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("添加 \(app.name)")
                        .accessibilityIdentifier("AddFavorite.app.\(app.bundleIdentifier)")
                    }
                }
            }
            .frame(maxHeight: 320)
        }
    }
}
