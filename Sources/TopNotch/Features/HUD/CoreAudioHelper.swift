import AudioToolbox
import CoreAudio
import CoreMediaIO

/// Thin wrappers around the CoreAudio / CoreMediaIO C APIs.
enum CoreAudioHelper {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func defaultDevice(input: Bool) -> AudioDeviceID? {
        var addr = address(input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice)
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &id)
        return status == noErr && id != 0 ? id : nil
    }

    static func allDevices() -> [AudioDeviceID] {
        var addr = address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    static func hasInputStreams(_ device: AudioDeviceID) -> Bool {
        var addr = address(kAudioDevicePropertyStreams, kAudioDevicePropertyScopeInput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(device, &addr, 0, nil, &size) == noErr && size > 0
    }

    static func isRunningSomewhere(_ device: AudioDeviceID) -> Bool {
        var addr = address(kAudioDevicePropertyDeviceIsRunningSomewhere)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &value) == noErr && value != 0
    }

    /// Background listeners that keep the microphone open all the time ("Hey Siri", dictation).
    /// They are not a call and should not light the privacy dot.
    static let ignoredMicrophoneUsers: Set<String> = [
        "com.apple.CoreSpeech",
        "com.apple.corespeechd",
        "com.apple.SpeechRecognitionCore.speechrecognitiond",
        "com.apple.assistantd",
    ]

    struct AudioProcess {
        let bundleID: String
        let input: Bool
        let output: Bool
    }

    /// Processes that are playing or recording right now (macOS 14.2+), or nil if the system
    /// does not offer the per-process list.
    static func audioProcesses() -> [AudioProcess]? {
        var addr = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return nil }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return nil }

        func flag(_ process: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
            var a = address(selector)
            var value: UInt32 = 0
            var s = UInt32(MemoryLayout<UInt32>.size)
            return AudioObjectGetPropertyData(process, &a, 0, nil, &s, &value) == noErr && value != 0
        }

        return ids.compactMap { process in
            let input = flag(process, kAudioProcessPropertyIsRunningInput)
            let output = flag(process, kAudioProcessPropertyIsRunningOutput)
            guard input || output else { return nil }
            var idAddr = address(kAudioProcessPropertyBundleID)
            var bundle: Unmanaged<CFString>?
            var idSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            let id = AudioObjectGetPropertyData(process, &idAddr, 0, nil, &idSize, &bundle) == noErr
                ? (bundle?.takeRetainedValue() as String? ?? "") : ""
            return AudioProcess(bundleID: id, input: input, output: output)
        }
    }

    /// Bundle IDs of the processes recording right now, or nil without the per-process list.
    static func microphoneUsers() -> [String]? {
        audioProcesses()?.filter(\.input).map(\.bundleID)
    }

    /// True when any process, other than always-on system listeners, is recording.
    static func anyMicrophoneInUse() -> Bool {
        if let users = microphoneUsers() {
            return users.contains { !ignoredMicrophoneUsers.contains($0) }
        }
        return allDevices().contains { hasInputStreams($0) && isRunningSomewhere($0) }
    }

    static func volume(_ device: AudioDeviceID, input: Bool = false) -> Float? {
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                           input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput)
        guard AudioObjectHasProperty(device, &addr) else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        return AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &value) == noErr ? value : nil
    }

    @discardableResult
    static func setVolume(_ device: AudioDeviceID, input: Bool, _ value: Float) -> Bool {
        var addr = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
                           input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput)
        var v = value
        return AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &v) == noErr
    }

    static func isMuted(_ device: AudioDeviceID, input: Bool = false) -> Bool? {
        var addr = address(kAudioDevicePropertyMute, input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput)
        guard AudioObjectHasProperty(device, &addr) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &addr, 0, nil, &size, &value) == noErr ? value != 0 : nil
    }

    @discardableResult
    static func setMuted(_ device: AudioDeviceID, input: Bool, _ muted: Bool) -> Bool {
        var addr = address(kAudioDevicePropertyMute, input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput)
        var settable: DarwinBoolean = false
        guard AudioObjectHasProperty(device, &addr),
              AudioObjectIsPropertySettable(device, &addr, &settable) == noErr, settable.boolValue else { return false }
        var v: UInt32 = muted ? 1 : 0
        return AudioObjectSetPropertyData(device, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v) == noErr
    }

    /// True when any process is using any camera.
    static func anyCameraInUse() -> Bool {
        let systemObject = CMIOObjectID(kCMIOObjectSystemObject)
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(systemObject, &addr, 0, nil, &size) == noErr, size > 0 else { return false }
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(systemObject, &addr, 0, nil, size, &used, &ids) == noErr else { return false }

        for id in ids {
            var runAddr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeWildcard),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementWildcard))
            var running: UInt32 = 0
            var got: UInt32 = 0
            if CMIOObjectGetPropertyData(id, &runAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &got, &running) == noErr,
               running != 0 {
                return true
            }
        }
        return false
    }
}
