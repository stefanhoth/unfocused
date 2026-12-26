import Foundation

/// Cleans text an Agent sent before it is stored or shown: names and titles are one line, without
/// control characters or characters that reverse the reading direction, and cut at a fixed length.
enum AgentText {
  static func clean(_ text: String, maxLength: Int) -> String {
    let flattened = String(
      String.UnicodeScalarView(text.unicodeScalars.compactMap { isBidiControl($0) ? nil : isBreak($0) ? " " : $0 })
    )
    return String(flattened.trimmingCharacters(in: .whitespaces).prefix(maxLength))
      .trimmingCharacters(in: .whitespaces)
  }

  private static func isBreak(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar.properties.generalCategory {
    case .control, .lineSeparator, .paragraphSeparator: true
    default: false
    }
  }

  private static func isBidiControl(_ scalar: Unicode.Scalar) -> Bool {
    (0x202A...0x202E).contains(scalar.value) || (0x2066...0x2069).contains(scalar.value)
  }
}
