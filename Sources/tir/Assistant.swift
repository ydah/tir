import Foundation
import TirCore

@MainActor
final class Assistant {
    private var process: Process?
    private var task: Task<Void, Never>?

    func cancel() {
        task?.cancel()
        if let process, process.isRunning { process.terminate() }
        process = nil
    }

    func start(_ request: Request, delay: Duration = .zero, allowed: @escaping () -> Bool,
               receive: @escaping (Response) -> Void) {
        cancel()
        task = Task { [weak self] in
            do {
                try await Task.sleep(for: delay)
                guard allowed(), let url = Bundle.main.url(forAuxiliaryExecutable: "tir-assist") else { return }
                let child = Process()
                let input = Pipe(), output = Pipe()
                child.executableURL = url
                child.standardInput = input
                child.standardOutput = output
                child.standardError = FileHandle.nullDevice
                let data = try JSONEncoder().encode(request)
                guard data.count <= 8192 else { return }
                try child.run()
                self?.process = child
                let timeout = Task {
                    try await Task.sleep(for: .seconds(15))
                    if child.isRunning { child.terminate() }
                }
                defer {
                    timeout.cancel()
                    if child.isRunning { child.terminate() }
                }
                _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
                try input.fileHandleForWriting.write(contentsOf: data)
                try input.fileHandleForWriting.close()
                for try await line in output.fileHandleForReading.bytes.lines {
                    guard !Task.isCancelled, allowed() else { return }
                    receive(try JSONDecoder().decode(Response.self, from: Data(line.utf8)))
                }
            } catch is CancellationError {
            } catch {
                logger.debug("tir-assist unavailable")
            }
        }
    }
}
