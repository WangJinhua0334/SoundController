import Foundation
import SwiftUI
import CoreAudio
import AudioToolbox
import Combine
import AppKit

// MARK: - Models

struct AudioDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    let name: String
    let uid: String
    let hasOutput: Bool
    let hasInput: Bool
    let transportType: UInt32
}

struct AudioApp: Identifiable {
    let id: pid_t
    let name: String
    let icon: NSImage?
    let bundleIdentifier: String?
    var volume: Float
    var outputDeviceName: String
    var inputDeviceName: String
}

struct FavoriteAppCandidate: Identifiable {
    let id: String
    let name: String
    let icon: NSImage?
    let bundleIdentifier: String
}

// MARK: - AudioManager

class AudioManager: ObservableObject {
    static let noRedirectOption = "不重定向"
    static let systemDefaultOption = "系统默认"
    private static let legacyNoRedirectOption = "No Redirect"
    private static let legacySystemDefaultOption = "System Default"

    @Published var outputVolume: Float = 0.5
    @Published var inputVolume: Float = 0.5
    @Published var soundEffectsVolume: Float = 1.0
    @Published var isMuted: Bool = false
    @Published var trackSystemOutput: Bool = true

    @Published var outputDevices: [AudioDevice] = []
    @Published var inputDevices: [AudioDevice] = []

    @Published var defaultOutputDevice: AudioDevice?
    @Published var defaultInputDevice: AudioDevice?

    @Published var runningAudioApps: [AudioApp] = []

    @Published var favoriteBundleIDs: Set<String> = [] {
        didSet { UserDefaults.standard.set(Array(favoriteBundleIDs), forKey: favoritesKey) }
    }

    private var appMonitorTimer: Timer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var refreshAppsWorkItem: DispatchWorkItem?
    private let favoritesKey = "SoundController.favoriteBundleIDs"
    private let outputPrefsKey = "SoundController.appOutputPreferences"
    private let inputPrefsKey = "SoundController.appInputPreferences"
    private var appOutputPreferences: [String: String] = [:]
    private var appInputPreferences: [String: String] = [:]
    private var appMetadataCache: [String: (name: String?, icon: NSImage?)] = [:]

    func bindingForApp(at index: Int) -> Binding<AudioApp> {
        Binding(
            get: {
                guard index >= 0, index < self.runningAudioApps.count else {
                    return AudioApp(id: 0, name: "", icon: nil, bundleIdentifier: nil, volume: 1, outputDeviceName: "", inputDeviceName: "")
                }
                return self.runningAudioApps[index]
            },
            set: { newValue in
                guard index >= 0, index < self.runningAudioApps.count else { return }
                let oldValue = self.runningAudioApps[index]
                var apps = self.runningAudioApps
                apps[index] = newValue
                self.runningAudioApps = apps

                if oldValue.outputDeviceName != newValue.outputDeviceName {
                    self.applyAppOutputPreference(newValue)
                }
                if oldValue.inputDeviceName != newValue.inputDeviceName {
                    self.applyAppInputPreference(newValue)
                }
            }
        )
    }

    init() {
        if let saved = UserDefaults.standard.stringArray(forKey: favoritesKey) {
            favoriteBundleIDs = Set(saved)
        }
        if let outputPrefs = UserDefaults.standard.dictionary(forKey: outputPrefsKey) as? [String: String] {
            appOutputPreferences = outputPrefs.mapValues { normalizePreferenceValue($0) }
        }
        if let inputPrefs = UserDefaults.standard.dictionary(forKey: inputPrefsKey) as? [String: String] {
            appInputPreferences = inputPrefs.mapValues { normalizePreferenceValue($0) }
        }
        refreshAll()
        setupPropertyListeners()
        startAppMonitoring()
    }

    // MARK: - Favorites

    func addFavorite(_ app: FavoriteAppCandidate) {
        favoriteBundleIDs.insert(app.bundleIdentifier)
        refreshRunningApps()
    }

    func removeFavorite(bundleID: String) {
        favoriteBundleIDs.remove(bundleID)
        appOutputPreferences.removeValue(forKey: bundleID)
        appInputPreferences.removeValue(forKey: bundleID)
        UserDefaults.standard.set(appOutputPreferences, forKey: outputPrefsKey)
        UserDefaults.standard.set(appInputPreferences, forKey: inputPrefsKey)
        refreshRunningApps()
    }

    func isFavorite(bundleID: String) -> Bool {
        favoriteBundleIDs.contains(bundleID)
    }

