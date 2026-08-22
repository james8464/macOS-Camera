import Foundation

nonisolated enum SaveDirectoryAccessScope: Equatable, Sendable {
    case notRequired
    case bookmarked(URL)
    case unavailable
}

nonisolated enum SaveDirectoryAccessDisposition: Equatable, Sendable {
    case notRequired
    case granted
    case unavailable

    var canConfirmFileAbsence: Bool {
        self != .unavailable
    }
}

nonisolated struct SaveDirectoryAccessResult<Value> {
    let value: Value
    let disposition: SaveDirectoryAccessDisposition
}

nonisolated enum SaveDirectoryAccess {
    static func scope(
        for targetURL: URL,
        directoryURL: URL?,
        requiresSecurityScope: Bool
    ) -> SaveDirectoryAccessScope {
        guard let directoryURL,
              directoryURL.containsFileURL(targetURL)
        else { return .unavailable }
        return requiresSecurityScope ? .bookmarked(directoryURL) : .notRequired
    }

    static func perform<Value>(
        scope: SaveDirectoryAccessScope,
        startAccessing: (URL) -> Bool,
        stopAccessing: (URL) -> Void,
        operation: () throws -> Value
    ) rethrows -> SaveDirectoryAccessResult<Value> {
        switch scope {
        case .notRequired:
            return SaveDirectoryAccessResult(
                value: try operation(),
                disposition: .notRequired
            )
        case .unavailable:
            return SaveDirectoryAccessResult(
                value: try operation(),
                disposition: .unavailable
            )
        case .bookmarked(let directory):
            let didStartAccess = startAccessing(directory)
            defer {
                if didStartAccess {
                    stopAccessing(directory)
                }
            }
            return SaveDirectoryAccessResult(
                value: try operation(),
                disposition: didStartAccess ? .granted : .unavailable
            )
        }
    }

    static func perform<Value>(
        scope: SaveDirectoryAccessScope,
        operation: () throws -> Value
    ) rethrows -> SaveDirectoryAccessResult<Value> {
        try perform(
            scope: scope,
            startAccessing: { $0.startAccessingSecurityScopedResource() },
            stopAccessing: { $0.stopAccessingSecurityScopedResource() },
            operation: operation
        )
    }
}

nonisolated private extension URL {
    func containsFileURL(_ candidate: URL) -> Bool {
        let directoryComponents = standardizedFileURL.pathComponents
        let candidateComponents = candidate.standardizedFileURL.pathComponents
        guard candidateComponents.count >= directoryComponents.count else { return false }
        return candidateComponents.prefix(directoryComponents.count).elementsEqual(directoryComponents)
    }
}
