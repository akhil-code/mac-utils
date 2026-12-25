import AppKit
import SwiftUI

/// The panel shown when the menu bar icon is clicked. Each feature is its own section.
struct PanelView: View {
    let dock: DockModel
    let awake: AwakeModel
    let sound: SoundModel
    let micMeter: MicMeterModel
    let storage: StorageModel
    let stats: StatsModel
    let login: LoginItemModel
    let scratchpad: ScratchpadModel
    @State private var isPanelVisible = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(AppInfo.name)
                .font(.headline)

            DockSection(model: dock)
            AwakeSection(model: awake)
            Divider()
            SoundSection(model: sound, micMeter: micMeter)
            Divider()
            StorageSection(model: storage)
            Divider()
            StatsSection(model: stats)
            Divider()
            LoginSection(model: login)
            Divider()
            ScratchpadSection(model: scratchpad)

            HStack {
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding(14)
        .frame(width: 300)
        .background(WindowVisibilityReader { visible in
            isPanelVisible = visible
            stats.setMeasuring(visible)
            micMeter.setInput(visible ? sound.input.selectedID : nil)
        })
        .onChange(of: sound.input.selectedID) { _, input in
            if isPanelVisible { micMeter.setInput(input) }
        }
        .onAppear(perform: refresh)
        // The panel's window is reused, so also refresh each time it reopens.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        dock.refresh()
        sound.refresh()
        storage.refresh()
        login.refresh()
    }
}

private struct DockSection: View {
    let model: DockModel

    var body: some View {
        SwitchRow(
            title: "Auto-hide Dock",
            isOn: Binding(get: { model.isAutoHideEnabled }, set: { model.setAutoHide($0) })
        )
        .disabled(!model.isAvailable)

        if !model.isAvailable {
            ErrorText("Dock control isn't available on this version of macOS.")
        }
    }
}

private struct AwakeSection: View {
    let model: AwakeModel

