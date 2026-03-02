import SwiftUI

struct SystemSectionView: View {
    @EnvironmentObject var audioManager: AudioManager
    @State private var isExpanded = true

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(spacing: 14) {
                // --- Output ---
                SectionHeader(title: "输出", icon: "speaker.wave.2.fill")

                VolumeSliderRow(
                    volume: Binding(
                        get: { audioManager.outputVolume },
                        set: { audioManager.setOutputVolume($0) }
                    ),
                    muteBinding: Binding(
                        get: { audioManager.isMuted },
                        set: { audioManager.setOutputMute($0) }
                    ),
                    icon: "speaker.wave.2.fill"
                )

                DevicePicker(
                    devices: audioManager.outputDevices,
                    selection: Binding(
                        get: { audioManager.defaultOutputDevice },
                        set: { if let d = $0 { audioManager.setDefaultOutput(d) } }
                    )
                )

                Divider()

                // --- Input ---
                SectionHeader(title: "输入", icon: "mic.fill")

                VolumeSliderRow(
                    volume: Binding(
                        get: { audioManager.inputVolume },
                        set: { audioManager.setInputVolume($0) }
                    ),
                    icon: "mic.fill"
                )

                DevicePicker(
                    devices: audioManager.inputDevices,
                    selection: Binding(
                        get: { audioManager.defaultInputDevice },
                        set: { if let d = $0 { audioManager.setDefaultInput(d) } }
                    )
                )

                Divider()

                // --- Sound Effects ---
                SectionHeader(title: "提示音", icon: "bell.fill")

                VolumeSliderRow(
                    volume: Binding(
                        get: { audioManager.soundEffectsVolume },
                        set: { audioManager.setSoundEffectsVolume($0) }
                    ),
                    icon: "bell.fill"
                )

                Toggle("跟随系统输出", isOn: $audioManager.trackSystemOutput)
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }
            .padding(.top, 8)
        } label: {
            Label("系统", systemImage: "gearshape.fill")
                .font(.title3.weight(.semibold))
        }
        .disclosureGroupStyle(CardDisclosureStyle())
    }
}

// MARK: - Shared Components

struct SectionHeader: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 16)
            Text(title)
                .font(.headline)
            Spacer()
        }
    }
}

struct VolumeSliderRow: View {
    @Binding var volume: Float
    var muteBinding: Binding<Bool>?
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            if let mute = muteBinding {
                Button {
                    mute.wrappedValue.toggle()
                } label: {
                    Image(systemName: mute.wrappedValue ? "speaker.slash.fill" : icon)
                        .foregroundStyle(mute.wrappedValue ? .red : .secondary)
                        .frame(width: 20)
                }
                .buttonStyle(.plain)
            } else {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                    .frame(width: 20)
            }

            Slider(value: $volume, in: 0...1, step: 0.01)
                .controlSize(.small)

            Text("\(Int(volume * 100))%")
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .trailing)
        }
    }
}

struct DevicePicker: View {
    let devices: [AudioDevice]
    @Binding var selection: AudioDevice?

    var body: some View {
        Picker("设备", selection: $selection) {
            ForEach(devices) { device in
                Text(device.name).tag(Optional(device))
            }
        }
        .pickerStyle(.menu)
        .controlSize(.small)
    }
}

// MARK: - Custom Disclosure Style

struct CardDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    configuration.isExpanded.toggle()
                }
            } label: {
                HStack {
                    configuration.label
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
                .padding(.vertical, 8)
            }
            .buttonStyle(.plain)

            if configuration.isExpanded {
                configuration.content
                    .padding(.leading, 4)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(.ultraThickMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(.quaternary, lineWidth: 0.5)
        )
    }
}
