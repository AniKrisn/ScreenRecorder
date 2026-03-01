import SwiftUI

struct ContentView: View {
    @StateObject private var coordinator = RecordingCoordinator()
    @State private var dotVisible = true

    var body: some View {
        VStack(spacing: 20) {
            // Status indicator
            HStack(spacing: 8) {
                Circle()
                    .fill(coordinator.isRecording ? Color.red : Color.gray)
                    .frame(width: 12, height: 12)
                    .opacity(coordinator.isRecording && !dotVisible ? 0.0 : 1.0)
                    .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true),
                               value: coordinator.isRecording)
                    .onChange(of: coordinator.isRecording) { _, newValue in
                        dotVisible = !newValue
                    }

                Text(coordinator.isRecording ? "Recording" : "Ready")
                    .font(.headline)
                    .foregroundStyle(.primary)
            }

            // Timer
            Text(formattedDuration)
                .font(.system(size: 40, weight: .light, design: .monospaced))
                .foregroundStyle(.primary)

            // Start/Stop button
            Button(action: {
                Task {
                    if coordinator.isRecording {
                        await coordinator.stopRecording()
                    } else {
                        await coordinator.startRecording()
                    }
                }
            }) {
                Text(coordinator.isRecording ? "Stop Recording" : "Start Recording")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(coordinator.isRecording ? .red : .blue)
            .controlSize(.large)

            // Error message
            if let error = coordinator.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
        }
        .padding(24)
        .frame(width: 300, height: 200)
    }

    private var formattedDuration: String {
        let totalSeconds = Int(coordinator.recordingDuration)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
}