    var body: some View {
        SwitchRow(
            title: "Keep screen awake",
            isOn: Binding(get: { model.isEnabled }, set: { model.setEnabled($0) })
        )
        if model.isEnabled {
            VStack(alignment: .leading, spacing: 4) {
                Picker("Keep awake for", selection: Binding(get: { model.limit }, set: { model.setLimit($0) })) {
                    ForEach(AwakeLimit.allCases) { limit in
                        Text(limit.title).tag(limit)
                    }
                }
                .foregroundStyle(.secondary)
                if let endDate = model.endDate {
                    Text("Until \(endDate, format: .dateTime.hour().minute())")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        if let message = model.errorMessage {
            ErrorText(message)
        }
    }
}

private struct SoundSection: View {
    let model: SoundModel
    let micMeter: MicMeterModel

    var body: some View {
        DevicePicker(title: "Sound output", direction: .output, model: model)
        DevicePicker(title: "Sound input", direction: .input, model: model)
        MicMeterRow(model: micMeter)
        if let message = model.errorMessage {
            ErrorText(message)
        }
    }
}

private struct MicMeterRow: View {
    let model: MicMeterModel

    var body: some View {
        Group {
            switch model.state {
            case .idle:
                Text("Input level unavailable")
            case .needsPermission:
                Button("Enable microphone meter") { Task { await model.requestPermission() } }
            case .requestingPermission:
                Text("Waiting for microphone access…")
            case .denied:
                Text("Allow microphone access in System Settings → Privacy & Security → Microphone.")
            case .starting:
                Text("Checking input level…")
            case .unavailable:
                Text("Couldn't read the input level.")
            case .level(let decibels):
                let value = decibels.isFinite
                    ? Text("\(decibels, format: .number.precision(.fractionLength(0))) dBFS")
                    : Text("−∞ dBFS")
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Input level")
                        Spacer()
                        value.monospacedDigit()
                    }
                    ProgressView(value: max(0, (decibels + 60) / 60))
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

private struct DevicePicker: View {
    let title: String
    let direction: AudioDirection
    let model: SoundModel

    var body: some View {
        let state = model.state(for: direction)
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Picker(title, selection: Binding(
                get: { state.selectedID },
                set: { id in
                    if let id { model.select(id, for: direction) }
                }
            )) {
                if state.selectedID == nil {
                    Text(state.devices.isEmpty ? "No devices" : "None selected")
                        .tag(AudioDevice.ID?.none)
                }
                ForEach(state.devices) { device in
                    Text(device.name).tag(Optional(device.id))
                }
            }
            .labelsHidden()
            .fullWidthButton()
            .disabled(state.devices.isEmpty)
        }
    }
}

private struct StorageSection: View {
    let model: StorageModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            StatRow(title: "Storage", value: model.disk.map { "\(Format.percent($0.usedFraction)) used" })
            if let disk = model.disk {
                ProgressView(value: disk.usedFraction)
                    .accessibilityHidden(true)
                Text("\(Format.size(disk.free)) free of \(Format.size(disk.total))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct StatsSection: View {
    let model: StatsModel

    var body: some View {
        let stats = model.stats
        VStack(alignment: .leading, spacing: 6) {
            Text("System")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            UsageRow(title: "CPU", fraction: stats.cpu)
            UsageRow(title: "Memory", fraction: stats.memory)
            UsageRow(title: "GPU", fraction: stats.gpu)
            StatRow(title: "Download / Upload", value: speeds(stats))
        }
    }

    private func speeds(_ stats: Stats) -> String? {
        guard let download = stats.download, let upload = stats.upload else { return nil }
        return "\(Format.speed(download)) / \(Format.speed(upload))"
    }
}

/// A title, a bar and a percentage on one line. The fixed widths line the bars up.
private struct UsageRow: View {
    let title: String
    let fraction: Double?

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .frame(width: 60, alignment: .leading)
            ProgressView(value: fraction ?? 0)
                .accessibilityHidden(true)
            Text(fraction.map { Format.percent($0) } ?? "–")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A title and its value. A dash stands for a value that isn't known.
private struct StatRow: View {
    let title: String
    let value: String?

    var body: some View {
        HStack(spacing: 0) {
            Text(title)
                .fixedSize()
            Spacer(minLength: 8)
            // Two very high speeds only fit on the line in smaller text.
            ViewThatFits(in: .horizontal) {
                Text(value ?? "–")
                Text(value ?? "–").font(.caption)
            }
            .lineLimit(1)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LoginSection: View {
    let model: LoginItemModel

    var body: some View {
        SwitchRow(
            title: "Launch at login",
            isOn: Binding(get: { model.isEnabled }, set: { model.setEnabled($0) })
        )
        if let message = model.errorMessage {
            ErrorText(message)
        }
    }
}

private struct ScratchpadSection: View {
    let model: ScratchpadModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Scratch pad")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            PlainTextEditor(
                text: Binding(get: { model.text }, set: { model.setText($0) }),
                label: "Scratch pad"
            )
            .frame(height: 96)
            .background(alignment: .topLeading) {
                if model.text.isEmpty {
                    Text("Write text or code…")
                        .font(Font(PlainTextEditor.font))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, PlainTextEditor.inset.width)
                        .padding(.vertical, PlainTextEditor.inset.height)
                        .accessibilityHidden(true)
                }
            }
            .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 6))
            .clipShape(.rect(cornerRadius: 6))
        }
    }
}

private struct SwitchRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }
}

private struct ErrorText: View {
    let message: String
    init(_ message: String) { self.message = message }

    var body: some View {
        Text(message)
            .font(.caption)
            .foregroundStyle(.red)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private extension View {
    /// macOS 26 and later size menu buttons to their text unless told otherwise.
    @ViewBuilder
    func fullWidthButton() -> some View {
        if #available(macOS 26, *) {
            buttonSizing(.flexible)
        } else {
            frame(maxWidth: .infinity)
        }
    }
}
