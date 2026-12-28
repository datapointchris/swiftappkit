// Generates a target's client from the openapi.json and openapi-generator-config.yaml among its sources, through
// swift-openapi-generator's own command line tool.
//
// The generator's OpenAPIGenerator plugin reads the document as it stands. It drops every field whose schema is a
// union with `{"type": "null"}`, the way FastAPI writes a nullable field. So this plugin first
// runs openapi-null-unions-to-optionals, and generates from what that writes. The arguments and the output files copy
// the generator's own plugin at 1.14.4, the release Package.swift pins exactly.

import Foundation
import PackagePlugin

@main
struct GenerateClientFromOpenAPI: BuildToolPlugin {
    /// Every file the generator writes, used or not, as its `OutputFileName` lists them at 1.14.4. A bump of the
    /// generator's pin in Package.swift edits this list in the same change.
    static let generatedFiles = [
        "Types.swift", "Types+Components.swift", "Types+Operations.swift", "Types+Components+Schemas.swift",
        "Types+Components+Parameters.swift", "Types+Components+RequestBodies.swift",
        "Types+Components+Responses.swift", "Types+Components+Headers.swift", "Client.swift", "Server.swift",
    ]

    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        guard let target = target as? SourceModuleTarget else {
            return []
        }
        func file(named name: String) throws -> URL {
            guard let file = target.sourceFiles.first(where: { $0.url.lastPathComponent == name }) else {
                throw PluginFailure(description: "\(target.name) holds no \(name)")
            }
            return file.url
        }
        let document = try file(named: "openapi.json")
        let config = try file(named: "openapi-generator-config.yaml")
        let normalized = context.pluginWorkDirectoryURL.appending(path: "openapi.json")
        let sources = context.pluginWorkDirectoryURL.appending(path: "GeneratedSources")
        return [
            .buildCommand(
                displayName: "Rewrite \(target.name)'s null unions as optionals",
                executable: try context.tool(named: "openapi-null-unions-to-optionals").url,
                arguments: [document.path(percentEncoded: false), normalized.path(percentEncoded: false)],
                inputFiles: [document],
                outputFiles: [normalized]
            ),
            .buildCommand(
                displayName: "Generate \(target.name)'s client",
                executable: try context.tool(named: "swift-openapi-generator").url,
                arguments: [
                    "generate", normalized.path(percentEncoded: false), "--config", config.path(percentEncoded: false),
                    "--output-directory", sources.path(percentEncoded: false), "--plugin-source", "build",
                ],
                inputFiles: [normalized, config],
                outputFiles: Self.generatedFiles.map { sources.appending(path: $0) }
            ),
        ]
    }
}

struct PluginFailure: Error, CustomStringConvertible {
    let description: String
}