    /// 获取可添加收藏的应用（已安装或运行，且未收藏）
    func favoriteCandidatesForPicker() -> [FavoriteAppCandidate] {
        var result: [String: FavoriteAppCandidate] = [:]

        for app in NSWorkspace.shared.runningApplications {
            guard let bundleID = app.bundleIdentifier,
                  !app.isTerminated,
                  app.activationPolicy != .prohibited,
                  bundleID != Bundle.main.bundleIdentifier,
                  !favoriteBundleIDs.contains(bundleID),
                  !bundleID.hasPrefix("com.apple.") else {
                continue
            }
            result[bundleID] = FavoriteAppCandidate(
                id: bundleID,
                name: app.localizedName ?? bundleID,
                icon: app.icon,
                bundleIdentifier: bundleID
            )
        }

        return result.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    deinit {
        appMonitorTimer?.invalidate()
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        refreshAppsWorkItem?.cancel()
    }

    func refreshAll() {
        refreshDevices()
        refreshVolumes()
    }

    // MARK: - Device Enumeration

    func refreshDevices() {
        let allDevices = enumerateAllDevices()
        outputDevices = allDevices.filter(\.hasOutput)
        inputDevices = allDevices.filter(\.hasInput)

        let outID = defaultDeviceID(scope: kAudioDevicePropertyScopeOutput)
        let inID = defaultDeviceID(scope: kAudioDevicePropertyScopeInput)

        defaultOutputDevice = outputDevices.first { $0.id == outID }
        defaultInputDevice = inputDevices.first { $0.id == inID }
    }

    func refreshVolumes() {
        let outID = defaultDeviceID(scope: kAudioDevicePropertyScopeOutput)
        let inID = defaultDeviceID(scope: kAudioDevicePropertyScopeInput)

        outputVolume = readVolume(device: outID, scope: kAudioDevicePropertyScopeOutput)
        inputVolume = readVolume(device: inID, scope: kAudioDevicePropertyScopeInput)
        isMuted = readMute(device: outID, scope: kAudioDevicePropertyScopeOutput)

        let sysID = systemOutputDeviceID()
        soundEffectsVolume = readVolume(device: sysID, scope: kAudioDevicePropertyScopeOutput)
    }

    // MARK: - Volume Control

    func setOutputVolume(_ value: Float) {
        let deviceID = defaultDeviceID(scope: kAudioDevicePropertyScopeOutput)
        writeVolume(value, device: deviceID, scope: kAudioDevicePropertyScopeOutput)
        outputVolume = value
    }

    func setInputVolume(_ value: Float) {
        let deviceID = defaultDeviceID(scope: kAudioDevicePropertyScopeInput)
        writeVolume(value, device: deviceID, scope: kAudioDevicePropertyScopeInput)
        inputVolume = value
    }

    func setSoundEffectsVolume(_ value: Float) {
        let deviceID = systemOutputDeviceID()
        writeVolume(value, device: deviceID, scope: kAudioDevicePropertyScopeOutput)
        soundEffectsVolume = value
    }

    func setOutputMute(_ muted: Bool) {
        let deviceID = defaultDeviceID(scope: kAudioDevicePropertyScopeOutput)
        writeMute(muted, device: deviceID, scope: kAudioDevicePropertyScopeOutput)
        isMuted = muted
    }

    // MARK: - Device Selection

    func setDefaultOutput(_ device: AudioDevice) {
        setDefaultDevice(device.id, selector: kAudioHardwarePropertyDefaultOutputDevice)
        defaultOutputDevice = device
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.refreshVolumes()
        }
    }

