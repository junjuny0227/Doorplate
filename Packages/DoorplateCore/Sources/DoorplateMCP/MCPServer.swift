import Foundation

/// Line-delimited JSON-RPC 2.0 for the Model Context Protocol over stdio (spec 6.5). One request
/// line in, at most one response line out; notifications get no response.
public struct MCPServer: Sendable {
  public static let supportedVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
  static let instructions = """
    Doorplate knows which project owns each local TCP port on this Mac. Before starting a dev \
    server, call list_servers to see what is already running, and find_free_port instead of \
    guessing a port. To stop a server, call stop_server instead of lsof or kill: it stops only \
    servers you started, and tells you when a server belongs to the user. Servers marked \
    leftover were started by a coding agent session that has ended; mention them to the user, \
    who can clean them up from the Doorplate menu.
    """

  private let tools: ServerTools
  private let version: String

  public init(tools: ServerTools, version: String) {
    self.tools = tools
    self.version = version
  }

  public func handle(_ line: String) async -> String? {
    guard let object = try? JSONSerialization.jsonObject(with: Data(line.utf8)) else {
      return error(id: NSNull(), code: -32700, "Parse error")
    }
    guard let request = object as? [String: Any], let method = request["method"] as? String
    else {
      return error(id: NSNull(), code: -32600, "Invalid request")
    }
    // Requests carry an id; notifications (e.g. notifications/initialized) do not.
    guard let id = request["id"], !(id is NSNull) else { return nil }
    let params = request["params"] as? [String: Any] ?? [:]
    switch method {
    case "initialize":
      let requested = params["protocolVersion"] as? String
      let chosen =
        requested.flatMap { Self.supportedVersions.contains($0) ? $0 : nil }
        ?? Self.supportedVersions[0]
      return result(
        id: id,
        [
          "protocolVersion": chosen,
          "capabilities": ["tools": [String: Any]()],
          "serverInfo": ["name": "doorplate", "version": version],
          "instructions": Self.instructions,
        ])
    case "ping":
      return result(id: id, [:])
    case "tools/list":
      return result(id: id, ["tools": Self.toolDefinitions])
    case "tools/call":
      return await call(id: id, params: params)
    default:
      return error(id: id, code: -32601, "Method not found: \(method)")
    }
  }

  private func call(id: Any, params: [String: Any]) async -> String {
    let arguments = params["arguments"] as? [String: Any] ?? [:]
    let outcome: ToolResult
    switch params["name"] as? String {
    case "list_servers":
      outcome = await tools.listServers(
        includeHidden: arguments["include_hidden"] as? Bool ?? false)
    case "find_free_port":
      let preferred = arguments["preferred"].flatMap(Self.port)
      if arguments["preferred"] != nil, preferred == nil {
        return error(id: id, code: -32602, "preferred must be a port number from 1 to 65535")
      }
      outcome = await tools.findFreePort(preferred: preferred)
    case "stop_server":
      guard let port = arguments["port"].flatMap(Self.port) else {
        return error(id: id, code: -32602, "port must be a port number from 1 to 65535")
      }
      outcome = await tools.stopServer(port: port, force: arguments["force"] as? Bool ?? false)
    case let name:
      return error(id: id, code: -32602, "Unknown tool: \(name ?? "(none)")")
    }
    return result(
      id: id,
      ["content": [["type": "text", "text": outcome.text]], "isError": outcome.isError])
  }

  private static func port(_ value: Any) -> UInt16? {
    // JSON numbers arrive as NSNumber; a Bool is an NSNumber too and must not count.
    guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
      return nil
    }
    let double = number.doubleValue
    guard double >= 1, double <= 65_535, double.rounded() == double else { return nil }
    return UInt16(double)
  }

  // Computed: a stored [String: Any] is not Sendable.
  static var toolDefinitions: [[String: Any]] {
    [
      [
        "name": "list_servers",
        "title": "List local servers",
        "description":
          "List the TCP ports open on this Mac with the project, tool, folder, git branch, PID, "
          + "memory and URL of each. startedByYou tells which servers you may stop; startedBy "
          + "names the coding agent that started a server, and leftover means that agent has "
          + "ended. Call this "
          + "before starting a dev server.",
        "inputSchema": [
          "type": "object",
          "properties": [
            "include_hidden": [
              "type": "boolean",
              "description":
                "Also list developer tools, other apps and macOS services (default false).",
            ]
          ],
        ],
        "annotations": ["readOnlyHint": true],
      ],
      [
        "name": "find_free_port",
        "title": "Find a free port",
        "description":
          "Return a TCP port no server is listening on, starting at preferred (default 3000). "
          + "Use it instead of guessing a port.",
        "inputSchema": [
          "type": "object",
          "properties": [
            "preferred": [
              "type": "integer", "minimum": 1, "maximum": 65_535,
              "description": "First port to try.",
            ]
          ],
        ],
        "annotations": ["readOnlyHint": true],
      ],
      [
        "name": "stop_server",
        "title": "Stop a server you started",
        "description":
          "Stop the server listening on a port, only if you started it (it descends from your "
          + "process). Servers the user started are refused: ask the user instead. Use this "
          + "instead of lsof or kill.",
        "inputSchema": [
          "type": "object",
          "properties": [
            "port": ["type": "integer", "minimum": 1, "maximum": 65_535],
            "force": [
              "type": "boolean",
              "description": "Kill immediately (SIGKILL) instead of asking it to quit.",
            ],
          ],
          "required": ["port"],
        ],
        "annotations": ["destructiveHint": true, "idempotentHint": true],
      ],
    ]
  }

  private func result(id: Any, _ value: [String: Any]) -> String {
    encode(["jsonrpc": "2.0", "id": id, "result": value])
  }

  private func error(id: Any, code: Int, _ message: String) -> String {
    encode(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]])
  }

  private func encode(_ value: [String: Any]) -> String {
    let data =
      (try? JSONSerialization.data(
        withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes]))
      ?? Data(
        #"{"jsonrpc":"2.0","id":null,"error":{"code":-32603,"message":"Internal error"}}"#.utf8)
    return String(decoding: data, as: UTF8.self)
  }
}
