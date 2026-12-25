import Darwin
import Foundation

struct FileOutputManager {
    func stagingDirectory(in directory: URL) throws -> URL {
        let staging = directory.appendingPathComponent(".dropconvert-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(
                at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]
            )
        } catch where ConversionError.isPermissionError(error) {
            throw ConversionError.outputPermissionDenied
        }
        return staging
    }

    func publish(_ staged: URL, for request: ConversionRequest) throws -> URL {
        let format = request.outputFormat
        let baseName = request.input.url.deletingPathExtension().lastPathComponent
            + (format == .transparentPNG ? "-누끼" : "")
        var index = 1
        while true {
            let suffix = index == 1 ? "" : " (\(index))"
            let output = request.outputDirectory.appendingPathComponent("\(baseName)\(suffix).\(format.fileExtension)")
            if renamex_np(staged.path, output.path, UInt32(RENAME_EXCL)) == 0 { return output }
            let code = errno
            if code == ENOTSUP {
                if try copyExclusively(staged, to: output) { return output }
            } else if code != EEXIST {
                throw outputError(code)
            }
            index += 1
        }
    }

    private func copyExclusively(_ staged: URL, to output: URL) throws -> Bool {
        // shortcut: The fallback is visible during copying on volumes without RENAME_EXCL. Use atomic rename where supported.
        let source = try FileHandle(forReadingFrom: staged)
        defer { try? source.close() }
        let descriptor = open(output.path, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else {
            let code = errno
            if code == EEXIST { return false }
            throw outputError(code)
        }
        let copied = fcopyfile(source.fileDescriptor, descriptor, nil, copyfile_flags_t(COPYFILE_DATA))
        let copyError = errno
        let closed = close(descriptor)
        let closeError = errno
        if copied != 0 || closed != 0 {
            try? FileManager.default.removeItem(at: output)
            throw outputError(copied != 0 ? copyError : closeError)
        }
        return true
    }

    private func outputError(_ code: Int32) -> any Error {
        let error = NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        if ConversionError.isPermissionError(error) { return ConversionError.outputPermissionDenied }
        return error
    }
}
