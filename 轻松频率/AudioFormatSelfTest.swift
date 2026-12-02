#if DEBUG
import AVFoundation
import Darwin
import Foundation

/// Opt-in simulator regression check; never runs in the normal App or Release builds.
/// Run with the launch argument --verify-audio-formats and inspect FORMAT_CHECK output.
@MainActor
enum AudioFormatSelfTest {
    static func runIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("--verify-audio-formats") else { return }
        Task {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            try? AVAudioSession.sharedInstance().setActive(true)
            let files = (Bundle.main.urls(forResourcesWithExtension: nil, subdirectory: "FormatChecks") ?? [])
                .filter { url in
                    let name = url.lastPathComponent
                    return !name.hasPrefix(".") && !["md", "txt", "json"].contains(url.pathExtension.lowercased())
                }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            var failures = checkAudioLibrary() ? 0 : 1
            for url in files {
                let name = url.lastPathComponent
                let expectsUnsupported = name.hasPrefix("unsupported-")
                do {
                    let player = try AVAudioPlayer(contentsOf: url)
                    player.volume = 0
                    guard player.prepareToPlay(), player.play() else {
                        throw NSError(domain: "AudioFormatSelfTest", code: 1)
                    }
                    player.stop()
                    if expectsUnsupported {
                        failures += 1
                        print("FORMAT_CHECK|\(name)|UNEXPECTED_SUPPORT|请更新不支持编码说明")
                    } else {
                        print("FORMAT_CHECK|\(name)|PASS|duration=\(player.duration)")
                    }
                } catch {
                    if expectsUnsupported {
                        print("FORMAT_CHECK|\(name)|EXPECTED_UNSUPPORTED|\(error.localizedDescription)")
                    } else {
                        failures += 1
                        print("FORMAT_CHECK|\(name)|FAIL|\(error.localizedDescription)")
                    }
                }
            }
            print("FORMAT_CHECK_DONE|files=\(files.count)|failures=\(failures)")
            fflush(stdout)
            exit(failures == 0 && !files.isEmpty ? 0 : 1)
        }
    }

    private static func checkAudioLibrary() -> Bool {
        do {
            let live = SoundTrack.tracks(in: .main)
            guard let sleep2 = live.first(where: {
                $0.id == "sleep2" && ["wav", "m4a"].contains($0.resourceExtension) && $0.audioURL != nil
            }) else {
                print("FORMAT_CHECK|catalog-existing-sleep2|FAIL")
                return false
            }
            guard let mp3 = Bundle.main.url(forResource: "mp3", withExtension: "mp3", subdirectory: "FormatChecks"),
                  let flac = Bundle.main.url(forResource: "flac", withExtension: "flac", subdirectory: "FormatChecks") else {
                print("FORMAT_CHECK|catalog-fixtures|FAIL|missing fixture files")
                return false
            }
            let root = FileManager.default.temporaryDirectory
                .appendingPathComponent("AudioCatalogChecks-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: root) }
            let sleepFolder = root.appendingPathComponent("Audio/01 睡眠", isDirectory: true)
            let otherFolder = root.appendingPathComponent("Audio/05 其他", isDirectory: true)
            try FileManager.default.createDirectory(at: sleepFolder, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: otherFolder, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: mp3, to: sleepFolder.appendingPathComponent("睡眠3.mp3"))
            try FileManager.default.copyItem(at: flac, to: otherFolder.appendingPathComponent("环境.flac"))
            guard let testBundle = Bundle(url: root) else {
                print("FORMAT_CHECK|catalog-auto-discovery|FAIL|cannot create test bundle")
                return false
            }
            let discovered = SoundTrack.tracks(in: testBundle)
            guard discovered.contains(where: {
                $0.title == "睡眠3" && $0.category == "01 睡眠" && $0.resourceExtension == "mp3"
            }), discovered.contains(where: {
                $0.title == "环境" && $0.category == "05 其他" && $0.resourceExtension == "flac"
            }) else {
                print("FORMAT_CHECK|catalog-auto-discovery|FAIL|\(discovered.map(\.title))")
                return false
            }
            print("FORMAT_CHECK|catalog-existing-sleep2|PASS|\(sleep2.resourceExtension)")
            print("FORMAT_CHECK|catalog-auto-discovery|PASS|new mp3 and flac files require no catalog edit")
            return true
        } catch {
            print("FORMAT_CHECK|catalog-auto-discovery|FAIL|\(error.localizedDescription)")
            return false
        }
    }
}
#endif
