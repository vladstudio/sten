// Speech-to-text engine using FluidAudio (Parakeet Ultra, on-device).
import FluidAudio
import Foundation

final class TranscriptionEngine {
    static let modelDirectory = AsrModels.defaultCacheDirectory(for: modelVersion)
    private static let modelVersion: AsrModelVersion = .ultra
    private static let legacyVersions: [AsrModelVersion] = [.v2, .v3]

    private var manager: AsrManager?
    private(set) var isReady = false
    private var isLoading = false

    func load() async -> Bool {
        guard !isReady, !isLoading else { return isReady }
        isLoading = true
        defer { isLoading = false }
        do {
            let m = try await AsrModels.downloadAndLoad(version: Self.modelVersion)
            let mgr = AsrManager(config: .default)
            try await mgr.loadModels(m)
            self.manager = mgr
            self.isReady = true
            Self.cleanupOldModels()
            return true
        } catch {
            NSLog("[STEN] model load failed: %@", "\(error)")
            return false
        }
    }

    private static func cleanupOldModels() {
        let fm = FileManager.default
        for version in legacyVersions where version != modelVersion {
            let dir = AsrModels.defaultCacheDirectory(for: version)
            guard fm.fileExists(atPath: dir.path) else { continue }
            do {
                try fm.removeItem(at: dir)
                NSLog("[STEN] removed old model cache: %@", dir.lastPathComponent)
            } catch {
                NSLog("[STEN] failed to remove old model cache %@: %@", dir.lastPathComponent, error.localizedDescription)
            }
        }
    }

    // Transcribe audio samples to text
    func transcribe(_ audio: [Float]) async -> String? {
        guard let manager, !audio.isEmpty else { return nil }
        do {
            var state = try TdtDecoderState()
            return normalize(try await manager.transcribe(audio, decoderState: &state))
        } catch {
            NSLog("[STEN] buffer transcription failed: %@", "\(error)")
            return nil
        }
    }

    // Transcribe audio file to text (streams long files automatically)
    func transcribe(_ url: URL) async -> String? {
        guard let manager else { return nil }
        do {
            var state = try TdtDecoderState()
            return normalize(try await manager.transcribe(url, decoderState: &state))
        } catch {
            NSLog("[STEN] file transcription failed: %@", "\(error)")
            return nil
        }
    }

    private func normalize(_ result: ASRResult) -> String? {
        let text = result.text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
        return text.isEmpty ? nil : text
    }

    func unload() {
        isReady = false
        isLoading = false
        manager = nil
    }
}
