import Foundation
import LocalAuthentication
import Observation

/// Manages optional Face ID / Touch ID / Device Passcode privacy lock.
@Observable
final class BiometricLockManager {
    var isLocked: Bool = false
    var authErrorMessage: String? = nil

    var biometryDisplayName: String {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return "Passcode"
        }
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "Passcode"
        }
    }

    var biometryIconName: String {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return "lock.fill"
        }
        switch context.biometryType {
        case .faceID: return "faceid"
        case .touchID: return "touchid"
        case .opticID: return "opticid"
        default: return "lock.fill"
        }
    }

    func lockIfEnabled(_ enabled: Bool) {
        if enabled {
            isLocked = true
            authErrorMessage = nil
        }
    }

    func unlock() {
        let context = LAContext()
        context.localizedFallbackTitle = "Use Passcode"
        var error: NSError?

        if context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) {
            let reason = "Unlock TrendScale to view your weight analytics."
            context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { [weak self] success, evalError in
                DispatchQueue.main.async {
                    if success {
                        self?.isLocked = false
                        self?.authErrorMessage = nil
                    } else {
                        self?.authErrorMessage = evalError?.localizedDescription ?? "Authentication failed."
                    }
                }
            }
        } else {
            // Device has no passcode or biometrics configured
            DispatchQueue.main.async {
                self.isLocked = false
                self.authErrorMessage = nil
            }
        }
    }
}
