import SwiftUI

/// Custom precision camera-aperture + Polaroid darkroom emblem used on the splash screen and brand header.
struct AppLogoView: View {
    var size: CGFloat = 104

    var body: some View {
        ZStack {
            // Deep darkroom badge with subtle warm rim highlight
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.17, green: 0.19, blue: 0.25),
                            Color(red: 0.06, green: 0.07, blue: 0.10)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.98, green: 0.74, blue: 0.36).opacity(0.65),
                                    Color.white.opacity(0.12)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: max(1, size * 0.015)
                        )
                )
                .shadow(color: .black.opacity(0.5), radius: size * 0.14, x: 0, y: size * 0.07)

            // Crisp Polaroid print card inside badge
            VStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    LinearGradient(
                        colors: [
                            Color(red: 0.12, green: 0.33, blue: 0.46),
                            Color(red: 0.89, green: 0.52, blue: 0.24),
                            Color(red: 0.99, green: 0.80, blue: 0.40)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    // Geometric aperture-blade sun crest
                    ApertureSunGlyph(size: size * 0.21)
                        .offset(x: size * 0.09, y: -size * 0.17)

                    MountainSilhouetteShape()
                        .fill(Color(red: 0.09, green: 0.12, blue: 0.16).opacity(0.96))
                        .frame(height: size * 0.22)
                }
                .clipShape(RoundedRectangle(cornerRadius: size * 0.02, style: .continuous))
                .padding(.top, size * 0.045)
                .padding(.horizontal, size * 0.045)

                if size >= 84 {
                    Text("ISO 400  f/2.8")
                        .font(.custom("Menlo-Bold", size: size * 0.054))
                        .foregroundStyle(Color.black.opacity(0.92))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, size * 0.04)
                        .frame(height: size * 0.16)
                } else {
                    Text("ISO 400")
                        .font(.custom("Menlo-Bold", size: max(4.5, size * 0.088)))
                        .foregroundStyle(Color.black.opacity(0.92))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, size * 0.04)
                        .frame(height: size * 0.17)
                }
            }
            .frame(width: size * 0.64, height: size * 0.72)
            .background(
                RoundedRectangle(cornerRadius: size * 0.04, style: .continuous)
                    .fill(Color(red: 0.99, green: 0.985, blue: 0.97))
                    .shadow(color: .black.opacity(0.42), radius: size * 0.05, x: 0, y: size * 0.02)
            )
        }
        .frame(width: size, height: size)
    }
}

/// Custom 6-blade geometric camera aperture sun glyph.
private struct ApertureSunGlyph: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red: 1.0, green: 0.94, blue: 0.76).opacity(0.95))
                .frame(width: size, height: size)
                .shadow(color: Color(red: 1.0, green: 0.78, blue: 0.35).opacity(0.6), radius: size * 0.22)

            ForEach(0..<6, id: \.self) { idx in
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color(red: 0.85, green: 0.45, blue: 0.18).opacity(0.32))
                    .frame(width: size * 0.42, height: max(1, size * 0.055))
                    .offset(x: size * 0.14, y: -size * 0.18)
                    .rotationEffect(.degrees(Double(idx) * 60.0))
            }

            Circle()
                .stroke(Color(red: 0.88, green: 0.50, blue: 0.20).opacity(0.38), lineWidth: max(0.8, size * 0.05))
                .frame(width: size * 0.48, height: size * 0.48)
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

