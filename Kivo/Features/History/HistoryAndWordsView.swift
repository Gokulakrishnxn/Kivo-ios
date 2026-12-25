import KivoCore
import SwiftUI
import UIKit

struct HistoryAndWordsView: View {
    @Environment(AppContainer.self) private var container
    @State private var segment: Int = 0
    @State private var searchQuery: String = ""
    @State private var modeFilter: DictationMode?
    @State private var showAddWordSheet = false
    @State private var editingEntry: VocabularyEntry?
    @State private var draftSpoken = ""
    @State private var draftReplacement = ""
    @State private var testSpokenInput = ""

    private let cleanupEngine = TextCleanupEngine()

    private let devPresetPack: [(String, String)] = [
        ("kuber netties", "Kubernetes"),
        ("post gress", "PostgreSQL"),
        ("swift u i", "SwiftUI"),
        ("type script", "TypeScript"),
        ("graph q l", "GraphQL"),
        ("tori", "Tauri")
    ]

    private let productPresetPack: [(String, String)] = [
        ("super base", "Supabase"),
        ("cloud flare", "Cloudflare"),
        ("open a i", "OpenAI"),
        ("kivo", "Kivo")
    ]

    private var filteredHistory: [DictationEntry] {
        container.history.filter { entry in
            let matchesMode = modeFilter == nil || entry.mode == modeFilter
            let matchesSearch = searchQuery.isEmpty ||
                entry.cleanedText.localizedCaseInsensitiveContains(searchQuery) ||
                entry.rawText.localizedCaseInsensitiveContains(searchQuery)
            return matchesMode && matchesSearch
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                KivoTheme.background.ignoresSafeArea()

                VStack(spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(segment == 0 ? "History" : "Your Words")
                                .font(KivoTheme.display(30, weight: .bold))
                                .tracking(-0.7)
                                .foregroundStyle(KivoTheme.ink)
                            Text(segment == 0 ? "Encrypted on-device · Auto-purged after 30 days" : "Names, acronyms & jargon Kivo always spells right")
                                .font(KivoTheme.text(12))
                                .foregroundStyle(KivoTheme.muted)
                        }
                        Spacer()
                        if segment == 1 {
                            Button {
                                editingEntry = nil
                                draftSpoken = ""
                                draftReplacement = ""
                                showAddWordSheet = true
                            } label: {
                                Label("Add", systemImage: "plus")
                                    .font(KivoTheme.text(13, weight: .semibold))
                                    .foregroundStyle(KivoTheme.inverseInk)
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(KivoTheme.ink, in: Capsule())
                            }
                        } else if !container.history.isEmpty {
                            Button("Clear") {
                                container.store.deleteAllHistory()
                                container.history = []
                                container.localVaultBytes = container.store.localVaultByteSize()
                                container.syncBridgeState()
                                container.showToast("History deleted")
                            }
                            .font(KivoTheme.text(13, weight: .medium))
                            .foregroundStyle(KivoTheme.muted)
                        }
                    }
                    .padding(.horizontal, KivoTheme.gutter)
                    .padding(.top, 12)

                    Picker("Library Section", selection: $segment) {
                        Text("History (30d)").tag(0)
                        Text("Your Words (\(container.vocabulary.count))").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, KivoTheme.gutter)

                    if segment == 0 {
                        historySection
                    } else {
                        vocabularySection
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showAddWordSheet) {
                wordEditorSheet
            }
        }
    }

    // MARK: - History Tab

    private var historySection: some View {
        VStack(spacing: 12) {
            if container.preferences.saveHistory30Days && !container.history.isEmpty {
                HStack(spacing: 0) {
                    metricTile(value: "\(container.history.count)", label: "Transcripts")
                    Divider().frame(height: 24).overlay(KivoTheme.hairline)
                    metricTile(value: "\(container.totalWordsDictated30d)", label: "Words")
                    Divider().frame(height: 24).overlay(KivoTheme.hairline)
                    metricTile(value: "~\(container.estimatedMinutesSaved30d)m", label: "Time saved")
                }
                .padding(.vertical, 10)
                .kivoCard(radius: 14)
                .padding(.horizontal, KivoTheme.gutter)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(KivoTheme.muted)
                TextField("Search local transcripts…", text: $searchQuery)
                    .font(KivoTheme.text(14))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(KivoTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 1))
            .padding(.horizontal, KivoTheme.gutter)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    filterChip(title: "All", isSelected: modeFilter == nil) {
                        modeFilter = nil
                    }
                    ForEach(DictationMode.allCases) { mode in
                        filterChip(title: mode.title, isSelected: modeFilter == mode) {
                            modeFilter = mode
                        }
                    }
                }
                .padding(.horizontal, KivoTheme.gutter)
            }

            if !container.preferences.saveHistory30Days {
                VStack(spacing: 8) {
                    Text("History is turned off")
                        .font(KivoTheme.text(16, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                    Text("Dictations are not saved to disk. Turn on 30-Day History in Settings if you want searchable transcripts.")
                        .font(KivoTheme.text(13))
                        .foregroundStyle(KivoTheme.muted)
                        .multilineTextAlignment(.center)
                }
                .padding(28)
                .kivoCard()
                .padding(.horizontal, KivoTheme.gutter)
                Spacer()
            } else if filteredHistory.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock.badge.checkmark")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(KivoTheme.muted)
                    Text(searchQuery.isEmpty ? "No transcripts yet" : "No matching transcripts")
                        .font(KivoTheme.text(16, weight: .semibold))
                        .foregroundStyle(KivoTheme.ink)
                    Text("All dictations stay encrypted on your iPhone and automatically delete after 30 days.")
                        .font(KivoTheme.text(13))
                        .foregroundStyle(KivoTheme.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(28)
                .kivoCard()
                .padding(.horizontal, KivoTheme.gutter)
                Spacer()
            } else {
                List {
                    ForEach(filteredHistory) { entry in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                Text(entry.mode.title.uppercased())
                                    .font(KivoTheme.mono(10, weight: .semibold))
                                    .foregroundStyle(KivoTheme.ink)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(KivoTheme.background, in: Capsule())
                                if entry.source == .flowKeyboard {
                                    Text("FLOW")
                                        .font(KivoTheme.mono(9, weight: .semibold))
                                        .foregroundStyle(KivoTheme.verified)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(KivoTheme.verifiedSoft, in: Capsule())
                                }
                                Spacer()
                                Text("\(entry.daysRemaining())d left")
                                    .font(KivoTheme.mono(10))
                                    .foregroundStyle(KivoTheme.muted)
                            }

                            Text(entry.cleanedText)
                                .font(entry.mode == .code ? KivoTheme.mono(14) : KivoTheme.text(15))
                                .foregroundStyle(KivoTheme.ink)
                                .lineSpacing(3)

                            HStack(spacing: 14) {
                                Text(entry.createdAt, style: .relative)
                                    .font(KivoTheme.text(11))
                                    .foregroundStyle(KivoTheme.muted)

                                Spacer()

                                Button {
                                    container.loadEntryIntoDictateCanvas(entry)
                                } label: {
                                    Label("Reformat", systemImage: "arrow.triangle.2.circlepath")
                                        .font(KivoTheme.text(12, weight: .medium))
                                        .foregroundStyle(KivoTheme.body)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    UIPasteboard.general.string = entry.cleanedText
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                                    container.showToast("Copied")
                                } label: {
                                    Label("Copy", systemImage: "doc.on.doc")
                                        .font(KivoTheme.text(12, weight: .semibold))
                                        .foregroundStyle(KivoTheme.ink)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                        .kivoCard(radius: 16)
                        .listRowInsets(EdgeInsets(top: 5, leading: KivoTheme.gutter, bottom: 5, trailing: KivoTheme.gutter))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                container.deleteHistoryItem(id: entry.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
    }

    // MARK: - Custom Vocabulary Tab ("Your Words")

    private var vocabularySection: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                // Live tester card
                VStack(alignment: .leading, spacing: 8) {
                    Text("LIVE CORRECTION TESTER")
                        .font(KivoTheme.mono(10, weight: .semibold))
                        .foregroundStyle(KivoTheme.muted)
                    TextField("Try: um deploy post gress on kuber netties", text: $testSpokenInput)
                        .font(KivoTheme.text(14))
                        .padding(11)
                        .background(KivoTheme.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(KivoTheme.hairline, lineWidth: 1))
                    if !testSpokenInput.isEmpty {
                        let preview = cleanupEngine.clean(
                            rawTranscript: testSpokenInput,
                            mode: .standard,
                            vocabulary: container.vocabulary,
                            preferences: container.preferences
                        ).cleanedText
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(KivoTheme.verified)
                            Text(preview.isEmpty ? "(filtered as filler)" : preview)
                                .font(KivoTheme.text(15, weight: .semibold))
                                .foregroundStyle(KivoTheme.ink)
                        }
                    }
                }
                .padding(14)
                .kivoCard()

                // One-tap preset packs
                VStack(alignment: .leading, spacing: 8) {
                    Text("QUICK PRESET PACKS")
                        .font(KivoTheme.mono(10, weight: .semibold))
                        .foregroundStyle(KivoTheme.muted)
                    HStack(spacing: 8) {
                        Button {
                            container.addVocabularyPresetPack(devPresetPack)
                        } label: {
                            Label("Engineering Pack", systemImage: "chevron.left.forwardslash.chevron.right")
                                .font(KivoTheme.text(12, weight: .semibold))
                                .foregroundStyle(KivoTheme.ink)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(KivoTheme.background, in: Capsule())
                                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        Button {
                            container.addVocabularyPresetPack(productPresetPack)
                        } label: {
                            Label("Product & Cloud", systemImage: "sparkles")
                                .font(KivoTheme.text(12, weight: .semibold))
                                .foregroundStyle(KivoTheme.ink)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(KivoTheme.background, in: Capsule())
                                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
                .kivoCard()

                // Custom word list
                VStack(spacing: 0) {
                    ForEach(Array(container.vocabulary.enumerated()), id: \.element.id) { index, item in
                        HStack {
                            Button {
                                editingEntry = item
                                draftSpoken = item.spokenPhrase
                                draftReplacement = item.replacement
                                showAddWordSheet = true
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.spokenPhrase)
                                        .font(KivoTheme.mono(12))
                                        .foregroundStyle(KivoTheme.muted)
                                    Text(item.replacement)
                                        .font(KivoTheme.text(16, weight: .semibold))
                                        .foregroundStyle(KivoTheme.ink)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            Button {
                                container.deleteVocabulary(id: item.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 13))
                                    .foregroundStyle(KivoTheme.muted)
                                    .padding(8)
                            }
                        }
                        .padding(14)

                        if index < container.vocabulary.count - 1 {
                            Divider().overlay(KivoTheme.hairline).padding(.horizontal, 14)
                        }
                    }
                }
                .kivoCard()
            }
            .padding(.horizontal, KivoTheme.gutter)
            .padding(.bottom, 26)
        }
    }

    private var wordEditorSheet: some View {
        NavigationStack {
            Form {
                Section("When speech recognition hears") {
                    TextField("e.g. kuber netties", text: $draftSpoken)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }
                Section("Kivo writes") {
                    TextField("e.g. Kubernetes", text: $draftReplacement)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle(editingEntry == nil ? "Add Word" : "Edit Word")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showAddWordSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if var existing = editingEntry {
                            existing.spokenPhrase = draftSpoken.trimmingCharacters(in: .whitespacesAndNewlines)
                            existing.replacement = draftReplacement.trimmingCharacters(in: .whitespacesAndNewlines)
                            container.updateVocabulary(existing)
                        } else {
                            container.addVocabulary(spoken: draftSpoken, replacement: draftReplacement)
                        }
                        showAddWordSheet = false
                    }
                    .disabled(draftSpoken.trimmingCharacters(in: .whitespaces).isEmpty || draftReplacement.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func metricTile(value: String, label: String) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(KivoTheme.mono(14, weight: .bold))
                .foregroundStyle(KivoTheme.ink)
            Text(label)
                .font(KivoTheme.text(10))
                .foregroundStyle(KivoTheme.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private func filterChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(KivoTheme.text(12, weight: .medium))
                .foregroundStyle(isSelected ? KivoTheme.inverseInk : KivoTheme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isSelected ? KivoTheme.ink : KivoTheme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(KivoTheme.hairline, lineWidth: isSelected ? 0 : 1))
        }
        .buttonStyle(.plain)
    }
}
