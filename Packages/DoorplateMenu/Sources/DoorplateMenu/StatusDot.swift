import AppKit

public enum StatusDot {
  case running, longRunning, docker, system

  /// Width of the dot image. Rows inside a group widen the image by `MenuBuilder.indentWidth`
  /// instead of using `indentationLevel`, so every row's text starts at a known offset and the
  /// right column lines up (spec 8).
  public static let size: CGFloat = 8

  /// An empty image as wide as a dot: rows without a dot (group headers) keep the same text start.
  @MainActor public static func spacer() -> NSImage {
    NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in true }
  }

  @MainActor public func image(indent: CGFloat = 0) -> NSImage {
    let color: NSColor
    switch self {
    case .running: color = .systemGreen
    case .longRunning: color = .systemOrange
    case .docker: color = .systemBlue
    case .system: color = .secondaryLabelColor
    }
    let size = Self.size
    return NSImage(size: NSSize(width: size + indent, height: size), flipped: false) { _ in
      color.set()
      let dot = NSRect(x: indent, y: 0, width: size, height: size)
      let circle = NSBezierPath(ovalIn: dot.insetBy(dx: 0.5, dy: 0.5))
      if self == .system {
        circle.lineWidth = 1
        circle.stroke()
      } else {
        circle.fill()
      }
      return true
    }
  }
}