/// Decorative subtle 35mm film sprocket strip along top & bottom edges of the darkroom splash.
private struct FilmSprocketRail: View {
    var body: some View {
        GeometryReader { geo in
            let slotW: CGFloat = 14
            let slotH: CGFloat = 9
            let gap: CGFloat = 16
            let count = max(1, Int(geo.size.width / (slotW + gap)) + 1)

            HStack(spacing: gap) {
                ForEach(0..<count, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(Color.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                .stroke(Color.white.opacity(0.08), lineWidth: 0.5)
                        )
                        .frame(width: slotW, height: slotH)
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .frame(height: 12)
        .allowsHitTesting(false)
    }
}

/// Eye-catching fanned trio of custom vector analog prints showcasing Polaroid Classic, Caffenol, and CineStill 800T.
private struct SplashPrintShowcaseArtwork: View {
    var body: some View {
        ZStack {
            // Soft darkroom studio aura behind the fanned prints
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.96, green: 0.58, blue: 0.20).opacity(0.28),
                            Color(red: 0.14, green: 0.58, blue: 0.52).opacity(0.14),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 16,
                        endRadius: 175
                    )
                )
                .frame(width: 340, height: 340)

            // Back-left print: Caffenol sepia monochrome Polaroid
            caffenolCard
                .rotationEffect(.degrees(-14))
                .offset(x: -92, y: 14)

            // Back-right print: CineStill 800T full-bleed optical burned-in night shot
            cinestillNightCard
                .rotationEffect(.degrees(13))
                .offset(x: 94, y: 16)

            // Center hero print: Polaroid Classic with golden-hour aperture scene
            heroPolaroidCard
                .offset(y: -4)
        }
        .frame(width: 370, height: 300)
    }

    private var caffenolCard: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                LinearGradient(
                    colors: [
                        Color(red: 0.80, green: 0.71, blue: 0.58),
                        Color(red: 0.54, green: 0.43, blue: 0.31),
                        Color(red: 0.25, green: 0.18, blue: 0.12)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                Circle()
                    .fill(Color(red: 0.96, green: 0.90, blue: 0.78).opacity(0.85))
                    .frame(width: 24, height: 24)
                    .offset(x: -24, y: -56)
                MountainSilhouetteShape()
                    .fill(Color(red: 0.17, green: 0.12, blue: 0.08))
                    .frame(height: 52)
            }
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .padding(.top, 8)
            .padding(.horizontal, 8)

            HStack {
                Text("CAFFENOL")
                    .font(.custom("Menlo-Bold", size: 7.5))
                    .foregroundStyle(Color(red: 0.14, green: 0.10, blue: 0.07))
                Spacer()
            }
            .padding(.horizontal, 10)
            .frame(height: 26)
        }
        .frame(width: 146, height: 176)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color(red: 0.96, green: 0.94, blue: 0.90))
                .shadow(color: .black.opacity(0.55), radius: 14, x: -4, y: 8)
        )
    }

    private var cinestillNightCard: some View {
        ZStack(alignment: .bottom) {
            // Cool tungsten night sky
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.13, blue: 0.22),
                    Color(red: 0.08, green: 0.24, blue: 0.34),
                    Color(red: 0.04, green: 0.09, blue: 0.14)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Cityscape silhouette + warm red-orange halation streetlamp glow
            HStack(alignment: .bottom, spacing: 6) {
                RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.72)).frame(width: 22, height: 64)
                RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.80)).frame(width: 30, height: 86)
                RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.68)).frame(width: 20, height: 52)
                RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.84)).frame(width: 28, height: 74)
                RoundedRectangle(cornerRadius: 1).fill(Color.black.opacity(0.75)).frame(width: 22, height: 48)
            }
            .padding(.bottom, 22)

            // CineStill 800T red-orange halation halo
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 1.0, green: 0.92, blue: 0.72),
                            Color(red: 0.98, green: 0.34, blue: 0.16).opacity(0.75),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 2,
                        endRadius: 24
                    )
                )
                .frame(width: 48, height: 48)
                .offset(x: 24, y: -64)

            // Burned-in optical glowing stamp tucked cleanly on visible right edge
            HStack {
                Spacer()
                Text("800T")
                    .font(.custom("Menlo-Bold", size: 8))
                    .foregroundStyle(Color(red: 1.0, green: 0.94, blue: 0.80))
                    .shadow(color: Color(red: 1.0, green: 0.56, blue: 0.24).opacity(0.95), radius: 4)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
        .frame(width: 148, height: 174)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.58), radius: 14, x: 4, y: 8)
    }

    private var heroPolaroidCard: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                LinearGradient(
                    colors: [
                        Color(red: 0.12, green: 0.35, blue: 0.49),
                        Color(red: 0.88, green: 0.50, blue: 0.23),
                        Color(red: 0.99, green: 0.81, blue: 0.42)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )

                ApertureSunGlyph(size: 46)
                    .offset(x: 24, y: -62)

                MountainSilhouetteShape()
                    .fill(Color(red: 0.09, green: 0.12, blue: 0.16))
                    .frame(height: 62)

                // Subtle golden water shimmer line
                Rectangle()
                    .fill(
                        LinearGradient(
                            colors: [.clear, Color(red: 1.0, green: 0.86, blue: 0.52).opacity(0.35), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 3)
                    .padding(.bottom, 10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .padding(.top, 10)
            .padding(.horizontal, 10)

            // Authentic single-line caption + date + EXIF bar in the chin
            HStack {
                Text("Tokyo")
                    .font(.custom("Menlo-Regular", size: 7.5))
                Spacer()
                Text("12/23/2026")
                    .font(.custom("Menlo-Regular", size: 7.5))
                Spacer()
                Text("ISO 400 f/2.8")
                    .font(.custom("Menlo-Bold", size: 7.5))
            }
            .foregroundStyle(Color.black)
            .padding(.horizontal, 11)
            .frame(height: 34)
        }
        .frame(width: 192, height: 224)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color(red: 0.99, green: 0.99, blue: 0.98))
                .shadow(color: .black.opacity(0.62), radius: 22, x: 0, y: 12)
        )
    }
}

