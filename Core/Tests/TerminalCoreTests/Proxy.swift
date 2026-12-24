import NIOConcurrencyHelpers
import NIOCore
import NIOPosix

/// Stands between the app and a real server and does what networks do: goes silent, breaks, damages.
final class Proxy: Sendable {
    struct Behaviour: Sendable {
        var host: String
        var port: Int
        /// Nothing gets through any more, and nobody is told. Like a phone in a tunnel.
        var isSilent = false
        /// How long everything takes, in each direction.
        var delay = TimeAmount.zero
        /// Written over the length of the next packet from the server.
        var falseLength: UInt32?
        /// Changes one byte in every piece from the server, once so many bytes have passed.
        var damageAfter: Int?
    }

    private static let threads = MultiThreadedEventLoopGroup(numberOfThreads: 1)
    let behaviour: NIOLockedValueBox<Behaviour>
    private let channels = NIOLockedValueBox<[any Channel]>([])
    private let listener: any Channel

    var port: Int { listener.localAddress?.port ?? 0 }

    init(host: String, port: Int = 22) async throws {
        let behaviour = NIOLockedValueBox(Behaviour(host: host, port: port))
        self.behaviour = behaviour
        let channels = channels
        listener = try await ServerBootstrap(group: Self.threads)
            .childChannelInitializer { front in
                let target = behaviour.withLockedValue { $0 }
                channels.withLockedValue { $0.append(front) }
                return ClientBootstrap(group: front.eventLoop).connect(host: target.host, port: target.port).flatMap { back in
                    channels.withLockedValue { $0.append(back) }
                    return front.pipeline.addHandler(Pipe(to: back, behaviour, fromServer: false)).flatMap {
                        back.pipeline.addHandler(Pipe(to: front, behaviour, fromServer: true))
                    }
                }
            }
            .bind(host: "127.0.0.1", port: 0).get()
    }

    func change(_ action: (inout Behaviour) -> Void) { behaviour.withLockedValue(action) }

    /// Breaks all connections at once, without a goodbye of SSH.
    func cut() async {
        for channel in channels.withLockedValue({ $0 }) { try? await channel.close() }
    }

    func stop() async {
        await cut()
        try? await listener.close()
    }

    private final class Pipe: ChannelInboundHandler, Sendable {
        typealias InboundIn = ByteBuffer
        private let other: any Channel
        private let behaviour: NIOLockedValueBox<Behaviour>
        private let fromServer: Bool
        private let passed = NIOLockedValueBox(0)

        init(to other: any Channel, _ behaviour: NIOLockedValueBox<Behaviour>, fromServer: Bool) {
            (self.other, self.behaviour, self.fromServer) = (other, behaviour, fromServer)
        }

        func channelRead(context: ChannelHandlerContext, data: NIOAny) {
            var buffer = unwrapInboundIn(data)
            let now = behaviour.withLockedValue { $0 }
            guard !now.isSilent else { return }
            if fromServer, let length = now.falseLength, buffer.readableBytes >= 4 {
                behaviour.withLockedValue { $0.falseLength = nil }
                buffer.setInteger(length, at: buffer.readerIndex)
            }
            let total = passed.withLockedValue { $0 += buffer.readableBytes; return $0 }
            if fromServer, let after = now.damageAfter, total > after, buffer.readableBytes > 0 {
                let index = buffer.readerIndex + Int.random(in: 0..<buffer.readableBytes)
                buffer.setInteger(UInt8.random(in: 0...255), at: index)
            }
            guard now.delay > .zero else { return other.writeAndFlush(buffer, promise: nil) }
            context.eventLoop.scheduleTask(in: now.delay) { [other, buffer] in other.writeAndFlush(buffer, promise: nil) }
        }

        func channelInactive(context: ChannelHandlerContext) { other.close(promise: nil) }
        func errorCaught(context: ChannelHandlerContext, error: any Error) { context.close(promise: nil) }
    }
}

/// A server that says something fixed to everybody. For everything that is not SSH, or only pretends to be.
final class Parrot: Sendable {
    private static let threads = MultiThreadedEventLoopGroup(numberOfThreads: 1)
    private let listener: any Channel
    var port: Int { listener.localAddress?.port ?? 0 }

    /// - Parameter hangsUp: closes after it has spoken.
    init(_ words: [UInt8], hangsUp: Bool) async throws {
        listener = try await ServerBootstrap(group: Self.threads)
            .childChannelInitializer { channel in
                channel.pipeline.addHandler(Speaker(words, hangsUp))
            }
            .bind(host: "127.0.0.1", port: 0).get()
    }

    func stop() async { try? await listener.close() }

    private final class Speaker: ChannelInboundHandler, Sendable {
        typealias InboundIn = ByteBuffer
        let words: [UInt8]
        let hangsUp: Bool
        init(_ words: [UInt8], _ hangsUp: Bool) { (self.words, self.hangsUp) = (words, hangsUp) }

        func channelActive(context: ChannelHandlerContext) {
            context.channel.writeAndFlush(ByteBuffer(bytes: words), promise: nil)
            if hangsUp {
                let channel = context.channel
                context.eventLoop.scheduleTask(in: .milliseconds(150)) { channel.close(promise: nil) }
            }
        }
        func channelRead(context: ChannelHandlerContext, data: NIOAny) {}
        func errorCaught(context: ChannelHandlerContext, error: any Error) { context.close(promise: nil) }
    }
}
