import SwiftUI

/// Custom vector logo matching the Polaroid darkroom aesthetic of the macOS app icon.
struct AppLogoView: View {
    var size: CGFloat = 104

    var body: some View {
        ZStack {
            // Rounded darkroom tile backdrop
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.16, green: 0.18, blue: 0.23),
                            Color(red: 0.07, green: 0.08, blue: 0.11)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                        .stroke(Color.white.opacity(0.15), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.35), radius: size * 0.14, x: 0, y: size * 0.07)

            // Crisp Polaroid print card
            VStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    // Warm Kodak Gold sunset sky
                    LinearGradient(
                        colors: [
                            Color(red: 0.16, green: 0.34, blue: 0.46),
                            Color(red: 0.90, green: 0.56, blue: 0.28),
                            Color(red: 0.98, green: 0.80, blue: 0.42)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    // Aperture sun
                    Circle()
                        .fill(Color(red: 1.0, green: 0.95, blue: 0.80).opacity(0.92))
                        .frame(width: size * 0.17, height: size * 0.17)
                        .offset(x: size * 0.08, y: -size * 0.18)

                    // Mountain silhouette
                    MountainSilhouetteShape()
                        .fill(Color(red: 0.11, green: 0.14, blue: 0.18).opacity(0.95))
                        .frame(height: size * 0.22)
                }
                .clipShape(RoundedRectangle(cornerRadius: size * 0.02, style: .continuous))
                .padding(.top, size * 0.045)
                .padding(.horizontal, size * 0.045)

                // Polaroid chin with crisp EXIF mark
                Text("ISO 400  f/2.8")
                    .font(.custom("Menlo-Bold", size: max(6, size * 0.056)))
                    .foregroundStyle(Color.black.opacity(0.88))
                    .frame(height: size * 0.16)
            }
            .frame(width: size * 0.64, height: size * 0.72)
            .background(
                RoundedRectangle(cornerRadius: size * 0.04, style: .continuous)
                    .fill(Color(red: 0.985, green: 0.982, blue: 0.972))
                    .shadow(color: .black.opacity(0.4), radius: size * 0.05, x: 0, y: size * 0.02)
            )
        }
        .frame(width: size, height: size)
    }
}

private struct MountainSilhouetteShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY * 0.45))
        path.addLine(to: CGPoint(x: rect.width * 0.36, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.width * 0.64, y: rect.maxY * 0.50))
        path.addLine(to: CGPoint(x: rect.width * 0.84, y: rect.maxY * 0.22))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY * 0.58))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// Startup splash screen introducing PhotoBatchStamp with a custom logo, feature overview, and Continue button.
struct WelcomeSplashView: View {
    @Binding var showOnStartup: Bool
    let onContinue: () -> Void
    let onImportAndContinue: () -> Void

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(nsColor: .windowBackgroundColor),
                    Color(nsColor: .underPageBackgroundColor)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer(minLength: 10)

                // Hero Logo + Title
                VStack(spacing: 14) {
                    AppLogoView(size: 112)

                    VStack(spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("PhotoBatchStamp")
                                .font(.system(size: 30, weight: .bold, design: .default))
                            Text("v\(appVersion)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.14), in: Capsule())
                        }

                        Text("Analog-inspired EXIF borders, burned-in optical stamps, film looks, and batch photo export for macOS.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 480)
                    }
                }

                // Feature Overview Card
                VStack(alignment: .leading, spacing: 14) {
                    FeatureRow(
                        icon: "photo.artframe",
                        tint: .blue,
                        title: "Polaroid Borders & Burned-In Optical Stamps",
                        detail: "Add thin-side Polaroid chins or full-bleed optical stamps with captions, EXIF capture dates, and exposure settings on one crisp line."
                    )
                    FeatureRow(
                        icon: "camera.filters",
                        tint: .orange,
                        title: "Kodak-Inspired Film Style Filters",
                        detail: "Grade your photos with Gold 200, UltraMax 400, Portra 400 & 800, Tri-X 400, and Ektachrome E100 with adjustable strength."
                    )
                    FeatureRow(
                        icon: "sparkles.rectangle.stack",
                        tint: .purple,
                        title: "Vision AI Auto-Crop & Clean Straightening",
                        detail: "Frame subjects automatically using on-device Apple Vision or straighten horizons with automatic edge trimming."
                    )
                    FeatureRow(
                        icon: "square.and.arrow.up.on.square",
                        tint: .green,
                        title: "Single-Photo & Concurrent Batch Export",
                        detail: "Drop photos or folders, preview live changes, and export JPEG, PNG, or HEIF while preserving EXIF metadata."
                    )
                }
                .padding(20)
                .frame(maxWidth: 540)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Actions & Startup Preference
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        Button {
                            onImportAndContinue()
                        } label: {
                            Label("Import Photos…", systemImage: "folder.badge.plus")
                                .frame(minWidth: 140)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)

                        Button {
                            onContinue()
                        } label: {
                            Text("Continue")
                                .fontWeight(.semibold)
                                .frame(minWidth: 160)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .keyboardShortcut(.defaultAction)
                    }

                    Toggle("Show welcome screen on startup", isOn: $showOnStartup)
                        .toggleStyle(.checkbox)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 10)
            }
            .padding(32)
        }
    }
}

private struct FeatureRow: View {
    let icon: String
    let tint: Color
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
