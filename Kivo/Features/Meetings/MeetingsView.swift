import KivoCore
import SwiftUI

struct MeetingsView: View {
    @Environment(AppContainer.self) private var container
    @State private var selectedMeeting: MeetingNote?
    @State private var searchQuery: String = ""

    private var filteredMeetings: [MeetingNote] {
        guard !searchQuery.isEmpty else { return container.meetings }
        return container.meetings.filter { note in
            note.title.localizedCaseInsensitiveContains(searchQuery) ||
            note.summary.localizedCaseInsensitiveContains(searchQuery) ||
            note.fullTranscript.localizedCaseInsensitiveContains(searchQuery)
        }
    }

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

                        if !container.meetings.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: "magnifyingglass")
                                    .foregroundStyle(KivoTheme.muted)
                                TextField("Search meeting notes & action items…", text: $searchQuery)
                                    .font(KivoTheme.text(14))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(KivoTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 1))
                        }

                        if filteredMeetings.isEmpty && !container.isRecordingMeeting {
                            emptyStateCard
                        } else if !filteredMeetings.isEmpty {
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

                                ForEach(filteredMeetings) { meeting in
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
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Meeting Notes")
                    .font(KivoTheme.display(30, weight: .bold))
                    .tracking(-0.7)
                    .foregroundStyle(KivoTheme.ink)
                Text("RAM-only audio · Rolling capture · On-device summary")
                    .font(KivoTheme.text(13))
                    .foregroundStyle(KivoTheme.muted)
            }
            Spacer()
            Text(container.subscriptions.activePlan.canUseMeetingNotes ? "Active" : "Plus · $6")
                .font(KivoTheme.mono(11, weight: .semibold))
                .foregroundStyle(container.subscriptions.activePlan.canUseMeetingNotes ? KivoTheme.verified : KivoTheme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(container.subscriptions.activePlan.canUseMeetingNotes ? KivoTheme.verifiedSoft : KivoTheme.surface, in: Capsule())
        }
    }

    private var plusUpgradeCard: some View {
        ZStack {
            KivoAmbientBackdrop(intensity: 0.28)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 1))

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "waveform.and.magnifyingglass")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                    Text("Private on-device meeting notes")
                        .font(KivoTheme.text(17, weight: .bold))
                        .foregroundStyle(KivoTheme.ink)
                }

                Text("Transcribe multi-minute conversations directly on your iPhone with automatic summaries, decisions, and checkable action items—zero cloud storage, 0 bytes audio on disk, and automatic 30-day purge.")
                    .font(KivoTheme.text(14))
                    .foregroundStyle(KivoTheme.body)
                    .lineSpacing(3)

                VStack(alignment: .leading, spacing: 6) {
                    featureBullet("Continuous rolling transcription (no 60s cutoff)")
                    featureBullet("On-device summary, key decisions & action items")
                    featureBullet("Kivo Precision high-accuracy speech engine")
                }

                Button {
                    container.showPaywall = true
                } label: {
                    Text("Unlock with Plus ($6/mo) or Lifetime ($40)")
                        .font(KivoTheme.text(14, weight: .semibold))
                        .foregroundStyle(KivoTheme.inverseInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(KivoTheme.ink, in: Capsule())
                }
            }
            .padding(18)
            .background(KivoTheme.elevated.opacity(0.94), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 1))
            .padding(8)
        }
    }

    private var recordingControlCard: some View {
        VStack(spacing: 14) {
            if container.isRecordingMeeting {
                TextField("Meeting title (optional — auto-titled if blank)", text: Binding(
                    get: { container.activeMeetingTitleDraft },
                    set: { container.activeMeetingTitleDraft = $0 }
                ))
                .font(KivoTheme.text(15, weight: .medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(KivoTheme.background, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 1))
            }

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(container.isRecordingMeeting ? (container.isMeetingPaused ? KivoTheme.muted : KivoTheme.verified) : KivoTheme.hairline)
                            .frame(width: 8, height: 8)
                        Text(container.isRecordingMeeting ? (container.isMeetingPaused ? "Paused · Mic Closed" : "Transcribing in RAM") : "Ready to capture")
                            .font(KivoTheme.text(15, weight: .semibold))
                            .foregroundStyle(KivoTheme.ink)
                    }
                    Text(container.isRecordingMeeting ? "0 B audio on disk · Auto-chunking active" : "Live segments + structured on-device summary")
                        .font(KivoTheme.mono(11))
                        .foregroundStyle(KivoTheme.muted)
                }
                Spacer()
                if container.isRecordingMeeting {
                    Text(formatElapsed(container.speech.elapsedSeconds))
                        .font(KivoTheme.mono(17, weight: .bold))
                        .foregroundStyle(KivoTheme.ink)
                        .monospacedDigit()
                }
            }

            if container.isRecordingMeeting {
                LiveWaveformView(
                    levels: container.speech.waveformLevels,
                    isActive: !container.isMeetingPaused,
                    barColor: KivoTheme.ink,
                    maxHeight: 30
                )

                HStack(spacing: 10) {
                    Button {
                        Task { await container.togglePauseMeeting() }
                    } label: {
                        Label(container.isMeetingPaused ? "Resume" : "Pause", systemImage: container.isMeetingPaused ? "play.fill" : "pause.fill")
                            .font(KivoTheme.text(13, weight: .semibold))
                            .foregroundStyle(KivoTheme.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(KivoTheme.background, in: Capsule())
                            .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                    }

                    Button {
                        container.addMeetingBookmarkMarker()
                    } label: {
                        Label("Mark Moment", systemImage: "star")
                            .font(KivoTheme.text(13, weight: .semibold))
                            .foregroundStyle(KivoTheme.ink)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(KivoTheme.background, in: Capsule())
                            .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                    }
                }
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
                        Text("Finish & Generate Summary")
                    } else {
                        Image(systemName: "record.circle")
                        Text("Start Meeting Note")
                    }
                }
                .font(KivoTheme.text(15, weight: .semibold))
                .foregroundStyle(KivoTheme.inverseInk)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(KivoTheme.ink, in: Capsule())
            }
            .disabled(container.isFinalizingMeeting)
        }
        .padding(18)
        .kivoCard()
    }

    private var liveTranscriptCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("LIVE TRANSCRIPT")
                    .font(KivoTheme.mono(10, weight: .semibold))
                    .foregroundStyle(KivoTheme.muted)
                Spacer()
                Text("\(container.activeMeetingSegments.count) segment\(container.activeMeetingSegments.count == 1 ? "" : "s")")
                    .font(KivoTheme.mono(10))
                    .foregroundStyle(KivoTheme.muted)
            }

            if container.activeMeetingSegments.isEmpty && container.speech.liveCleanedTranscript.isEmpty {
                Text("Speak naturally — Kivo automatically chunks and cleans segments in RAM.")
                    .font(KivoTheme.text(14))
                    .foregroundStyle(KivoTheme.muted)
            } else {
                ForEach(container.activeMeetingSegments) { seg in
                    HStack(alignment: .top, spacing: 10) {
                        Text(seg.formattedTimestamp)
                            .font(KivoTheme.mono(11, weight: .medium))
                            .foregroundStyle(KivoTheme.muted)
                            .frame(width: 42, alignment: .leading)
                        Text(seg.text)
                            .font(KivoTheme.text(14))
                            .foregroundStyle(KivoTheme.ink)
                    }
                }
                if !container.speech.liveCleanedTranscript.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        Text("LIVE")
                            .font(KivoTheme.mono(9, weight: .bold))
                            .foregroundStyle(KivoTheme.verified)
                            .frame(width: 42, alignment: .leading)
                            .padding(.top, 3)
                        Text(container.speech.liveCleanedTranscript)
                            .font(KivoTheme.text(14))
                            .foregroundStyle(KivoTheme.body)
                    }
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
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(KivoTheme.muted)
            Text(searchQuery.isEmpty ? "No saved meetings yet" : "No matching meetings")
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
        let completedCount = meeting.actionItems.filter(\.isCompleted).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(meeting.title)
                    .font(KivoTheme.text(16, weight: .semibold))
                    .foregroundStyle(KivoTheme.ink)
                    .lineLimit(1)
                Spacer()
                Text("\(meeting.daysRemaining())d left")
                    .font(KivoTheme.mono(10, weight: .medium))
                    .foregroundStyle(KivoTheme.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(KivoTheme.background, in: Capsule())
            }

            if !meeting.summary.isEmpty {
                Text(meeting.summary)
                    .font(KivoTheme.text(13))
                    .foregroundStyle(KivoTheme.body)
                    .lineLimit(2)
            }

            HStack(spacing: 12) {
                Label(formatElapsed(meeting.durationSeconds), systemImage: "clock")
                Label("\(completedCount)/\(meeting.actionItems.count) actions", systemImage: "checklist")
                Spacer()
                Text(meeting.createdAt, style: .date)
            }
            .font(KivoTheme.mono(11))
            .foregroundStyle(KivoTheme.muted)
        }
        .padding(16)
        .kivoCard()
    }

    private func featureBullet(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(KivoTheme.verified)
            Text(text)
                .font(KivoTheme.text(13, weight: .medium))
                .foregroundStyle(KivoTheme.ink)
        }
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
    @State private var transcriptSearch = ""

    private var filteredSegments: [MeetingSegment] {
        guard !transcriptSearch.isEmpty else { return meeting.segments }
        return meeting.segments.filter { $0.text.localizedCaseInsensitiveContains(transcriptSearch) }
    }

    var body: some View {
        ZStack {
            KivoTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Meeting Title", text: $meeting.title)
                            .font(KivoTheme.display(25, weight: .bold))
                            .foregroundStyle(KivoTheme.ink)
                            .onSubmit {
                                container.updateMeeting(meeting)
                            }
                            .onChange(of: meeting.title) { _, _ in
                                container.updateMeeting(meeting)
                            }

                        HStack(spacing: 8) {
                            Text(meeting.createdAt, style: .date)
                            Text("·")
                            Text("Auto-deletes in \(meeting.daysRemaining()) days")
                        }
                        .font(KivoTheme.mono(11))
                        .foregroundStyle(KivoTheme.muted)

                        // Visual 30-day retention progress bar
                        GeometryReader { geo in
                            let fraction = max(0.05, min(1.0, Double(meeting.daysRemaining()) / Double(KivoConstants.retentionDays)))
                            ZStack(alignment: .leading) {
                                Capsule().fill(KivoTheme.surface)
                                Capsule().fill(KivoTheme.ink).frame(width: geo.size.width * fraction)
                            }
                        }
                        .frame(height: 4)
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
                Button {
                    UIPasteboard.general.string = meeting.markdownExport()
                    container.showToast("Markdown copied")
                } label: {
                    Image(systemName: "doc.on.doc")
                }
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
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("OVERVIEW")
                    .font(KivoTheme.mono(10, weight: .semibold))
                    .foregroundStyle(KivoTheme.muted)
                Text(meeting.summary.isEmpty ? "No summary generated." : meeting.summary)
                    .font(KivoTheme.text(15))
                    .foregroundStyle(KivoTheme.ink)
                    .lineSpacing(4)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .kivoCard()

            if !meeting.decisions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("KEY DECISIONS")
                        .font(KivoTheme.mono(10, weight: .semibold))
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
                        .font(KivoTheme.mono(10, weight: .semibold))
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
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(KivoTheme.muted)
                TextField("Filter transcript segments…", text: $transcriptSearch)
                    .font(KivoTheme.text(14))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(KivoTheme.surface, in: RoundedRectangle(cornerRadius: 11, style: .continuous))

            ForEach(filteredSegments) { segment in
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