/// High-contrast, darkroom-inspired startup splash screen with bespoke logos, fanned analog print graphics,
/// clear readable typography, and prominent Continue / Import actions.
struct WelcomeSplashView: View {
    @Binding var showOnStartup: Bool
    let onContinue: () -> Void
    let onImportAndContinue: () -> Void

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.1.0"
    }

    private let amberAccent = Color(red: 0.98, green: 0.68, blue: 0.26)
    private let fujiEmerald = Color(red: 0.24, green: 0.78, blue: 0.58)
    private let bodyText = Color(red: 0.84, green: 0.87, blue: 0.92)
    private let mutedText = Color(red: 0.68, green: 0.72, blue: 0.80)

    var body: some View {
        ZStack {
            // Deep obsidian darkroom backdrop with subtle studio ambient lighting
            LinearGradient(
                colors: [
                    Color(red: 0.075, green: 0.085, blue: 0.115),
                    Color(red: 0.05, green: 0.055, blue: 0.075)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // Subtle ambient warm & emerald studio light pools
            RadialGradient(
                colors: [amberAccent.opacity(0.11), .clear],
                center: .topLeading,
                startRadius: 20,
                endRadius: 520
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [fujiEmerald.opacity(0.09), .clear],
                center: .bottomTrailing,
                startRadius: 20,
                endRadius: 480
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                FilmSprocketRail()
                    .padding(.top, 10)
                    .padding(.horizontal, 14)

                Spacer(minLength: 8)

                // Main 2-column hero layout
                HStack(alignment: .center, spacing: 36) {
                    // LEFT COLUMN: Bespoke fanned print artwork + film stock badges
                    VStack(spacing: 18) {
                        SplashPrintShowcaseArtwork()

                        // Authentic film canister badges
                        VStack(spacing: 7) {
                            HStack(spacing: 8) {
                                FilmCanisterChip(dotColor: fujiEmerald, label: "CLASSIC CHROME")
                                FilmCanisterChip(dotColor: amberAccent, label: "GOLD 200")
                                FilmCanisterChip(dotColor: Color(red: 0.68, green: 0.45, blue: 0.26), label: "CAFFENOL")
                            }
                            HStack(spacing: 8) {
                                FilmCanisterChip(dotColor: Color(red: 0.94, green: 0.36, blue: 0.28), label: "CINESTILL 800T")
                                FilmCanisterChip(dotColor: Color(red: 0.76, green: 0.80, blue: 0.88), label: "ACROS B&W")
                                FilmCanisterChip(dotColor: Color(red: 0.95, green: 0.72, blue: 0.56), label: "PORTRA 400")
                            }
                        }
                    }
                    .frame(width: 370)

                    // RIGHT COLUMN: Brand Wordmark, High-Contrast Feature Cards, & Continue CTA
                    VStack(alignment: .leading, spacing: 18) {
                        // Brand header
                        HStack(spacing: 14) {
                            AppLogoView(size: 56)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .center, spacing: 9) {
                                    Text("PhotoBatchStamp")
                                        .font(.system(size: 30, weight: .bold, design: .default))
                                        .foregroundStyle(.white)

                                    Text("v\(appVersion)")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(Color(red: 0.08, green: 0.06, blue: 0.03))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(amberAccent, in: Capsule())
                                }

                                Text("Analog-inspired Polaroid borders, optical EXIF stamps, and a dedicated macOS Darkroom.")
                                    .font(.system(size: 13.5, weight: .regular))
                                    .foregroundStyle(bodyText)
                                    .lineSpacing(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        // 2×2 High-Contrast Feature Cards with custom vector emblems
                        LazyVGrid(
                            columns: [
                                GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12)
                            ],
                            spacing: 12
                        ) {
                            SplashFeatureCard(
                                accent: Color(red: 0.38, green: 0.68, blue: 1.0),
                                title: "Polaroid & Optical Stamps",
                                detail: "Thin-side Polaroid chins or full-bleed optical burns with caption, date & camera EXIF."
                            ) {
                                PolaroidMiniGlyph()
                            }

                            SplashFeatureCard(
                                accent: fujiEmerald,
                                title: "19 Film Simulations",
                                detail: "10 Fujifilm recipes, 6 Kodak stocks, CineStill 800T halation, Ilford HP5 & Caffenol."
                            ) {
                                FilmCanisterMiniGlyph()
                            }

                            SplashFeatureCard(
                                accent: amberAccent,
                                title: "Darkroom Editor (⌘D)",
                                detail: "Snapseed-style Clarity & Sharpness, WB Eyedropper, Split Toning, Histogram & AI Crop."
                            ) {
                                DarkroomApertureMiniGlyph()
                            }

                            SplashFeatureCard(
                                accent: Color(red: 0.72, green: 0.56, blue: 1.0),
                                title: "Single & Batch Export",
                                detail: "Export one photo or an entire shoot to JPEG, PNG, HEIF & Instagram/4K gallery mats."
                            ) {
                                ExportStackMiniGlyph()
                            }
                        }

                        // Primary CTA & Startup Toggle
                        HStack(alignment: .center, spacing: 14) {
                            Button {
                                onContinue()
                            } label: {
                                HStack(spacing: 8) {
                                    Text("Continue")
                                        .font(.system(size: 14, weight: .bold))
                                    Image(systemName: "arrow.right")
                                        .font(.system(size: 13, weight: .bold))
                                }
                                .foregroundStyle(Color(red: 0.08, green: 0.06, blue: 0.02))
                                .padding(.horizontal, 26)
                                .padding(.vertical, 10)
                                .background(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 1.0, green: 0.78, blue: 0.36),
                                            Color(red: 0.95, green: 0.58, blue: 0.20)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                                )
                                .shadow(color: amberAccent.opacity(0.35), radius: 10, x: 0, y: 4)
                            }
                            .buttonStyle(.plain)
                            .keyboardShortcut(.defaultAction)

                            Button {
                                onImportAndContinue()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "folder.badge.plus")
                                    Text("Import Photos…")
                                        .font(.system(size: 13.5, weight: .semibold))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(Color.white.opacity(0.10))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(Color.white.opacity(0.24), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)

                            Spacer()
                        }
                        .padding(.top, 2)

                        Toggle(isOn: $showOnStartup) {
                            Text("Show welcome screen on startup")
                                .font(.system(size: 12))
                                .foregroundStyle(mutedText)
                        }
                        .toggleStyle(.checkbox)
                    }
                    .frame(maxWidth: 530, alignment: .leading)
                }
                .padding(.horizontal, 36)

                Spacer(minLength: 8)

                FilmSprocketRail()
                    .padding(.bottom, 10)
                    .padding(.horizontal, 14)
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - Supporting Custom Graphics & High-Contrast Cards

private struct FilmCanisterChip: View {
    let dotColor: Color
    let label: String

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(Color(red: 0.90, green: 0.92, blue: 0.96))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(Color.white.opacity(0.08), in: Capsule())
        .overlay(
            Capsule().stroke(Color.white.opacity(0.14), lineWidth: 0.75)
        )
    }
}

private struct SplashFeatureCard<Glyph: View>: View {
    let accent: Color
    let title: String
    let detail: String
    @ViewBuilder let glyph: () -> Glyph

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(accent.opacity(0.16))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(accent.opacity(0.35), lineWidth: 1)
                        )
                    glyph()
                }
                .frame(width: 32, height: 32)

                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
            }

            Text(detail)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(Color(red: 0.81, green: 0.85, blue: 0.91))
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(red: 0.115, green: 0.13, blue: 0.175))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

