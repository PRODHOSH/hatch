//
//  WelcomeView.swift
//  boringNotch
//
//  Created by Richard Kunkli on 2024. 09. 26..
//  Hatch: rebuilt as a quieter welcome screen with the clay logo.
//

import SwiftUI

struct WelcomeView: View {
    var onGetStarted: (() -> Void)? = nil
    @State private var shown = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            Image("HatchLogo")
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 128, height: 128)
                .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
                .scaleEffect(shown ? 1 : 0.86)
                .opacity(shown ? 1 : 0)
                .padding(.bottom, 26)

            VStack(spacing: 8) {
                Text("Welcome to Hatch")
                    .font(.system(size: 30, weight: .bold))
                Text("Your notch, but useful. Music, calendar, files,\nclipboard and stats, right where you look.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
            }
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 8)

            Spacer()

            Button {
                onGetStarted?()
            } label: {
                Text("Get started")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 180)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .opacity(shown ? 1 : 0)

            Text("Built on Boring Notch")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .padding(.top, 14)
                .padding(.bottom, 26)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            VisualEffectView(material: .hudWindow, blendingMode: .behindWindow)
                .ignoresSafeArea()
        }
        .onAppear {
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) { shown = true }
        }
    }
}

#Preview {
    WelcomeView()
}
