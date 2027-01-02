import SwiftUI
import TreidifyCore

/// The state of one server read. A refresh keeps the last good value on screen (no flashing skeletons), and an
/// error only replaces the content when there is nothing to show.
enum Loadable<T> {
    case idle
    case loading
    case loaded(T, refreshError: Error? = nil)
    case failed(Error)

    var value: T? { if case .loaded(let v, _) = self { return v }; return nil }
    var isLoading: Bool { if case .loading = self { return true }; return false }
}

extension Binding {
    /// Runs a load. Cancellation (leaving the screen, a second pull) keeps the previous state.
    @MainActor
    func run<T>(_ work: () async throws -> T) async where Value == Loadable<T> {
        if wrappedValue.value == nil { wrappedValue = .loading }
        do {
            let v = try await work()
            wrappedValue = .loaded(v)
        } catch is CancellationError {
            if case .loading = wrappedValue { wrappedValue = .idle }
        } catch {
            if let old = wrappedValue.value { wrappedValue = .loaded(old, refreshError: error) } else { wrappedValue = .failed(error) }
        }
    }
}

/// Skeleton while loading, the error card with a retry, or the content.
struct LoadableView<T, Content: View, Placeholder: View>: View {
    let state: Loadable<T>
    var retry: () async -> Void
    @ViewBuilder var placeholder: () -> Placeholder
    @ViewBuilder var content: (T) -> Content

    var body: some View {
        switch state {
        case .idle:
            // A load that was cancelled (the screen appeared during a transition) starts again by itself.
            placeholder().task {
                try? await Task.sleep(for: .milliseconds(350))
                if !Task.isCancelled { await retry() }
            }
        case .loading: placeholder()
        case .failed(let e): ErrorStateView(error: e) { Task { await retry() } }
        case .loaded(let v, let refreshError):
            if let refreshError { StaleBanner(error: refreshError) }
            content(v)
        }
    }
}

extension LoadableView where Placeholder == AnyView {
    init(state: Loadable<T>, retry: @escaping () async -> Void, @ViewBuilder content: @escaping (T) -> Content) {
        self.state = state; self.retry = retry; self.content = content
        self.placeholder = { AnyView(VStack(spacing: Space.m) { SkeletonCard(lines: 3); SkeletonCard(lines: 2) }) }
    }
}

/// Shown above content that is still the previous copy because the last refresh failed.
struct StaleBanner: View {
    let error: Error
    var body: some View {
        Label("Showing the last loaded copy. \(error.localizedDescription)", systemImage: "clock.arrow.circlepath")
            .font(.caption).foregroundStyle(Theme.warn)
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.warnSoft, in: RoundedRectangle(cornerRadius: Radius.inner, style: .continuous))
    }
}
