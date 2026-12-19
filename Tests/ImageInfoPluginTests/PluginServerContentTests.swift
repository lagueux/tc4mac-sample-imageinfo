import CoreGraphics
import Foundation
import ImageIO
import Testing
import TCPluginSDK
@testable import ImageInfoKit

/// Drives the same `PluginServer` that `main.swift` runs, over in-memory
/// pipes, the way the host talks to the plugin process. Every reply is read
/// before standard input is closed: at end of input the server cancels
/// whatever is still running, so closing first would race the requests.
private func exchange(_ requests: [PluginWire.Request]) async throws -> [Int: PluginWire.Response] {
    let toPlugin = Pipe()
    let fromPlugin = Pipe()
    let server = PluginServer(
        id: "com.tc4mac.sample.imageinfo",
        displayName: "Image properties (sample)",
        content: ImagePropertiesProvider())
    let input = toPlugin.fileHandleForReading
    let output = fromPlugin.fileHandleForWriting
    let running = Task { await server.run(input: input, output: output) }

    for request in requests {
        try toPlugin.fileHandleForWriting.write(
            contentsOf: PluginWire.checkedFrame(PluginWire.encode(request)))
    }

    let replies = fromPlugin.fileHandleForReading
    var responses: [Int: PluginWire.Response] = [:]
    while responses.count < requests.count {
        let length = try PluginWire.frameLength(try readExactly(4, from: replies))
        let response = try PluginWire.decode(
            PluginWire.Response.self, from: try readExactly(length, from: replies))
        responses[response.id] = response
    }

    try toPlugin.fileHandleForWriting.close()
    await running.value
    try output.close()
    return responses
}

/// Blocks until `count` bytes have arrived; a closed pipe before then fails
/// the test instead of hanging it.
private func readExactly(_ count: Int, from handle: FileHandle) throws -> Data {
    var data = Data()
    while data.count < count {
        guard let chunk = try handle.read(upToCount: count - data.count), !chunk.isEmpty else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data.append(chunk)
    }
    return data
}

private func request<T: Encodable>(_ id: Int, _ method: String, _ value: T) throws -> PluginWire.Request {
    PluginWire.Request(id: id, method: method, payload: try PluginWire.encode(value))
}

func pngFile(width: Int, height: Int) throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("server-\(UUID().uuidString).png")
    let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    #expect(CGImageDestinationFinalize(destination))
    return url
}

@Suite("The plugin process, served by PluginServer")
struct PluginServerContentTests {
    @Test("hello names the plugin and claims no file-system or packer capability")
    func hello() async throws {
        let responses = try await exchange([PluginWire.Request(id: 1, method: PluginWire.Method.hello)])
        let hello = try PluginWire.decode(PluginWire.Hello.self, from: #require(responses[1]?.payload))
        #expect(hello.id == "com.tc4mac.sample.imageinfo")
        #expect(hello.displayName == "Image properties (sample)")
        #expect(hello.sdkVersion == PluginWire.sdkVersion)
        #expect(hello.fileSystemCapabilities == nil)
        #expect(hello.packerCapabilities == nil)
    }

    @Test("content.fields lists every field with its kind")
    func fields() async throws {
        let responses = try await exchange([
            PluginWire.Request(id: 2, method: PluginWire.Method.contentFields)
        ])
        let fields = try PluginWire.decode(
            PluginPayload.Fields.self, from: #require(responses[2]?.payload))
        #expect(fields.fields.count == 13)
        #expect(fields.fields.contains { $0.id == "img.megapixels" && $0.kind == "decimal" })
    }

    @Test("content.value answers a value for an image and a blank for anything else")
    func values() async throws {
        let image = try pngFile(width: 40, height: 30)
        let text = FileManager.default.temporaryDirectory
            .appendingPathComponent("server-\(UUID().uuidString).txt")
        try Data("not an image".utf8).write(to: text)
        defer {
            try? FileManager.default.removeItem(at: image)
            try? FileManager.default.removeItem(at: text)
        }

        let responses = try await exchange([
            try request(3, PluginWire.Method.contentValue,
                        PluginPayload.FieldRequest(field: "img.width", path: image.path)),
            try request(4, PluginWire.Method.contentValue,
                        PluginPayload.FieldRequest(field: "img.width", path: text.path))
        ])
        let width = try PluginWire.decode(FieldValueDTO.self, from: #require(responses[3]?.payload))
        #expect(width.value == .number(40))
        #expect(responses[4]?.payload == nil)
        #expect(responses[4]?.error == nil)
    }

    @Test("a method the plugin does not serve is refused, not ignored")
    func unsupported() async throws {
        let responses = try await exchange([
            try request(5, PluginWire.Method.list, PluginPayload.Path(path: "/"))
        ])
        #expect(responses[5]?.error?.error == .notSupported(PluginWire.Method.list))
    }
}