    func setDefaultInput(_ device: AudioDevice) {
        setDefaultDevice(device.id, selector: kAudioHardwarePropertyDefaultInputDevice)
        defaultInputDevice = device
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.refreshVolumes()
        }
    }

    // MARK: - Core Audio – Device Enumeration

    private func enumerateAllDevices() -> [AudioDevice] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )

        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize
        ) == noErr else { return [] }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)

        guard AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &ids
        ) == noErr else { return [] }

        return ids.compactMap { id in
            let hasOut = hasStreams(device: id, scope: kAudioDevicePropertyScopeOutput)
            let hasIn = hasStreams(device: id, scope: kAudioDevicePropertyScopeInput)
            guard hasOut || hasIn else { return nil }

            return AudioDevice(
                id: id,
                name: deviceName(id),
                uid: deviceUID(id),
                hasOutput: hasOut,
                hasInput: hasIn,
                transportType: transportType(id)
            )
        }
    }

    private func deviceName(_ id: AudioDeviceID) -> String {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceNameCFString,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &name) == noErr
            ? name as String : "Unknown"
    }

    private func deviceUID(_ id: AudioDeviceID) -> String {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var uid: CFString = "" as CFString
        var size = UInt32(MemoryLayout<CFString>.size)
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &uid) == noErr
            ? uid as String : ""
    }

    private func hasStreams(device: AudioDeviceID, scope: AudioObjectPropertyScope) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &addr, 0, nil, &size) == noErr && size > 0
    }

    private func transportType(_ id: AudioDeviceID) -> UInt32 {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var type: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &type)
        return type
    }

    // MARK: - Core Audio – Default Devices

    private func defaultDeviceID(scope: AudioObjectPropertyScope) -> AudioDeviceID {
        let sel: AudioObjectPropertySelector =
            scope == kAudioDevicePropertyScopeOutput
            ? kAudioHardwarePropertyDefaultOutputDevice
            : kAudioHardwarePropertyDefaultInputDevice

        var addr = AudioObjectPropertyAddress(
            mSelector: sel,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID
        )
        return deviceID
    }

    private func systemOutputDeviceID() -> AudioDeviceID {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID: AudioDeviceID = 0
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID
        )
        return deviceID
    }

    private func setDefaultDevice(_ id: AudioDeviceID, selector: AudioObjectPropertySelector) {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = id
        AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &addr, 0, nil,
            UInt32(MemoryLayout<AudioDeviceID>.size), &deviceID
        )
    }

    // MARK: - Core Audio – Volume

    private func readVolume(device: AudioDeviceID, scope: AudioObjectPropertyScope) -> Float {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )

        if AudioObjectHasProperty(device, &addr) {
            var vol: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &vol) == noErr {
                return vol
            }
        }

        // Fallback: try channel 1
        addr.mElement = 1
        if AudioObjectHasProperty(device, &addr) {
            var vol: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &vol) == noErr {
                return vol
            }
        }

        return 0.5
    }

    private func writeVolume(_ value: Float, device: AudioDeviceID, scope: AudioObjectPropertyScope) {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )

        var vol = value
        let size = UInt32(MemoryLayout<Float32>.size)

        if AudioObjectHasProperty(device, &addr) {
            if AudioObjectSetPropertyData(device, &addr, 0, nil, size, &vol) == noErr {
                return
            }
        }

        for ch: UInt32 in 1...2 {
            addr.mElement = ch
            if AudioObjectHasProperty(device, &addr) {
                AudioObjectSetPropertyData(device, &addr, 0, nil, size, &vol)
            }
        }
    }

    // MARK: - Core Audio – Mute

    private func readMute(device: AudioDeviceID, scope: AudioObjectPropertyScope) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(device, &addr) else { return false }

        var mute: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &mute) == noErr && mute != 0
    }

    private func writeMute(_ muted: Bool, device: AudioDeviceID, scope: AudioObjectPropertyScope) {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(device, &addr) else { return }

        var value: UInt32 = muted ? 1 : 0
        AudioObjectSetPropertyData(
            device, &addr, 0, nil,
            UInt32(MemoryLayout<UInt32>.size), &value
        )
    }

    // MARK: - Property Listeners

    private func setupPropertyListeners() {
        addSystemListener(kAudioHardwarePropertyDefaultOutputDevice) { [weak self] in
            self?.refreshAll()
        }
        addSystemListener(kAudioHardwarePropertyDefaultInputDevice) { [weak self] in
            self?.refreshAll()
        }
        addSystemListener(kAudioHardwarePropertyDevices) { [weak self] in
            self?.refreshDevices()
        }

        setupVolumeListeners()
    }

    private func setupVolumeListeners() {
        let outID = defaultDeviceID(scope: kAudioDevicePropertyScopeOutput)
        addDeviceListener(outID, kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput) { [weak self] in
            self?.refreshVolumes()
        }
        addDeviceListener(outID, kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput) { [weak self] in
            self?.refreshVolumes()
        }

        let inID = defaultDeviceID(scope: kAudioDevicePropertyScopeInput)
        addDeviceListener(inID, kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeInput) { [weak self] in
            self?.refreshVolumes()
        }
    }

    private func addSystemListener(
        _ selector: AudioObjectPropertySelector,
        handler: @escaping @Sendable () -> Void
    ) {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject),
            &addr, DispatchQueue.main
        ) { _, _ in handler() }
    }

    private func addDeviceListener(
        _ device: AudioDeviceID,
        _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope,
        handler: @escaping @Sendable () -> Void
    ) {
        var addr = AudioObjectPropertyAddress(
            mSelector: selector,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(device, &addr, DispatchQueue.main) { _, _ in
            handler()
        }
    }

    // MARK: - App Monitoring

    private func startAppMonitoring() {
        refreshRunningApps()
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didLaunchApplicationNotification,
            NSWorkspace.didTerminateApplicationNotification
        ]

        for name in names {
            let observer = center.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.scheduleRefreshRunningApps()
            }
            workspaceObservers.append(observer)
        }

        // Keep a low-frequency fallback refresh for edge cases where app state changes
        // without launch/terminate notifications.
        appMonitorTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            self?.scheduleRefreshRunningApps()
        }
    }

    private func scheduleRefreshRunningApps(delay: TimeInterval = 0.08) {
        refreshAppsWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.refreshRunningApps()
        }
        refreshAppsWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    func refreshRunningApps() {
        let knownAudioBundleIDs: Set<String> = [
            "com.apple.Music", "com.apple.Safari", "com.apple.TV",
            "com.apple.podcasts", "com.apple.FaceTime", "com.apple.QuickTimePlayerX",
            "com.google.Chrome", "com.microsoft.edgemac",
            "org.mozilla.firefox", "com.brave.Browser",
            "com.spotify.client", "org.videolan.vlc",
            "com.colliderli.iina", "io.mpv",
            "us.zoom.xos", "com.tencent.meeting",
            "com.microsoft.teams", "com.skype.skype",
            "com.tencent.qq", "com.tencent.xinWeChat", "com.tencent.tenvideo",
            "com.netease.163music", "com.tencent.QQMusicMac",
            "com.apple.systempreferences", "com.apple.FinalCut",
            "com.adobe.premiere", "com.apple.garageband",
            "com.apple.Logic10",
        ]

        let includedBundleIDs = knownAudioBundleIDs.union(favoriteBundleIDs)
        let defaultDeviceName = defaultOutputDevice?.name ?? Self.systemDefaultOption
        let defaultInputName = defaultInputDevice?.name ?? Self.systemDefaultOption

        var appIndexByGroupKey: [String: Int] = [:]
        var apps: [AudioApp] = []
        for app in NSWorkspace.shared.runningApplications {
            guard let bundleID = app.bundleIdentifier,
                  includedBundleIDs.contains(bundleID),
                  !app.isTerminated else {
                continue
            }
            let appName = app.localizedName ?? bundleID
            let groupKey = canonicalAppGroupKey(bundleID: bundleID, appName: appName)

            let existing = runningAudioApps.first {
                $0.bundleIdentifier == bundleID || $0.id == app.processIdentifier
            }
            let candidate = AudioApp(
                id: app.processIdentifier,
                name: appName,
                icon: app.icon,
                bundleIdentifier: bundleID,
                volume: existing?.volume ?? 1.0,
                outputDeviceName: existing?.outputDeviceName ?? appOutputPreferences[bundleID] ?? defaultDeviceName,
                inputDeviceName: existing?.inputDeviceName ?? appInputPreferences[bundleID] ?? defaultInputName
            )

            if let existingIndex = appIndexByGroupKey[groupKey] {
                let existingApp = apps[existingIndex]
                let shouldReplace = shouldPreferCandidate(
                    existingName: existingApp.name,
                    existingBundleID: existingApp.bundleIdentifier,
                    candidateName: candidate.name,
                    candidateBundleID: candidate.bundleIdentifier
                )
                if shouldReplace {
                    apps[existingIndex] = candidate
                }
                continue
            }

            appIndexByGroupKey[groupKey] = apps.count
            apps.append(candidate)
        }

        let existingBundleIDs = Set(apps.compactMap(\.bundleIdentifier))
        let existingGroupKeys: Set<String> = Set(
            apps.compactMap { app in
                guard let bundleID = app.bundleIdentifier else { return nil }
                return canonicalAppGroupKey(bundleID: bundleID, appName: app.name)
            }
        )
        let missingFavorites = favoriteBundleIDs.filter { bundleID in
            guard !existingBundleIDs.contains(bundleID) else { return false }
            let groupKey = canonicalAppGroupKey(bundleID: bundleID, appName: bundleID)
            return !existingGroupKeys.contains(groupKey)
        }
        for bundleID in missingFavorites {
            let metadata = metadataForBundle(bundleID: bundleID)
            apps.append(
                AudioApp(
                    id: stableID(for: bundleID),
                    name: metadata.name ?? bundleID,
                    icon: metadata.icon,
                    bundleIdentifier: bundleID,
                    volume: 1.0,
                    outputDeviceName: appOutputPreferences[bundleID] ?? defaultDeviceName,
                    inputDeviceName: appInputPreferences[bundleID] ?? defaultInputName
                )
            )
        }

        apps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        guard hasMeaningfulAppListChanges(comparedTo: apps) else { return }
        runningAudioApps = apps
    }

    private func hasMeaningfulAppListChanges(comparedTo newApps: [AudioApp]) -> Bool {
        guard runningAudioApps.count == newApps.count else { return true }

        for (oldApp, newApp) in zip(runningAudioApps, newApps) {
            if oldApp.id != newApp.id ||
                oldApp.name != newApp.name ||
                oldApp.bundleIdentifier != newApp.bundleIdentifier ||
                oldApp.volume != newApp.volume ||
                oldApp.outputDeviceName != newApp.outputDeviceName ||
                oldApp.inputDeviceName != newApp.inputDeviceName {
                return true
            }
        }
        return false
    }

    private func applyAppOutputPreference(_ app: AudioApp) {
        guard let bundleID = app.bundleIdentifier else { return }
        appOutputPreferences[bundleID] = app.outputDeviceName
        UserDefaults.standard.set(appOutputPreferences, forKey: outputPrefsKey)

        guard !isNoRedirectOption(app.outputDeviceName),
              !isSystemDefaultOption(app.outputDeviceName),
              let target = outputDevices.first(where: { $0.name == app.outputDeviceName }) else {
            return
        }
        setDefaultOutput(target)
    }

    private func applyAppInputPreference(_ app: AudioApp) {
        guard let bundleID = app.bundleIdentifier else { return }
        appInputPreferences[bundleID] = app.inputDeviceName
        UserDefaults.standard.set(appInputPreferences, forKey: inputPrefsKey)

        guard !isNoRedirectOption(app.inputDeviceName),
              !isSystemDefaultOption(app.inputDeviceName),
              let target = inputDevices.first(where: { $0.name == app.inputDeviceName }) else {
            return
        }
        setDefaultInput(target)
    }

    private func metadataForBundle(bundleID: String) -> (name: String?, icon: NSImage?) {
        if let cached = appMetadataCache[bundleID] {
            return cached
        }

        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return (nil, nil)
        }
        let bundle = Bundle(url: url)
        let name = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url.deletingPathExtension().lastPathComponent
        let metadata = (name, NSWorkspace.shared.icon(forFile: url.path))
        appMetadataCache[bundleID] = metadata
        return metadata
    }

    private func stableID(for bundleID: String) -> pid_t {
        let hash = Int32(truncatingIfNeeded: bundleID.hashValue)
        return hash == 0 ? -1 : -abs(hash)
    }

    private func canonicalAppGroupKey(bundleID: String, appName: String) -> String {
        let lowerBundleID = bundleID.lowercased()
        let lowerName = appName.lowercased()
        if lowerBundleID.contains("bilibili") || lowerName.contains("bilibili") || appName.contains("哔哩哔哩") {
            return "group.bilibili"
        }
        return bundleID
    }

    private func shouldPreferCandidate(
        existingName: String,
        existingBundleID: String?,
        candidateName: String,
        candidateBundleID: String?
    ) -> Bool {
        let existingIsHelper = (existingName.lowercased().contains("helper") || (existingBundleID?.lowercased().contains("helper") ?? false))
        let candidateIsHelper = (candidateName.lowercased().contains("helper") || (candidateBundleID?.lowercased().contains("helper") ?? false))
        if existingIsHelper && !candidateIsHelper {
            return true
        }
        return false
    }

    private func normalizePreferenceValue(_ value: String) -> String {
        if value == Self.legacyNoRedirectOption { return Self.noRedirectOption }
        if value == Self.legacySystemDefaultOption { return Self.systemDefaultOption }
        return value
    }

    private func isNoRedirectOption(_ value: String) -> Bool {
        value == Self.noRedirectOption || value == Self.legacyNoRedirectOption
    }

    private func isSystemDefaultOption(_ value: String) -> Bool {
        value == Self.systemDefaultOption || value == Self.legacySystemDefaultOption
    }
}
