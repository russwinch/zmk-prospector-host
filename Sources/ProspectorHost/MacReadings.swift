import AppKit
import AudioToolbox
import Carbon
import CoreAudio
import CoreMediaIO
import HostCore
import IOKit.ps

/// What the Mac is up to, read fresh each time. None of it needs a
/// permission: these are the properties macOS shares with any app.
enum MacReadings {
    static func state(frontApp: String?) -> HostState {
        let output = defaultDevice(kAudioHardwarePropertyDefaultOutputDevice)
        let input = defaultDevice(kAudioHardwarePropertyDefaultInputDevice)
        let power = battery()
        return HostState(
            unixTime: Int(Date().timeIntervalSince1970),
            utcOffset: TimeZone.current.secondsFromGMT(),
            volume: output.flatMap(volume),
            muted: output.map(muted) ?? false,
            app: frontApp,
            input: inputSource(),
            mic: input.map(runningSomewhere) ?? false,
            camera: cameraInUse(),
            battery: power?.percent,
            charging: power?.charging ?? false
        )
    }

    // MARK: sound

    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope,
                                _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain)
        -> AudioObjectPropertyAddress
    {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
    }

    private static func defaultDevice(_ selector: AudioObjectPropertySelector) -> AudioDeviceID? {
        var where_ = address(selector, kAudioObjectPropertyScopeGlobal)
        var device = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &where_, 0, nil, &size, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }

    private static func read(_ device: AudioObjectID, _ where_: AudioObjectPropertyAddress, _ empty: Float32) -> Float32? {
        var where_ = where_
        guard AudioObjectHasProperty(device, &where_) else { return nil }
        var value = empty
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(device, &where_, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func read(_ device: AudioObjectID, _ where_: AudioObjectPropertyAddress, _ empty: UInt32) -> UInt32? {
        var where_ = where_
        guard AudioObjectHasProperty(device, &where_) else { return nil }
        var value = empty
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &where_, 0, nil, &size, &value) == noErr ? value : nil
    }

    /// The volume the menu bar's slider shows, 0-100: the device's main
    /// volume, or else its first channel's.
    private static func volume(_ device: AudioDeviceID) -> Int? {
        let main = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
        let channel = address(kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyScopeOutput, 1)
        guard let scalar = read(device, main, Float32(0)) ?? read(device, channel, Float32(0)) else { return nil }
        return Int((scalar * 100).rounded())
    }

    private static func muted(_ device: AudioDeviceID) -> Bool {
        let where_ = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
        return (read(device, where_, UInt32(0)) ?? 0) != 0
    }

    /// Some app is using it (the microphone, here).
    private static func runningSomewhere(_ device: AudioDeviceID) -> Bool {
        let where_ = address(kAudioDevicePropertyDeviceIsRunningSomewhere, kAudioObjectPropertyScopeGlobal)
        return (read(device, where_, UInt32(0)) ?? 0) != 0
    }

    // MARK: camera

    private static func cameraInUse() -> Bool {
        var devices = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &devices, 0, nil, &size) == noErr, size > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &devices, 0, nil, size, &used, &ids) == noErr else { return false }
        return ids.contains { id in
            var running = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
            var value: UInt32 = 0
            var got: UInt32 = 0
            let status = CMIOObjectGetPropertyData(id, &running, 0, nil, UInt32(MemoryLayout<UInt32>.size), &got, &value)
            return status == noErr && value != 0
        }
    }

    // MARK: keyboard

    /// The input source in use, short ("BRITISH"). Main thread only.
    private static func inputSource() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
            let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
        else { return nil }
        let id = Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
        return HostText.inputSource(id: id)
    }

    // MARK: power

    private static func battery() -> (percent: Int, charging: Bool)? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let now = description[kIOPSCurrentCapacityKey] as? Int,
                let full = description[kIOPSMaxCapacityKey] as? Int, full > 0
            else { continue }
            let charging = description[kIOPSIsChargingKey] as? Bool ?? false
            return (now * 100 / full, charging)
        }
        return nil
    }
}
