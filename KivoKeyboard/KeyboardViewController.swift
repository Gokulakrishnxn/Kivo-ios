import KivoCore
import Observation
import SwiftUI
import UIKit

enum FlowKeyboardSurface {
    case voice
    case letters
    case numbers
    case history
}

@MainActor
@Observable
final class FlowKeyboardModel {
    let bridge = FlowSessionBridge()
    var bridgeState: FlowBridgeState = FlowBridgeState()
    var selectedMode: DictationMode = .standard
    var surface: FlowKeyboardSurface = .voice
    var isShifted: Bool = true
    var lastInsertedCharacterCount: Int = 0
    var hasFullAccess: Bool = false
    var lastProcessedInsertionID: UUID?

    var onInsertText: ((String) -> Void)?
    var onDeleteBackward: ((Int) -> Void)?
    var onNextKeyboard: (() -> Void)?
    var onOpenMainAppWarmup: (() -> Void)?

    private var observerToken: UnsafeMutableRawPointer?

    func attach(hasFullAccess: Bool) {
        self.hasFullAccess = hasFullAccess
        refreshFromBridge()

        let ptr = Unmanaged.passUnretained(self).toOpaque()
        observerToken = ptr

        bridge.observe(.stateUpdated, observer: ptr) { _, observer, _, _, _ in
            guard let observer else { return }
            let model = Unmanaged<FlowKeyboardModel>.fromOpaque(observer).takeUnretainedValue()
            Task { @MainActor in
                model.refreshFromBridge()
            }
        }

        bridge.observe(.textReadyForInsertion, observer: ptr) { _, observer, _, _, _ in
            guard let observer else { return }
            let model = Unmanaged<FlowKeyboardModel>.fromOpaque(observer).takeUnretainedValue()
            Task { @MainActor in
                model.consumePendingInsertionIfNeeded()
            }
        }
    }

    func detach() {
        if let token = observerToken {
            bridge.removeObserver(token)
            observerToken = nil
        }
    }

    func refreshFromBridge() {
        let state = bridge.readState()
        bridgeState = state
        if !state.isRecording {
            selectedMode = state.activeMode
        }
    }

    func consumePendingInsertionIfNeeded() {
        let state = bridge.readState()
        bridgeState = state
        guard let insertionID = state.pendingInsertionID,
              insertionID != lastProcessedInsertionID else { return }
        lastProcessedInsertionID = insertionID
        if !state.pendingText.isEmpty {
            insertSnippet(state.pendingText)
        }
    }

    func insertSnippet(_ text: String) {
        guard !text.isEmpty else { return }
        onInsertText?(text)
        lastInsertedCharacterCount = text.count
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func triggerSpeakAction() {
        refreshFromBridge()
        if !bridgeState.activePlan.canUseFlowKeyboard {
            onOpenMainAppWarmup?()
            return
        }
        if !bridgeState.isSessionWarm {
            onOpenMainAppWarmup?()
            return
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if bridgeState.isRecording {
            bridge.requestStopDictation()
        } else {
            bridge.requestStartDictation(mode: selectedMode)
        }
    }

    func cancelActiveRecording() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        bridge.requestCancelDictation()
    }

    func undoLastDictation() {
        guard lastInsertedCharacterCount > 0 else { return }
        onDeleteBackward?(lastInsertedCharacterCount)
        lastInsertedCharacterCount = 0
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func tapCharacter(_ char: String) {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        onInsertText?(char)
        if isShifted && surface == .letters {
            isShifted = false
        }
    }
}

final class KeyboardViewController: UIInputViewController {
    private let model = FlowKeyboardModel()
    private var hostingController: UIHostingController<FlowKeyboardView>?

    override func viewDidLoad() {
        super.viewDidLoad()

        model.onInsertText = { [weak self] text in
            self?.textDocumentProxy.insertText(text)
        }
        model.onDeleteBackward = { [weak self] count in
            guard let proxy = self?.textDocumentProxy else { return }
            for _ in 0..<count {
                proxy.deleteBackward()
            }
        }
        model.onNextKeyboard = { [weak self] in
            self?.advanceToNextInputMode()
        }
        model.onOpenMainAppWarmup = { [weak self] in
            self?.openKivoFlowWarmup()
        }

        let rootView = FlowKeyboardView(model: model, needsInputModeSwitchKey: needsInputModeSwitchKey)
        let host = UIHostingController(rootView: rootView)
        host.view.backgroundColor = .clear
        host.view.translatesAutoresizingMaskIntoConstraints = false

        addChild(host)
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            host.view.heightAnchor.constraint(equalToConstant: 278)
        ])
        host.didMove(toParent: self)
        hostingController = host

        model.attach(hasFullAccess: hasFullAccess)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        model.hasFullAccess = hasFullAccess
        model.refreshFromBridge()
        model.consumePendingInsertionIfNeeded()
    }

    private func openKivoFlowWarmup() {
        guard let url = URL(string: "\(KivoConstants.flowURLScheme)://\(KivoConstants.flowWarmupHost)") else { return }
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(url, options: [:], completionHandler: nil)
                return
            }
            responder = current.next
        }
        extensionContext?.open(url, completionHandler: nil)
    }
}