private struct PolaroidMiniGlyph: View {
    var body: some View {
        VStack(spacing: 2) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.35, green: 0.70, blue: 1.0), Color(red: 0.98, green: 0.72, blue: 0.36)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: 14, height: 11)
            Capsule()
                .fill(Color.black.opacity(0.75))
                .frame(width: 10, height: 1.8)
        }
        .padding(.top, 2.5)
        .padding(.bottom, 3)
        .padding(.horizontal, 2.5)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 2.5))
    }
}

private struct FilmCanisterMiniGlyph: View {
    var body: some View {
        HStack(spacing: 1.5) {
            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color(red: 0.75, green: 0.78, blue: 0.82))
                    .frame(width: 7, height: 2.5)
                RoundedRectangle(cornerRadius: 2)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.22, green: 0.80, blue: 0.58), Color(red: 0.12, green: 0.54, blue: 0.40)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 12, height: 15)
                    .overlay(
                        Rectangle()
                            .fill(Color(red: 0.98, green: 0.76, blue: 0.28))
                            .frame(height: 3.5)
                    )
            }
            // Film leader tongue sticking out
            RoundedRectangle(cornerRadius: 1)
                .fill(Color(red: 0.62, green: 0.42, blue: 0.24))
                .frame(width: 5, height: 10)
                .offset(y: 1)
        }
    }
}

