import ImageInfoKit
import TCPluginSDK

/// The content plugin: it answers with field *values*, never with anything
/// drawn. Those values become custom columns, searchable fields, and
/// Multi-Rename `[=field]` placeholders — sortable by the number behind
/// them, not by the text shown.
///
/// `PluginServer` owns the process: framing, the `hello` handshake, running
/// requests concurrently, and the host's `cancel`. The plugin only supplies
/// the provider.
await PluginServer(
    id: "com.tc4mac.sample.imageinfo",
    displayName: "Image properties (sample)",
    content: ImagePropertiesProvider()
).run()
