import Foundation
import Observation
import StoreKit

public enum KivoProductID: String, CaseIterable, Sendable {
    case proMonthly = "space.trykivo.ios.pro.monthly"
    case plusMonthly = "space.trykivo.ios.plus.monthly"
    case lifetime = "space.trykivo.ios.lifetime"

    public var planTier: KivoPlanTier {
        switch self {
        case .proMonthly: return .pro
        case .plusMonthly: return .plus
        case .lifetime: return .lifetime
        }
    }
}

/// StoreKit 2 subscription & lifetime unlock manager.
/// Supports Pro ($3/mo), Plus ($6/mo), and Lifetime ($40 one-time) with zero backend account required.
@MainActor
@Observable
public final class SubscriptionManager {
    public private(set) var activePlan: KivoPlanTier = .free
    public private(set) var products: [KivoProductID: Product] = [:]
    public private(set) var isLoadingProducts: Bool = false
    public private(set) var isPurchasing: Bool = false
    public private(set) var statusBanner: String?

    private let bridge: FlowSessionBridge
    private var updatesTask: Task<Void, Never>?
    #if DEBUG
    private var hasExplicitPreviewOverride: Bool = false
    #endif

    public init(bridge: FlowSessionBridge = FlowSessionBridge()) {
        self.bridge = bridge
        let cached = bridge.readState().activePlan
        #if DEBUG
        // Skip payment in local test builds by unlocking Lifetime (all features + Kivo Precision).
        self.activePlan = cached == .free ? .lifetime : cached
        #else
        self.activePlan = cached
        #endif
        var state = bridge.readState()
        state.activePlan = self.activePlan
        bridge.writeState(state, notify: nil)
        startTransactionObserver()
    }

    public var activeEngineTier: KivoEngineTier {
        activePlan.engineTier
    }

    public func loadProducts() async {
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let ids = KivoProductID.allCases.map(\.rawValue)
            let fetched = try await Product.products(for: ids)
            var mapped: [KivoProductID: Product] = [:]
            for product in fetched {
                if let key = KivoProductID(rawValue: product.id) {
                    mapped[key] = product
                }
            }
            products = mapped
            await refreshEntitlements()
        } catch {
            statusBanner = "StoreKit catalog unavailable offline — showing standard plan pricing."
        }
    }

    public func displayPrice(for productID: KivoProductID) -> String {
        if let product = products[productID] {
            return product.displayPrice
        }
        return productID.planTier.priceHeadline
    }

    public func purchase(_ productID: KivoProductID) async -> Bool {
        isPurchasing = true
        statusBanner = nil
        defer { isPurchasing = false }

        if let product = products[productID] {
            return await executePurchase(product)
        }
        await loadProducts()
        if let retried = products[productID] {
            return await executePurchase(retried)
        }

        #if DEBUG
        // Allow immediate local on-device plan verification on iPhone 17 when launched outside Xcode StoreKit proxy.
        applyPlan(productID.planTier)
        statusBanner = "\(productID.planTier.displayName) activated in local developer preview."
        return true
        #else
        statusBanner = "App Store catalog is unavailable right now. Please try again shortly."
        return false
        #endif
    }

    #if DEBUG
    public func activatePreviewPlan(_ tier: KivoPlanTier) {
        hasExplicitPreviewOverride = true
        applyPlan(tier)
        statusBanner = "Switched preview plan to \(tier.displayName)."
    }
    #endif

    private func executePurchase(_ product: Product) async -> Bool {
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                let transaction = try verify(verification)
                await transaction.finish()
                await refreshEntitlements()
                statusBanner = "\(activePlan.displayName) is now active on this iPhone."
                return true
            case .userCancelled:
                return false
            case .pending:
                statusBanner = "Purchase is pending approval."
                return false
            @unknown default:
                return false
            }
        } catch {
            statusBanner = "Purchase failed: \(error.localizedDescription)"
            return false
        }
    }

    public func restorePurchases() async {
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            statusBanner = activePlan == .free
                ? "No previous purchases found on this Apple Account."
                : "Restored \(activePlan.displayName) plan."
        } catch {
            statusBanner = "Restore failed: \(error.localizedDescription)"
        }
    }

    public func refreshEntitlements() async {
        var highest: KivoPlanTier = .free
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.revocationDate == nil else { continue }
            if let productID = KivoProductID(rawValue: transaction.productID) {
                highest = Self.higherTier(highest, productID.planTier)
            }
        }
        #if DEBUG
        if highest == .free {
            // Keep test unlock active unless developer explicitly selected a different preview tier.
            applyPlan(hasExplicitPreviewOverride ? activePlan : .lifetime)
            return
        }
        #endif
        applyPlan(highest)
    }

    /// Resolves tier precedence: Lifetime > Plus > Pro > Free.
    public nonisolated static func higherTier(_ lhs: KivoPlanTier, _ rhs: KivoPlanTier) -> KivoPlanTier {
        let rank: (KivoPlanTier) -> Int = { tier in
            switch tier {
            case .free: return 0
            case .pro: return 1
            case .plus: return 2
            case .lifetime: return 3
            }
        }
        return rank(rhs) > rank(lhs) ? rhs : lhs
    }

    private func applyPlan(_ plan: KivoPlanTier) {
        activePlan = plan
        var state = bridge.readState()
        state.activePlan = plan
        bridge.writeState(state, notify: .stateUpdated)
    }

    private func startTransactionObserver() {
        updatesTask = Task.detached(priority: .background) { [weak self] in
            for await update in Transaction.updates {
                guard case .verified(let transaction) = update else { continue }
                await transaction.finish()
                await self?.refreshEntitlements()
            }
        }
    }

    private func verify<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let safe): return safe
        case .unverified(_, let error): throw error
        }
    }
}
