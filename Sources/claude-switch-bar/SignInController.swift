import Foundation
import ProfileKit

/// Runs one sign-in at a time off the main thread. Used from the main thread only.
final class SignInController {
    private final class CancelFlag {
        private let lock = NSLock()
        private var value = false
        var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
        func set() { lock.lock(); value = true; lock.unlock() }
    }

    private(set) var profileName: String?
    private var cancelFlag = CancelFlag()

    var isRunning: Bool { profileName != nil }

    /// `completion` gets the error, if any, and warnings about apps that did not reopen.
    func start(_ signIn: ProfileSignIn, profile: Profile,
               completion: @escaping (Error?, [String]) -> Void) {
        guard !isRunning else { return }
        let flag = CancelFlag()
        cancelFlag = flag
        profileName = profile.name
        DispatchQueue.global(qos: .userInitiated).async {
            var warnings: [String] = []
            var failure: Error?
            do {
                try signIn.run(profile, isCancelled: { flag.isSet }, warn: { warnings.append($0) })
            } catch {
                failure = error
            }
            DispatchQueue.main.async { [warnings, failure] in
                self.profileName = nil
                completion(failure, warnings)
            }
        }
    }

    /// The other apps reopen before `completion` is called.
    func cancel() { cancelFlag.set() }
}
