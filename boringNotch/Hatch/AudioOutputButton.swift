//
//  AudioOutputButton.swift
//  Hatch
//
//  The last button in the player: shows where sound is going (laptop,
//  earbuds, AirPods, headphones, TV) and switches it from a menu.
//

import SwiftUI

struct AudioOutputButton: View {
    @ObservedObject private var audio = AudioOutputWatcher.shared
    @State private var outputs: [AudioOutputWatcher.Output] = []
    @State private var hovering = false

    var body: some View {
        Menu {
            ForEach(outputs) { output in
                Button {
                    audio.select(output)
                } label: {
                    Label(output.name, systemImage: output.id == audio.currentOutputID ? "checkmark" : output.symbol)
                }
            }
        } label: {
            Image(systemName: audio.currentSymbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.white.opacity(hovering ? 1 : 0.85))
                .contentTransition(.symbolEffect(.replace.downUp))
                .animation(.spring(response: 0.35, dampingFraction: 0.75), value: audio.currentSymbol)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.white.opacity(hovering ? 0.1 : 0)))
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { h in
            withAnimation(.smooth(duration: 0.15)) { hovering = h }
            if h { outputs = audio.outputs() } // fresh list right before a click
        }
        .onAppear { outputs = audio.outputs() }
        .help(audio.currentName.isEmpty ? "Sound output" : audio.currentName)
        .accessibilityLabel("Sound output: \(audio.currentName)")
    }
}
