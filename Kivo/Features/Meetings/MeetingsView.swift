import KivoCore
import SwiftUI

struct MeetingsView: View {
    @Environment(AppContainer.self) private var container
    @State private var selectedMeeting: MeetingNote?

    var body: some View {
        NavigationStack {
            ZStack {
                KivoTheme.background.ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        headerSection

                        if !container.subscriptions.activePlan.canUseMeetingNotes {
                            plusUpgradeCard
                        } else {
                            recordingControlCard
                        }

                        if container.isRecordingMeeting {
                            liveTranscriptCard
                        }

                        if container.meetings.isEmpty && !container.isRecordingMeeting {
                            emptyStateCard
                        } else if !container.meetings.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("ON-DEVICE MEETINGS")
                                        .font(KivoTheme.mono(11, weight: .semibold))
                                        .foregroundStyle(KivoTheme.muted)
                                    Spacer()
                                    Text("Auto-purged after 30d")
                                        .font(KivoTheme.text(11))
                                        .foregroundStyle(KivoTheme.muted)
                                }

                                ForEach(container.meetings) { meeting in
                                    Button {
                                        selectedMeeting = meeting
                                    } label: {
                                        meetingRow(meeting)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, KivoTheme.gutter)
                    .padding(.vertical, 14)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $selectedMeeting) { meeting in
                MeetingDetailView(meeting: meeting)
            }
        }
    }

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("Meeting Notes")
                    .font(KivoTheme.display(28, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(KivoTheme.ink)
                Text("RAM-only audio · Structured summary on-device")
                    .font(KivoTheme.text(13))
                    .foregroundStyle(KivoTheme.muted)
            }
            Spacer()
            Text(container.subscriptions.activePlan.canUseMeetingNotes ? "Plus Active" : "Plus · $6")
                .font(KivoTheme.mono(11, weight: .semibold))
                .foregroundStyle(container.subscriptions.activePlan.canUseMeetingNotes ? KivoTheme.verified : KivoTheme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(container.subscriptions.activePlan.canUseMeetingNotes ? KivoTheme.verifiedSoft : KivoTheme.surface, in: Capsule())
        }
    }

