#if !APPSTORE
// Full edition only.
import CoreAudio
import Foundation
import IOKit
import os
import SleepStewardShared

private let logger = Logger(subsystem: SleepStewardID.appBundleID, category: "audio")

// IOKit message macros are not imported into Swift; values from IOMessage.h.
private let kMsgCanSystemSleep: UInt32 = 0xE000_0270
private let kMsgSystemWillSleep: UInt32 = 0xE000_0280

/// Pauses playback when the Mac goes to sleep with the lid closed and resumes it when the lid
/// opens again, so the short wake that precedes hibernation does not play a fraction of a second
/// of audio. A closed lid alone pauses nothing: the Mac may stay awake and play on.
///
/// Runs in the app (the user's session), not in the root daemon: media playback belongs to the
/// user. Whether audio is playing comes from public CoreAudio ("output device running
/// somewhere"). Pause and play go through the private MediaRemote framework: on macOS 27.2,
/// reading the now-playing state is blocked for third-party apps but sending commands works
/// (verified 2026-11-26, `spike/mediaremote.swift`). If the symbol disappears, this does nothing.
@MainActor
final class AudioPauser {
    /// Time given to the player before the sleep goes on.
    private static let pauseDelay: TimeInterval = 0.5

    /// Decides at sleep time whether pausing applies (setting on, Sleep Steward on, hibernation not "never").
    var shouldPause: () -> Bool = { false }

    private var pausedByUs = false
    private var rootPort: io_connect_t = 0
    private var powerPort: IONotificationPortRef?
    private var powerNotifier: io_object_t = 0
    private var port: IONotificationPortRef?
    private var notifier: io_object_t = 0

    private typealias SendCommand = @convention(c) (UInt32, CFDictionary?) -> Bool
    private static let sendCommand: SendCommand? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY),
              let symbol = dlsym(handle, "MRMediaRemoteSendCommand") else { return nil }
        return unsafeBitCast(symbol, to: SendCommand.self)
    }()
    private static let commandPlay: UInt32 = 0   // kMRPlay
    private static let commandPause: UInt32 = 1  // kMRPause

    func start() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        IONotificationPortSetDispatchQueue(port, .main)
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(root) }
        let context = Unmanaged.passUnretained(self).toOpaque()
        // kIOPMMessageClamshellStateChange, bit 0 = closed (see the daemon's SystemPower.swift).
        IOServiceAddInterestNotification(port, root, kIOGeneralInterest, { context, _, message, argument in
            guard message == 0xE003_4100, let context else { return }
            let closed = UInt(bitPattern: argument) & 1 != 0
            let pauser = Unmanaged<AudioPauser>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { pauser.lidChanged(closed: closed) }
        }, context, &notifier)
        startWatchingSleep(context)
    }

    private func startWatchingSleep(_ context: UnsafeMutableRawPointer) {
        rootPort = IORegisterForSystemPower(context, &powerPort, { context, _, message, argument in
            guard let context else { return }
            let pauser = Unmanaged<AudioPauser>.fromOpaque(context).takeUnretainedValue()
            let token = Int(bitPattern: argument)
            MainActor.assumeIsolated { pauser.powerChanged(message: message, token: token) }
        }, &powerNotifier)
        if let powerPort, rootPort != 0 {
            IONotificationPortSetDispatchQueue(powerPort, .main)
        } else {
            logger.error("IORegisterForSystemPower failed")
        }
    }

    /// Every "can sleep" and "will sleep" message must be answered, or macOS waits 30 s.
    private func powerChanged(message: UInt32, token: Int) {
        let rootPort = rootPort
        switch message {
        case kMsgCanSystemSleep:
            IOAllowPowerChange(rootPort, token)
        case kMsgSystemWillSleep:
            guard pause() else {
                IOAllowPowerChange(rootPort, token)
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.pauseDelay) {
                IOAllowPowerChange(rootPort, token)
            }
        default:
            break
        }
    }

    /// Whether a pause command went out. Later sleeps of the same closed lid find nothing playing.
    private func pause() -> Bool {
        guard Self.lidClosed(), shouldPause() else { return false }
        guard Self.outputRunning() else {
            logger.notice("sleep with the lid closed: no audio playing")
            return false
        }
        guard let send = Self.sendCommand else {
            logger.error("sleep with the lid closed: MediaRemote unavailable, audio not paused")
            return false
        }
        let sent = send(Self.commandPause, nil)
        pausedByUs = pausedByUs || sent
        logger.notice("sleep with the lid closed: pause sent (\(sent, privacy: .public))")
        return sent
    }

    private static func lidClosed() -> Bool {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(root) }
        return IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Bool ?? false
    }

    private func lidChanged(closed: Bool) {
        if !closed, pausedByUs {  // repeated messages during wakes find it false
            pausedByUs = false
            // The lid-open message arrives early in the wake; give audio devices a moment.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                let sent = Self.sendCommand?(Self.commandPlay, nil) ?? false
                logger.notice("lid opened: play sent (\(sent, privacy: .public))")
            }
        }
    }

    /// Some process is outputting audio on the default output device.
    private static func outputRunning() -> Bool {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr
        else { return false }
        var running = UInt32(0)
        size = UInt32(MemoryLayout<UInt32>.size)
        address.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr else { return false }
        return running != 0
    }
}
#endif
