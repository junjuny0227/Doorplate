import DoorplateCore
import Foundation
import Testing

@testable import DoorplateMCP

private func makeServer() -> MCPServer {
  MCPServer(
    tools: ServerTools(
      environment: FakeEnvironment(
        snapshot: snapshot(apps: [server(3000, pid: 60, title: "api")]), parents: lineage,
        records: agentRecords)),
    version: "0.9.0")
}

private func send(_ line: String) async throws -> [String: Any] {
  let response = try #require(await makeServer().handle(line))
  #expect(!response.contains("\n"))
  return try #require(JSONSerialization.jsonObject(with: Data(response.utf8)) as? [String: Any])
}

@Test func initializeNegotiatesTheVersionAndExplainsUse() async throws {
  let reply = try await send(
    #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#)
  let result = try #require(reply["result"] as? [String: Any])
  #expect(reply["id"] as? Int == 1)
  #expect(result["protocolVersion"] as? String == "2025-06-18")
  #expect((result["serverInfo"] as? [String: Any])?["version"] as? String == "0.9.0")
  #expect((result["instructions"] as? String)?.contains("stop_server instead of lsof") == true)
  let unknown = try await send(
    #"{"jsonrpc":"2.0","id":"a","method":"initialize","params":{"protocolVersion":"1999-01-01"}}"#)
  #expect(unknown["id"] as? String == "a")
  #expect(
    (unknown["result"] as? [String: Any])?["protocolVersion"] as? String
      == MCPServer.supportedVersions[0])
}

@Test func notificationsGetNoReply() async {
  #expect(
    await makeServer().handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#) == nil)
}

@Test func listsThreeTools() async throws {
  let reply = try await send(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)
  let tools = try #require((reply["result"] as? [String: Any])?["tools"] as? [[String: Any]])
  #expect(tools.map { $0["name"] as? String } == ["list_servers", "find_free_port", "stop_server"])
}

@Test func callReturnsTextContent() async throws {
  let reply = try await send(
    #"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"find_free_port","arguments":{}}}"#
  )
  let result = try #require(reply["result"] as? [String: Any])
  #expect(result["isError"] as? Bool == false)
  let text = try #require((result["content"] as? [[String: Any]])?.first?["text"] as? String)
  #expect(text.contains(#""port":3001"#))
}

@Test func toolErrorsStayInTheResult() async throws {
  let reply = try await send(
    #"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"stop_server","arguments":{"port":5432}}}"#
  )
  #expect((reply["result"] as? [String: Any])?["isError"] as? Bool == true)
}

@Test(arguments: [
  (#"not json"#, -32700),
  (#"[1,2]"#, -32600),
  (#"{"jsonrpc":"2.0","id":5,"method":"resources/list"}"#, -32601),
  (#"{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"rm_rf"}}"#, -32602),
  (
    #"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"stop_server","arguments":{"port":70000}}}"#,
    -32602
  ),
  (
    #"{"jsonrpc":"2.0","id":8,"method":"tools/call","params":{"name":"stop_server","arguments":{"port":true}}}"#,
    -32602
  ),
  (
    #"{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"find_free_port","arguments":{"preferred":"3000"}}}"#,
    -32602
  ),
])
func protocolErrors(line: String, code: Int) async throws {
  let reply = try await send(line)
  #expect((reply["error"] as? [String: Any])?["code"] as? Int == code)
}

@Test func pingAnswersEmpty() async throws {
  let reply = try await send(#"{"jsonrpc":"2.0","id":10,"method":"ping"}"#)
  #expect((reply["result"] as? [String: Any])?.isEmpty == true)
}
