import NIOConcurrencyHelpers

/// Between the network and the screen.
///
/// The reader takes one event after the other. Output that waits is joined into bigger pieces, and when
/// too much is waiting `isFull` tells the network side to stop reading, so that `cat hugefile` cannot
/// eat the memory of the phone.
final class EventQueue: Sendable {
    static let highWater = 512 * 1024
    static let lowWater = 128 * 1024
    static let largestPiece = 64 * 1024

    private struct Waiter {
        let id: UInt64
        let continuation: CheckedContinuation<ConnectionEvent?, Never>
    }

    private struct State {
        var items: [ConnectionEvent] = []
        var head = 0
        var bytes = 0
        var waiters: [Waiter] = []
        var cancelled: Set<UInt64> = []
        var nextID: UInt64 = 0
        var finished = false
        var wasFull = false
        var onRoom: (@Sendable () -> Void)?

        mutating func pop() -> ConnectionEvent? {
            guard head < items.count else { return nil }
            let event = items[head]
            items[head] = .connecting  // lets go of the bytes
            head += 1
            if head == items.count {
                items.removeAll(keepingCapacity: true)
                head = 0
            } else if head > 256 {
                items.removeFirst(head)
                head = 0
            }
            if case .output(let data) = event { bytes -= data.count }
            return event
        }
    }

    private let state = NIOLockedValueBox(State())

    var stream: AsyncStream<ConnectionEvent> {
        AsyncStream { await self.next() }
    }

    /// Called whenever the queue was full and has room again.
    func onRoom(_ action: @escaping @Sendable () -> Void) {
        state.withLockedValue { $0.onRoom = action }
    }

    var isFull: Bool {
        state.withLockedValue { $0.wasFull }
    }

    /// How much output waits for the screen.
    var waitingBytes: Int { state.withLockedValue { $0.bytes } }

    /// Puts an event at the end. After `.closed` nothing is taken any more.
    func push(_ event: ConnectionEvent) {
        let wake: (Waiter, ConnectionEvent)? = state.withLockedValue { state in
            guard !state.finished else { return nil }
            if case .closed = event { state.finished = true }
            if !state.waiters.isEmpty {
                return (state.waiters.removeFirst(), event)
            }
            if case .output(let new) = event {
                state.bytes += new.count
                if state.bytes >= Self.highWater { state.wasFull = true }
                if state.items.count > state.head, case .output(var last) = state.items[state.items.count - 1],
                    last.count + new.count <= Self.largestPiece
                {
                    state.items[state.items.count - 1] = .connecting  // so that `last` is the only owner
                    last.append(contentsOf: new)
                    state.items[state.items.count - 1] = .output(last)
                    return nil
                }
            }
            state.items.append(event)
            return nil
        }
        if let (waiter, event) = wake { waiter.continuation.resume(returning: event) }
    }

    func next() async -> ConnectionEvent? {
        let id = state.withLockedValue { state -> UInt64 in
            state.nextID += 1
            return state.nextID
        }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<ConnectionEvent?, Never>) in
                enum Outcome {
                    case now(ConnectionEvent?, (@Sendable () -> Void)?)
                    case wait
                }
                let outcome: Outcome = state.withLockedValue { state in
                    if state.cancelled.remove(id) != nil { return .now(nil, nil) }
                    if let event = state.pop() {
                        var room: (@Sendable () -> Void)?
                        if state.wasFull, state.bytes <= Self.lowWater {
                            state.wasFull = false
                            room = state.onRoom
                        }
                        return .now(event, room)
                    }
                    if state.finished { return .now(nil, nil) }
                    state.waiters.append(Waiter(id: id, continuation: continuation))
                    return .wait
                }
                if case .now(let event, let room) = outcome {
                    continuation.resume(returning: event)
                    room?()
                }
            }
        } onCancel: {
            let waiter = state.withLockedValue { state -> Waiter? in
                if let index = state.waiters.firstIndex(where: { $0.id == id }) {
                    return state.waiters.remove(at: index)
                }
                state.cancelled.insert(id)
                return nil
            }
            waiter?.continuation.resume(returning: nil)
        }
    }

    /// The connection object is gone: nobody will ever push again.
    func finish() {
        let waiters = state.withLockedValue { state -> [Waiter] in
            state.finished = true
            defer { state.waiters = [] }
            return state.waiters
        }
        for waiter in waiters { waiter.continuation.resume(returning: nil) }
    }
}
