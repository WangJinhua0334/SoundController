import SwiftUI

struct PopoverContentView: View {
    @EnvironmentObject var audioManager: AudioManager
    @State private var showAddFavoriteSheet = false

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                LazyVStack(spacing: 12) {
                    SystemSectionView()
                    ApplicationsSectionView()
                }
                .padding(16)
            }

            Divider()

            HStack {
                Button {
                    showAddFavoriteSheet = true
                } label: {
                    Label("添加应用", systemImage: "plus.circle.fill")
                        .font(.subheadline)
                }
                .accessibilityIdentifier("AddFavorite.button")
                .buttonStyle(.plain)
                .foregroundColor(.accentColor)
                .sheet(isPresented: $showAddFavoriteSheet) {
                    AddFavoriteSheet(audioManager: audioManager)
                }

                Spacer()

                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Label("退出", systemImage: "power")
                        .font(.subheadline)
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .frame(width: 400, height: 560)
    }
}
