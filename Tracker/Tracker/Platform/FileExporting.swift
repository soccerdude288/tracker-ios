// FileExporting.swift — the export/share seam (`FileExporting {
// write(data:suggestedName:) async throws -> URL }`). Production writes to
// a temp dir and the UI hands the URL to ShareLink (the share sheet itself
// is a thin shell); tests run against the bytes/URL, never the sheet.

import Foundation

protocol FileExporting: Sendable {
    /// Writes `data` under `suggestedName`, returns the file URL.
    func write(data: Data, suggestedName: String) async throws -> URL
}

/// Production conformance: `tmp/exports/<name>`, atomic overwrite — the
/// filename is the user-visible suggested name, so re-exporting in the same
/// month replaces the previous file instead of multiplying.
struct TempDirExporter: FileExporting {
    func write(data: Data, suggestedName: String) async throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("exports", isDirectory: true)
        try FileManager.default.createDirectory(
            at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(suggestedName)
        try data.write(to: url, options: .atomic)
        return url
    }
}
