import SwiftUI

struct ApplicationsSectionView: View {
    @EnvironmentObject var audioManager: AudioManager
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            LazyVStack(spacing: 10) {
                if audioManager.runningAudioApps.isEmpty {
                    emptyState
                } else {
                    ForEach(Array(audioManager.runningAudioApps.enumerated()), id: \.element.id) { index, app in
                        AppAudioRow(
                            app: audioManager.bindingForApp(at: index),
                            outputDevices: audioManager.outputDevices,
                            inputDevices: audioManager.inputDevices,
                            defaultDeviceName: audioManager.defaultOutputDevice?.name ?? AudioManager.systemDefaultOption
                        )

                        if app.id != audioManager.runningAudioApps.last?.id {
                            Divider()
                        }
                    }
                }
            }
            .padding(.top, 8)
        } label: {
            HStack {
                Label("应用", systemImage: "square.grid.2x2.fill")
                    .accessibilityIdentifier("Applications.section")
                    .font(.title3.weight(.semibold))
                Spacer()
                Text("\(audioManager.runningAudioApps.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(.quaternary))
            }
        }
        .disclosureGroupStyle(CardDisclosureStyle())
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "speaker.badge.exclamationmark")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("暂无音频应用运行")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }
}

struct AppAudioRow: View {
    @Binding var app: AudioApp
    let outputDevices: [AudioDevice]
    let inputDevices: [AudioDevice]
    let defaultDeviceName: String

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                if let icon = app.icon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 24, height: 24)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                } else {
                    Image(systemName: "app.fill")
                        .frame(width: 24, height: 24)
                        .foregroundStyle(.secondary)
                }

                Text(app.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)

                Spacer()

                Text("\(Int(app.volume * 100))%")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            }

            Slider(value: $app.volume, in: 0...1, step: 0.01)
                .controlSize(.small)

            Picker("输出设备", selection: $app.outputDeviceName) {
                Text(AudioManager.noRedirectOption).tag(AudioManager.noRedirectOption)
                Text(AudioManager.systemDefaultOption).tag(AudioManager.systemDefaultOption)
                Divider()
                ForEach(outputDevices) { device in
                    Text(device.name).tag(device.name)
                }
            }
            .pickerStyle(.menu)
            .controlSize(.small)

            Picker("输入设备", selection: $app.inputDeviceName) {
                Text(AudioManager.noRedirectOption).tag(AudioManager.noRedirectOption)
                Text(AudioManager.systemDefaultOption).tag(AudioManager.systemDefaultOption)
                Divider()
                ForEach(inputDevices) { device in
                    Text(device.name).tag(device.name)
                }
            }
            .pickerStyle(.menu)
            .controlSize(.small)
        }
    }
}
