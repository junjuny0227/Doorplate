import Foundation

/// Memory sizes for the submenu's info line (spec 8.2), on Activity Monitor's 1024 base:
/// whole MB below 1 GB, one decimal of GB above. The units read the same in every language.
public enum MemoryText {
  public static func format(_ bytes: UInt64) -> String {
    let megabytes = (Double(bytes) / 1_048_576).rounded()
    if megabytes < 1024 { return "\(max(Int(megabytes), bytes > 0 ? 1 : 0)) MB" }
    return String(format: "%.1f GB", Double(bytes) / 1_073_741_824)
  }
}