    private var plusUpgradeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "waveform.and.magnifyingglass")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(KivoTheme.ink)
                Text("Capture full meetings privately")
                    .font(KivoTheme.text(16, weight: .semibold))
                    .foregroundStyle(KivoTheme.ink)
            }

            Text("Upgrade to Kivo Plus ($6/mo) or Lifetime ($40) to transcribe meetings completely on your iPhone with structured summaries, decisions, and action items—with 0 bytes uploaded and automatic 30-day cleanup.")
                .font(KivoTheme.text(14))
                .foregroundStyle(KivoTheme.body)
                .lineSpacing(3)

            Button {
                container.showPaywall = true
            } label: {
                Text("Unlock Meeting Notes")
                    .font(KivoTheme.text(15, weight: .semibold))
                    .foregroundStyle(KivoTheme.inverseInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(KivoTheme.ink, in: Capsule())
            }
        }
        .padding(18)
        .kivoCard()
    }

    private var recordingControlCard: some View {
        VStack(spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(container.isRecordingMeeting ? "Recording in RAM only" : "Ready to capture")
                        .font(KivoTheme.text(15, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                    Text(container.isRecordingMeeting ? "0 bytes audio written to disk" : "Live transcription + on-device summary")
                        .font(KivoTheme.mono(11))
                        .foregroundStyle(KivoTheme.muted)
                }
                Spacer()
                if container.isRecordingMeeting {
                    Text(formatElapsed(container.speech.elapsedSeconds))
                        .font(KivoTheme.mono(15, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                }
            }

            if container.isRecordingMeeting {
                LiveWaveformView(
                    levels: container.speech.waveformLevels,
                    isActive: true,
                    barColor: KivoTheme.ink,
                    maxHeight: 28
                )
            }

            Button {
                Task {
                    if container.isRecordingMeeting {
                        if let note = await container.stopAndSummarizeMeeting() {
                            selectedMeeting = note
                        }
                    } else {
                        await container.startMeetingRecording()
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    if container.isFinalizingMeeting {
                        ProgressView().tint(KivoTheme.inverseInk)
                        Text("Summarizing On-Device…")
                    } else if container.isRecordingMeeting {
                        Image(systemName: "stop.fill")
                        Text("Stop & Summarize")
                    } else {
                        Image(systemName: "record.circle")
                        Text("Start Meeting Note")
                    }
                }
                .font(KivoTheme.text(15, weight: .semibold))
                .foregroundStyle(KivoTheme.inverseInk)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(KivoTheme.ink, in: Capsule())
            }
            .disabled(container.isFinalizingMeeting)
        }
        .padding(18)
        .kivoCard()
    }

    private var liveTranscriptCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("LIVE TRANSCRIPT")
                .font(KivoTheme.mono(10, weight: .semibold))
                .foregroundStyle(KivoTheme.muted)

            if container.activeMeetingSegments.isEmpty && container.speech.liveCleanedTranscript.isEmpty {
                Text("Speak naturally — timestamped segments will appear here.")
                    .font(KivoTheme.text(14))
                    .foregroundStyle(KivoTheme.muted)
            } else {
                ForEach(container.activeMeetingSegments) { seg in
                    HStack(alignment: .top, spacing: 10) {
                        Text(seg.formattedTimestamp)
                            .font(KivoTheme.mono(11))
                            .foregroundStyle(KivoTheme.muted)
                        Text(seg.text)
                            .font(KivoTheme.text(14))
                            .foregroundStyle(KivoTheme.ink)
                    }
                }
                if !container.speech.liveCleanedTranscript.isEmpty {
                    Text(container.speech.liveCleanedTranscript)
                        .font(KivoTheme.text(14))
                        .foregroundStyle(KivoTheme.body)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .kivoCard()
    }

    private var emptyStateCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(KivoTheme.muted)
            Text("No saved meetings yet")
                .font(KivoTheme.text(16, weight: .semibold))
                .foregroundStyle(KivoTheme.ink)
            Text("Everything stays encrypted on your iPhone and automatically deletes after 30 days.")
                .font(KivoTheme.text(13))
                .foregroundStyle(KivoTheme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
        .kivoCard()
    }

    private func meetingRow(_ meeting: MeetingNote) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(meeting.title)
                    .font(KivoTheme.text(16, weight: .semibold))
                    .foregroundStyle(KivoTheme.ink)
                    .lineLimit(1)
                Spacer()
                Text("\(meeting.daysRemaining())d left")
                    .font(KivoTheme.mono(11))
                    .foregroundStyle(KivoTheme.muted)
            }

            if !meeting.summary.isEmpty {
                Text(meeting.summary)
                    .font(KivoTheme.text(13))
                    .foregroundStyle(KivoTheme.body)
                    .lineLimit(2)
            }

            HStack(spacing: 12) {
                Label(formatElapsed(meeting.durationSeconds), systemImage: "clock")
                Label("\(meeting.actionItems.count) actions", systemImage: "checklist")
                Spacer()
                Text(meeting.createdAt, style: .date)
            }
            .font(KivoTheme.mono(11))
            .foregroundStyle(KivoTheme.muted)
        }
        .padding(16)
        .kivoCard()
    }

    private func formatElapsed(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

struct MeetingDetailView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State var meeting: MeetingNote
    @State private var activeSection = 0

    var body: some View {
        ZStack {
            KivoTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(meeting.title)
                            .font(KivoTheme.display(24, weight: .bold))
                            .foregroundStyle(KivoTheme.ink)
                        HStack(spacing: 10) {
                            Text(meeting.createdAt, style: .date)
                            Text("·")
                            Text("Auto-deletes in \(meeting.daysRemaining()) days")
                        }
                        .font(KivoTheme.mono(11))
                        .foregroundStyle(KivoTheme.muted)
                    }

                    Picker("Section", selection: $activeSection) {
                        Text("Summary").tag(0)
                        Text("Transcript (\(meeting.segments.count))").tag(1)
                    }
                    .pickerStyle(.segmented)

                    if activeSection == 0 {
                        summaryContent
                    } else {
                        transcriptContent
                    }
                }
                .padding(.horizontal, KivoTheme.gutter)
                .padding(.vertical, 16)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: meeting.markdownExport()) {
                    Image(systemName: "square.and.arrow.up")
                }
                Button(role: .destructive) {
                    container.deleteMeeting(id: meeting.id)
                    dismiss()
                } label: {
                    Image(systemName: "trash")
                }
            }
        }
    }

    private var summaryContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("OVERVIEW")
                    .font(KivoTheme.mono(11, weight: .semibold))
                    .foregroundStyle(KivoTheme.muted)
                Text(meeting.summary.isEmpty ? "No summary generated." : meeting.summary)
                    .font(KivoTheme.text(15))
                    .foregroundStyle(KivoTheme.ink)
                    .lineSpacing(4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .kivoCard()

            if !meeting.decisions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("KEY DECISIONS")
                        .font(KivoTheme.mono(11, weight: .semibold))
                        .foregroundStyle(KivoTheme.muted)
                    ForEach(meeting.decisions, id: \.self) { decision in
                        HStack(alignment: .top, spacing: 8) {
                            Text("—").foregroundStyle(KivoTheme.muted)
                            Text(decision)
                                .font(KivoTheme.text(14))
                                .foregroundStyle(KivoTheme.ink)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .kivoCard()
            }

            if !meeting.actionItems.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("ACTION ITEMS")
                        .font(KivoTheme.mono(11, weight: .semibold))
                        .foregroundStyle(KivoTheme.muted)
                    ForEach($meeting.actionItems) { $item in
                        Button {
                            item.isCompleted.toggle()
                            container.updateMeeting(meeting)
                        } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(item.isCompleted ? KivoTheme.verified : KivoTheme.muted)
                                Text(item.text)
                                    .font(KivoTheme.text(14))
                                    .strikethrough(item.isCompleted)
                                    .foregroundStyle(item.isCompleted ? KivoTheme.muted : KivoTheme.ink)
                                    .multilineTextAlignment(.leading)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .kivoCard()
            }
        }
    }

    private var transcriptContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(meeting.segments) { segment in
                HStack(alignment: .top, spacing: 12) {
                    Text(segment.formattedTimestamp)
                        .font(KivoTheme.mono(11, weight: .medium))
                        .foregroundStyle(KivoTheme.muted)
                        .frame(width: 44, alignment: .leading)
                    Text(segment.text)
                        .font(KivoTheme.text(14))
                        .foregroundStyle(KivoTheme.ink)
                        .textSelection(.enabled)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .kivoCard()
            }
        }
    }
}
