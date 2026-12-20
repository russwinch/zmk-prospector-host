import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Something that went wrong, said for the menu.
public struct HostError: Error, LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

enum Fetch {
    static func request(_ url: URL) -> URLRequest {
        // GitHub lets its answers be kept for a minute, which would hide a new release.
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        if let token = ProcessInfo.processInfo.environment["GITHUB_TOKEN"], !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    static func data(_ request: URLRequest) async throws -> Data {
        let host = request.url?.host ?? "the server"
        return try await withCheckedThrowingContinuation { continuation in
            URLSession.shared.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: HostError("Couldn't reach \(host): \(error.localizedDescription)"))
                } else if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                    continuation.resume(throwing: HostError("\(host) said no (error \(http.statusCode))."))
                } else {
                    continuation.resume(returning: data ?? Data())
                }
            }.resume()
        }
    }
}
