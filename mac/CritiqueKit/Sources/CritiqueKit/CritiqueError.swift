import Foundation
import Supabase

/// An error with a short message that the UI can show as it is.
public enum CritiqueError: LocalizedError, Equatable {
    case signedOut
    case noNetwork
    case invalidTitle(String)
    /// A message from the database, for example from `raise exception` in an RPC.
    case server(String)

    public var errorDescription: String? {
        switch self {
        case .signedOut: "You are signed out."
        case .noNetwork: "No network."
        case .invalidTitle(let message), .server(let message): message
        }
    }

    // PostgREST codes for a missing or expired session. 42501 is "permission denied",
    // which the anon role gets for the RPCs (only authenticated can execute them).
    private static let signedOutCodes: Set<String> = ["42501", "PGRST301", "PGRST302"]
    private static let noNetworkCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .networkConnectionLost, .timedOut,
        .cannotFindHost, .cannotConnectToHost, .dataNotAllowed,
    ]

    static func from(_ error: Error) -> CritiqueError {
        switch error {
        case let error as CritiqueError:
            return error
        case let error as URLError where noNetworkCodes.contains(error.code):
            return .noNetwork
        case AuthError.sessionMissing:
            return .signedOut
        case let error as PostgrestError:
            return signedOutCodes.contains(error.code ?? "") ? .signedOut : .server(error.message)
        default:
            return .server(error.localizedDescription)
        }
    }
}
