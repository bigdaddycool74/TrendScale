import SwiftUI

struct LockScreenOverlay: View {
    let lockManager: BiometricLockManager
    let accent: Color

    var body: some View {
        ZStack {
            AmoledPalette.background.ignoresSafeArea()

            VStack(spacing: 24) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.15))
                        .frame(width: 96, height: 96)

                    Image(systemName: lockManager.biometryIconName)
                        .font(.system(size: 40, weight: .medium))
                        .foregroundStyle(accent)
                }

                VStack(spacing: 8) {
                    Text("TrendScale Locked")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(AmoledPalette.primaryText)

                    Text("Authenticate with \(lockManager.biometryDisplayName) to view your weight analytics.")
                        .font(.subheadline)
                        .foregroundStyle(AmoledPalette.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }

                if let err = lockManager.authErrorMessage {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(AmoledPalette.negativeRed)
                        .padding(.horizontal, 24)
                        .multilineTextAlignment(.center)
                }

                Button {
                    lockManager.unlock()
                } label: {
                    Label("Unlock with \(lockManager.biometryDisplayName)", systemImage: lockManager.biometryIconName)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 14)
                        .background(accent, in: Capsule())
                }
                .padding(.top, 8)
            }
        }
        .onAppear {
            lockManager.unlock()
        }
    }
}