private struct DarkroomApertureMiniGlyph: View {
    var body: some View {
        ZStack {
            Circle()
                .stroke(Color(red: 0.98, green: 0.68, blue: 0.26), lineWidth: 1.6)
                .frame(width: 18, height: 18)
            ForEach(0..<6, id: \.self) { idx in
                Rectangle()
                    .fill(Color(red: 0.98, green: 0.74, blue: 0.36))
                    .frame(width: 7, height: 1.3)
                    .offset(x: 2.5, y: -3.2)
                    .rotationEffect(.degrees(Double(idx) * 60))
            }
            Circle()
                .fill(Color(red: 0.98, green: 0.68, blue: 0.26))
                .frame(width: 3.5, height: 3.5)
        }
    }
}

private struct ExportStackMiniGlyph: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2.5)
                .fill(Color(red: 0.72, green: 0.56, blue: 1.0).opacity(0.45))
                .frame(width: 14, height: 14)
                .offset(x: -2.5, y: 2.5)
            RoundedRectangle(cornerRadius: 2.5)
                .fill(Color(red: 0.80, green: 0.66, blue: 1.0))
                .frame(width: 14, height: 14)
                .offset(x: 2, y: -2)
                .overlay {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Color(red: 0.08, green: 0.06, blue: 0.14))
                        .offset(x: 2, y: -2)
                }
        }
    }
}
