import NIOCore
import NIOEmbedded
import Testing

@testable import TerminalCore

/// What the library gets to see, however the network cuts the bytes.
@Suite struct WireTests {
    private final class Library: ChannelInboundHandler {
        typealias InboundIn = ByteBuffer
        var seen: [String] = []
        func channelRead(context: ChannelHandlerContext, data: NIOAny) {
            seen.append(unwrapInboundIn(data).readableBytesView.map { String($0) }.joined(separator: " "))
        }
        func channelReadComplete(context: ChannelHandlerContext) { seen.append("done") }
    }

    private func packet(_ payload: [UInt8]) -> [UInt8] {
        [0, 0, 0, UInt8(payload.count + 5), 4] + payload + [0, 0, 0, 0]
    }

    @Test(arguments: [1, 2, 3, 5, 7, 11, 64, 1000]) func onePacketAtATime(piece: Int) throws {
        let library = Library()
        let channel = EmbeddedChannel()
        try channel.pipeline.syncOperations.addHandlers(Wire(), library)
        let tag = [UInt8](repeating: 9, count: Wire.tagLength)
        // Before NEWKEYS (21) there is no tag after a packet, from then on there is.
        let parts: [[UInt8]] = [
            Array("Welcome\r\n".utf8), Array("SSH-2.0-x\r\n".utf8), packet([20, 1, 2, 3]), packet([31]), packet([21]),
            packet([94, 5, 5]) + tag, packet([20]) + tag, packet([93]) + tag,
        ]
        let all = parts.flatMap { $0 }
        for start in stride(from: 0, to: all.count, by: piece) {
            channel.pipeline.fireChannelRead(ByteBuffer(bytes: all[start..<min(start + piece, all.count)]))
            channel.pipeline.fireChannelReadComplete()
        }
        #expect(library.seen == parts.flatMap { [$0.map { String($0) }.joined(separator: " "), "done"] })
        _ = try? channel.finish()
    }

    @Test func aLengthThatCannotBeIsLeftToTheLibrary() throws {
        let library = Library()
        let channel = EmbeddedChannel()
        try channel.pipeline.syncOperations.addHandlers(Wire(), library)
        channel.pipeline.fireChannelRead(ByteBuffer(string: "SSH-2.0-x\r\n"))
        channel.pipeline.fireChannelRead(ByteBuffer(bytes: [255, 255, 255, 255, 1]))
        channel.pipeline.fireChannelRead(ByteBuffer(bytes: [7]))
        #expect(library.seen.dropFirst(2) == ["255 255 255 255 1", "done", "7", "done"])
        _ = try? channel.finish()
    }
}
