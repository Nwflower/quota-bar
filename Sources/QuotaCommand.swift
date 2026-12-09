import Foundation

enum QuotaCommand {
    struct Result: Sendable {
        let status: Int32
        let output: Data
        let errorOutput: Data
    }

    static func run(
        _ executable: URL,
        _ arguments: [String],
        environment overrides: [String: String],
        directory: URL? = nil,
        timeout seconds: TimeInterval = 20
    ) throws -> Result {
        let output = try captureFile()
        let errorOutput = try captureFile()
        defer {
            try? output.close()
            try? errorOutput.close()
        }

        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.currentDirectoryURL = directory
        var environment = ProcessInfo.processInfo.environment
        environment["NO_COLOR"] = "1"
        environment.merge(overrides) { _, value in value }
        process.environment = environment
        process.standardOutput = output
        process.standardError = errorOutput
        process.standardInput = FileHandle.nullDevice
        try process.run()

        let timeout = DispatchWorkItem {
            if process.isRunning { process.terminate() }
        }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + seconds, execute: timeout)
        defer { timeout.cancel() }

        process.waitUntilExit()
        try output.seek(toOffset: 0)
        try errorOutput.seek(toOffset: 0)
        return Result(
            status: process.terminationStatus,
            output: try output.read(upToCount: 1_048_576) ?? Data(),
            errorOutput: try errorOutput.read(upToCount: 16_384) ?? Data()
        )
    }

    // Keep the capture anonymous and avoid waiting for EOF from child processes.
    private static func captureFile() throws -> FileHandle {
        var path = FileManager.default.temporaryDirectory
            .appendingPathComponent("quota-bar.XXXXXX")
            .path
            .utf8CString
        return try path.withUnsafeMutableBufferPointer { bytes in
            let descriptor = mkstemp(bytes.baseAddress!)
            guard descriptor >= 0 else { throw POSIXError(.EIO) }
            if unlink(bytes.baseAddress!) != 0 {
                close(descriptor)
                throw POSIXError(.EIO)
            }
            return FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        }
    }
}
