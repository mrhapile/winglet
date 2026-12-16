import Combine

final class SessionState: ObservableObject {
    enum State: String { case idle, listening, working, paused }

    @Published var state: State = .idle
    @Published var lastAction = ""

    private(set) var pauseCount = 0

    var active: Bool { state == .listening || state == .working }

    func pause(_ reason: String) {
        guard active else { return }
        pauseCount += 1
        state = .paused
        lastAction = reason
    }
}
