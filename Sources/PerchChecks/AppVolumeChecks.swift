import Foundation
import PerchCore

@MainActor func runAppVolumeChecks() {
    suite("group helpers under their app") {
        let apps = [RegularApp(pid: 10, bundleID: "com.brave.Browser", name: "Brave"),
                    RegularApp(pid: 20, bundleID: "com.apple.Music", name: "Music")]
        let procs = [AudioProcessInfo(pid: 11, bundleID: "com.brave.Browser.helper", isRunningOutput: true),
                     AudioProcessInfo(pid: 12, bundleID: "com.brave.Browser.helper.renderer", isRunningOutput: false),
                     AudioProcessInfo(pid: 20, bundleID: "com.apple.Music", isRunningOutput: true),
                     AudioProcessInfo(pid: 99, bundleID: "local.perch.app", isRunningOutput: true),
                     AudioProcessInfo(pid: 30, bundleID: "com.example.daemon", isRunningOutput: true)]
        let g = AppVolumeRules.group(processes: procs, apps: apps, ownPID: 99)
        expectEqual(g.map(\.id), ["com.brave.Browser", "com.apple.Music"], "sorted by name; Perch and non-app daemons left out")
        expectEqual(g.first { $0.id == "com.brave.Browser" }?.pids, [11, 12], "every helper captured")
        expectEqual(g.first { $0.id == "com.brave.Browser" }?.playing, true, "any helper playing")
        expectEqual(g.first { $0.id == "com.brave.Browser" }?.name, "Brave")
        let noID = AppVolumeRules.group(processes: [AudioProcessInfo(pid: 7, bundleID: nil, isRunningOutput: true)], apps: [], ownPID: 1)
        expectEqual(noID.map(\.id), [], "a process with no app (afplay) isn't listed")
    }
    suite("prefix match needs a dot boundary") {
        let g = AppVolumeRules.group(processes: [AudioProcessInfo(pid: 5, bundleID: "com.apple.MusicRecognition", isRunningOutput: true)],
                                     apps: [RegularApp(pid: 20, bundleID: "com.apple.Music", name: "Music")], ownPID: 1)
        expectEqual(g.map(\.id), [], "not Music's helper, and not an app of its own")
    }
    suite("session only when turned down and running") {
        expect(!AppVolumeRules.needsSession(level: 1, muted: false, running: true), "full volume: untouched")
        expect(AppVolumeRules.needsSession(level: 0.4, muted: false, running: true))
        expect(AppVolumeRules.needsSession(level: 1, muted: true, running: true))
        expect(!AppVolumeRules.needsSession(level: 0.4, muted: false, running: false), "quit: tear down")
        expect(AppVolumeRules.needsSession(level: 0.4, muted: false, running: true, quietFor: 60), "short pause keeps it")
        expect(!AppVolumeRules.needsSession(level: 0.4, muted: false, running: true, quietFor: 301), "long idle: let the device sleep")
    }
    suite("listed while playing, for the grace, or while turned down") {
        let t = Date(timeIntervalSince1970: 1000)
        let a = AudioApp(id: "x", name: "X", pids: [1], playing: false)
        expect(AppVolumeRules.listed(app: a, quietSince: t, now: t.addingTimeInterval(2.9), level: 1, muted: false))
        expect(!AppVolumeRules.listed(app: a, quietSince: t, now: t.addingTimeInterval(3.1), level: 1, muted: false))
        expect(AppVolumeRules.listed(app: a, quietSince: t, now: t.addingTimeInterval(60), level: 0.5, muted: false))
        expect(AppVolumeRules.listed(app: a, quietSince: t, now: t.addingTimeInterval(60), level: 1, muted: true))
        expect(AppVolumeRules.listed(app: AudioApp(id: "y", name: "Y", pids: [2], playing: true), quietSince: nil, now: t,
                                     level: 1, muted: false), "playing")
    }
    suite("levels: defaults, clamp, mute restores") {
        var l = AppVolumeLevels(levels: [:], muted: [])
        expectEqual(l.level("a"), 1)
        l.set(0.4, for: "a"); expectEqual(l.level("a"), 0.4); expectEqual(l.effectiveGain("a"), 0.4)
        l.toggleMute("a"); expectEqual(l.effectiveGain("a"), 0); expectEqual(l.level("a"), 0.4, "level kept under mute")
        l.toggleMute("a"); expectEqual(l.effectiveGain("a"), 0.4, "unmute returns to 40 %")
        l.set(1.7, for: "a"); expectEqual(l.level("a"), 1); expect(l.levels["a"] == nil, "100 % not stored")
        l.toggleMute("b"); l.set(0.3, for: "b"); expect(!l.muted.contains("b"), "dragging up unmutes")
        l.set(-1, for: "c"); expectEqual(l.level("c"), 0)
    }
    suite("quiet grace starts only when an app stops playing") {
        let t = Date(timeIntervalSince1970: 1000)
        expectEqual(AppVolumeRules.quietSince(previous: nil, wasPlaying: nil, playing: false, now: t), nil, "first seen quiet: no grace")
        expectEqual(AppVolumeRules.quietSince(previous: nil, wasPlaying: false, playing: false, now: t), nil, "never played")
        expectEqual(AppVolumeRules.quietSince(previous: nil, wasPlaying: true, playing: false, now: t), t, "just stopped")
        let earlier = t.addingTimeInterval(-1)
        expectEqual(AppVolumeRules.quietSince(previous: earlier, wasPlaying: false, playing: false, now: t), earlier, "keeps counting")
        expectEqual(AppVolumeRules.quietSince(previous: earlier, wasPlaying: false, playing: true, now: t), nil, "playing again")
    }
    suite("only the tap's input stream is switched on (never the headset mic)") {
        expectEqual(AppVolumeRules.inputStreamUsage(streamCount: 1, tapStreams: 1), [true], "speakers: tap only")
        expectEqual(AppVolumeRules.inputStreamUsage(streamCount: 2, tapStreams: 1), [false, true], "AirPods: mic off, tap on")
        expectEqual(AppVolumeRules.inputStreamUsage(streamCount: 3, tapStreams: 1), [false, false, true])
        expectEqual(AppVolumeRules.inputStreamUsage(streamCount: 0, tapStreams: 1), [])
    }
    suite("session changes: update in place, never off-then-on") {
        typealias C = AppVolumeRules.SessionChange
        expectEqual(AppVolumeRules.sessionChange(running: nil, wantPIDs: [1], outputUID: "spk"), C.start)
        expectEqual(AppVolumeRules.sessionChange(running: ([1], "spk"), wantPIDs: nil, outputUID: "spk"), C.stop)
        expectEqual(AppVolumeRules.sessionChange(running: ([1], "spk"), wantPIDs: [1], outputUID: "spk"), C.keep)
        expectEqual(AppVolumeRules.sessionChange(running: ([1], "spk"), wantPIDs: [1, 2], outputUID: "spk"), C.updateProcesses,
                    "new Brave helper: retarget the tap, no rebuild")
        expectEqual(AppVolumeRules.sessionChange(running: ([1], "spk"), wantPIDs: [1], outputUID: "airpods"), C.moveOutput,
                    "new output: start there first, then stop the old one")
        expectEqual(AppVolumeRules.sessionChange(running: ([1], "spk"), wantPIDs: [1], outputUID: nil), C.stop, "no output")
        expectEqual(AppVolumeRules.sessionChange(running: nil, wantPIDs: [1], outputUID: nil), C.keep, "nothing to start on")
    }
    suite("blocked capture: a playing app whose tap stays silent") {
        expect(!AppVolumeRules.captureBlocked(sawSignal: false, playingFor: 1), "too soon")
        expect(AppVolumeRules.captureBlocked(sawSignal: false, playingFor: 3))
        expect(!AppVolumeRules.captureBlocked(sawSignal: true, playingFor: 30))
    }
}
