import Foundation

struct Components: Decodable {
    let cpuPower: Double?
    let gpuPower: Double?
    let anePower: Double?
    let chipPower: Double?
    let ramPower: Double?
    let displayPower: Double?

    static func decode(_ data: Data) -> Components? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode(Self.self, from: data)
    }

    private static func helper(samples: Int) -> (Process, FileHandle) {
        let process = Process()
        let output = Pipe()
        process.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/macmon")
        process.arguments = ["pipe", "-s", String(samples), "-i", "2000"]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        return (process, output.fileHandleForReading)
    }

    static func snapshot() -> Components? {
        let (process, handle) = helper(samples: 1)
        do {
            try process.run()
            return decode(handle.readDataToEndOfFile())
        } catch {
            return nil
        }
    }

    // The owner cancels this task on close. Cancellation also unblocks the pipe.
    static func monitor(update: @MainActor @Sendable (Components?) -> Void) async {
        let (process, handle) = helper(samples: 0)
        do {
            try process.run()
            defer { if process.isRunning { process.terminate() } }
            try await withTaskCancellationHandler {
                for try await line in handle.bytes.lines {
                    try Task.checkCancellation()
                    await update(decode(Data(line.utf8)))
                }
            } onCancel: {
                if process.isRunning { process.terminate() }
            }
        } catch {
            if Task.isCancelled { return }
        }
        if !Task.isCancelled { await update(nil) }
    }
}
