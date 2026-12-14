import Testing

@testable import DoorplateMenu

struct MemoryTextTests {
  @Test(arguments: [
    (UInt64(0), "0 MB"),
    (300_000, "1 MB"),
    (432_013_312, "412 MB"),
    (1_073_217_536, "1.0 GB"),
    (1_395_864_371, "1.3 GB"),
    (12_884_901_888, "12.0 GB"),
  ])
  func formats(bytes: UInt64, text: String) {
    #expect(MemoryText.format(bytes) == text)
  }
}
