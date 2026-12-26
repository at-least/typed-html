// How htmx 2.0.11 takes a selector, and a list of them, apart (decision 27): querySelectorAllExt and normalizeSelector
// of its dist/htmx.js. By scalar, as it reads UTF-16 units.

/// `selector` as htmx reads it whole: between "<" and "/>" it splits at no comma, and it takes the two off. Written so
/// everywhere but in hx-trigger, whose parser starts a string at the "/".
package func markedForHtmx(_ selector: String) -> String {
  selector.utf8.contains(UInt8(ascii: ",")) ? "<\(selector)/>" : selector
}

/// Whether htmx takes `item`, a selector as it is written, for one item of its list, and the next for another.
package func isOneItem(_ item: String, isLast: Bool) -> Bool {
  let (pieces, isMarkOpen) = splitByHtmx(Array(item.unicodeScalars))
  return pieces.count == 1 && (isLast || !isMarkOpen)
}

/// The places of the pieces that querySelectorAllExt splits `scalars` into: at each comma that has as many "<" as "/>"
/// before it, those in a string too, but for the places of `text`, which are passed over. `isMarkOpen`: at the end they are
/// not as many, and what follows is of the last piece.
private func splitByHtmx(
  _ scalars: [Unicode.Scalar], passingOver text: [Bool]? = nil
) -> (pieces: [Range<Int>], isMarkOpen: Bool) {
  var pieces: [Range<Int>] = []
  var start = 0
  var marks = 0
  for index in scalars.indices where text?[index] != true {
    if scalars[index] == "," && marks == 0 {
      pieces.append(start..<index)
      start = index + 1
    } else if scalars[index] == "<" {
      marks += 1
    } else if scalars[index] == "/" && index + 1 < scalars.count && scalars[index + 1] == ">" {
      marks -= 1
    }
  }
  return (pieces + [start..<scalars.count], marks != 0)
}

/// A word that htmx reads at a selector's start. Not "body", which is the same element to it and to CSS.
package enum HtmxKeyword: String, CaseIterable, Sendable {
  case this, closest, find, next, nextElementSibling, previous, previousElementSibling
  /// findAttributeTargets alone reads it, for the lists (`holdsInherit`).
  case inherit
  case document, window, root, host
  /// Read before a selector is split, so at its start alone.
  case global

  /// How htmx reads it in a piece after a comma too, where every other word is CSS to it.
  fileprivate var inPieces: [HtmxPieceForm] {
    switch self {
    case .this, .inherit, .global: []
    case .closest, .find: [.beforeASelector]
    case .next, .previous: [.alone, .beforeASelector]
    case .nextElementSibling, .previousElementSibling, .document, .window, .root, .host: [.alone]
    }
  }
}

private enum HtmxPieceForm {
  /// The word is the whole piece.
  case alone
  /// The word, a space and a selector.
  case beforeASelector
}

/// Whether htmx reads a piece after a comma as a word of its own and no CSS. "body" is one, as it may be a part of a
/// string, which is no element.
private func isOfHtmxsWords(_ piece: String) -> Bool {
  piece.hasBytes(of: "body")
    || HtmxKeyword.allCases.contains { keyword in
      keyword.inPieces.contains { form in
        switch form {
        case .alone: piece.hasBytes(of: keyword.rawValue)
        case .beforeASelector: piece.utf8.starts(with: (keyword.rawValue + " ").utf8)
        }
      }
    }
}

/// Between JavaScript's whitespace.
package func htmxWords(_ text: String) -> [String] {
  text.unicodeScalars.split(whereSeparator: isHtmxSpace).map { String($0) }
}

/// The word of htmx's that `selector` starts with.
package func htmxKeyword(startsIn selector: String) -> HtmxKeyword? {
  guard let first = htmxWords(selector).first else { return nil }
  return HtmxKeyword.allCases.first { first.hasBytes(of: $0.rawValue) }
}

/// Whether findAttributeTargets, which looks for the word in the whole attribute, finds it between two commas.
package func holdsInherit(_ selector: String) -> Bool {
  selector.unicodeScalars.split(separator: ",", omittingEmptySubsequences: false)
    .dropFirst().dropLast().contains { piece in
      let words = htmxWords(String(piece))
      return words.count == 1 && words[0].hasBytes(of: "inherit")
    }
}

/// No CSS has a "<" or a "/" outside a string but an escaped one.
package func holdsHtmxsMarks(_ selector: String) -> Bool {
  let scalars = Array(selector.unicodeScalars)
  let isQuoted = quotedPlaces(scalars)
  return scalars.indices.contains { index in
    !isQuoted[index]
      && (scalars[index] == "<"
        || scalars[index] == "/" && index + 1 < scalars.count && scalars[index + 1] == ">")
  }
}

/// Whether htmx reads a piece of the selector, unmarked, otherwise than it stands. A comma of CSS's own list splits it
/// too, and it joins what begins with no word of its own by commas again.
package func changesWhereHtmxSplitsIt(_ selector: String) -> Bool {
  let pieces = htmxPieces(selector)
  return pieces.contains(where: \.isChanged)
    || pieces.dropFirst().contains { isOfHtmxsWords($0.text) }
}

/// Unmarked. `isChanged`: htmx takes off what stands in one of CSS's strings, whitespace or marks at an end, or the
/// whitespace after a comma of a name (`.a\, b`), which there says that `b` stands in `.a\,`; or it drops the piece, an
/// empty last one, and with it the comma of the name before (`.a\,`, of which it asks for `.a\`).
package func htmxPieces(_ selector: String) -> [(text: String, isChanged: Bool)] {
  let scalars = Array(selector.unicodeScalars)
  let isQuoted = quotedPlaces(scalars)
  return splitByHtmx(scalars).pieces.map { piece(scalars, isQuoted, $0) }
}

/// What `htmxMisreading(of:after:)` finds.
package struct HtmxMisreading: Sendable {
  package enum Cause: Sendable {
    /// No selector stands in the parentheses after a word of htmx's.
    case nothing
    /// Only whitespace at a selector's end is lost, an escaped one.
    case endSpace
    /// The word before the parentheses is read for the first piece alone.
    case word
    /// A comma or a mark of a string or a name.
    case text
  }

  package let cause: Cause
  /// The selector to write in the parentheses, without a word before them. Nil where htmx's own marks stand in it, as they
  /// may hold commas of its list.
  package let written: String?
}

/// How querySelectorAllExt reads the selector of a `from:` or a `root:` in htmx's own words otherwise than it is written
/// (decision 58); nil where it does not. `keyword`: the word before its parentheses, which is written for all in them.
package func htmxMisreading(of list: String, after keyword: String?) -> HtmxMisreading? {
  let global = "global "
  let read = trimmedByHtmx(list)
  if keyword == nil, read.utf8.starts(with: global.utf8) {
    let rest = String(list.unicodeScalars.drop(while: isHtmxSpace).dropFirst(global.utf8.count))
    return htmxMisreading(of: rest, after: nil).map {
      HtmxMisreading(cause: $0.cause, written: $0.written.map { global + $0 })
    }
  }
  if isReadAsWritten(list, after: keyword) { return nil }
  if keyword != nil && writtenSelectors(list).allSatisfy(\.isEmpty) {
    return HtmxMisreading(cause: .nothing, written: nil)
  }
  let spaced = escapedForHtmx(list, endSpaceAlone: true)
  let isEndSpace = isReadAsWritten(spaced, after: keyword)
  let cause: HtmxMisreading.Cause = isEndSpace ? .endSpace : keyword == nil ? .text : .word
  if holdsHtmxsMarks(list) { return HtmxMisreading(cause: cause, written: nil) }
  let escaped = isEndSpace ? spaced : escapedForHtmx(list, endSpaceAlone: false)
  guard let keyword else { return HtmxMisreading(cause: cause, written: escaped) }
  let selectors = writtenSelectors(escaped).filter { !$0.isEmpty }
    .map { isOfHtmxsWords($0) ? $0 : "\(keyword) \($0)" }
  return HtmxMisreading(cause: cause, written: selectors.joined(separator: ","))
}

/// The same of a selector that htmx trims and gives whole to the browser's `matches`, a trigger's `target:`.
package func htmxMisreading(ofWhole selector: String) -> HtmxMisreading? {
  guard endsInAnEscapedSpace(selector) else { return nil }
  return HtmxMisreading(
    cause: .endSpace, written: escapedForHtmx(selector, endSpaceAlone: true))
}

private func trimmedByHtmx(_ text: String) -> String {
  let scalars = text.unicodeScalars.drop(while: isHtmxSpace)
  let end = scalars.lastIndex { !isHtmxSpace($0) }
  return end.map { String(scalars[...$0]) } ?? ""
}

/// Whether htmx takes a space after a "\" off the end of the selector, and leaves the "\".
package func endsInAnEscapedSpace(_ selector: String) -> Bool {
  !trimmed(selector).hasBytes(of: trimmedByHtmx(selector))
}

/// Whether htmx takes the same words of its own and the same CSS out of the list as stand in it. What is no word it joins by
/// commas again.
private func isReadAsWritten(_ list: String, after keyword: String?) -> Bool {
  func reading(_ pieces: [String]) -> [[ByteText]] {
    let css = pieces.filter { !isOfHtmxsWords($0) }.joined(separator: ",")
    return [pieces.filter(isOfHtmxsWords), writtenSelectors(css)].map { $0.map { ByteText($0) } }
  }
  func pieces(_ text: String) -> [String] {
    let pieces = htmxPieces(text).map(\.text)
    // It drops an empty last one.
    return pieces.last == "" ? pieces.dropLast() : pieces
  }
  let read = trimmedByHtmx(list)
  guard let keyword else { return reading(pieces(read)) == reading(writtenSelectors(list)) }
  // Nothing at all is the word alone, which the trigger's parser judges.
  return read.isEmpty
    || reading(pieces("\(keyword) \(read)")) == [[ByteText("\(keyword) \(trimmed(list))")], []]
}

/// The selectors that `list` is written to hold: htmx's reading, were it to know CSS's strings and escapes.
private func writtenSelectors(_ list: String) -> [String] {
  let scalars = Array(list.unicodeScalars)
  let pieces = splitByHtmx(scalars, passingOver: quotedPlaces(scalars)).pieces.map { range in
    var text = ""
    text.unicodeScalars.append(contentsOf: scalars[range])
    let piece = trimmed(text)
    let isMarked = piece.utf8.count > 2 && piece.utf8.first == UInt8(ascii: "<")
    return isMarked && piece.hasSuffix("/>")
      ? String(piece.unicodeScalars.dropFirst().dropLast(2)) : piece
  }
  return pieces.last == "" ? pieces.dropLast() : pieces
}

/// Without the whitespace at its ends, but one after a "\".
private func trimmed(_ text: String) -> String {
  var kept = trimmedByHtmx(text)
  let isEscaped = kept.utf8.reversed().prefix { $0 == UInt8(ascii: "\\") }.count % 2 == 1
  if isEscaped {
    let rest = text.unicodeScalars.drop(while: isHtmxSpace).dropFirst(kept.unicodeScalars.count)
    kept.unicodeScalars.append(contentsOf: rest.prefix(1))
  }
  return kept
}

/// `selector` with CSS's escape for what htmx reads in a string or a name: an escaped whitespace, which it takes off an end,
/// and, but for `endSpaceAlone`, a comma and a mark. A line break after a "\" in a string, which stands for nothing in CSS,
/// is left out with it.
private func escapedForHtmx(_ selector: String, endSpaceAlone: Bool) -> String {
  let scalars = Array(selector.unicodeScalars)
  let isQuoted = quotedPlaces(scalars)
  var written = String.UnicodeScalarView()
  var isEscaped = false
  // Of an escape by its number that `written` ends in, whose end the next whitespace would be: CSS takes one so.
  var escapeDigits = 0
  for (index, scalar) in scalars.enumerated() {
    let next = index + 1 < scalars.count ? scalars[index + 1] : nil
    let isLineBreak = ["\n", "\r", "\u{C}"].contains(scalar)
    let isReadByHtmx =
      isEscaped && isHtmxSpace(scalar)
      || !endSpaceAlone && (scalar == "," || scalar == "<" || scalar == "/" && next == ">")
    if isEscaped && isLineBreak && isQuoted[index - 1] {
      written.removeLast()
      if escapeDigits > 0 { written.append(" ") }
      escapeDigits = 0
    } else if isQuoted[index] && isReadByHtmx {
      if isEscaped { written.removeLast() }
      written.append(contentsOf: cssEscape(scalar).unicodeScalars)
      if next.map(isHtmxSpace) == true { written.append(" ") }
      escapeDigits = 6
    } else {
      written.append(scalar)
      let isDigit = scalar.properties.isASCIIHexDigit
      if isDigit && (isEscaped || 1...5 ~= escapeDigits) {
        escapeDigits = isEscaped ? 1 : escapeDigits + 1
      } else if scalar != "\\" {
        escapeDigits = 0
      }
    }
    isEscaped = !isEscaped && scalar == "\\"
  }
  return String(written)
}

/// A "\" and six hexadecimal digits, after which only a whitespace is taken for the escape's.
package func cssEscape(_ scalar: Unicode.Scalar) -> String {
  let digits = String(scalar.value, radix: 16)
  return "\\" + String(repeating: "0", count: 6 - digits.count) + digits
}

/// normalizeSelector's reading of the scalars at `range`.
private func piece(
  _ scalars: [Unicode.Scalar], _ isQuoted: [Bool], _ range: Range<Int>
) -> (text: String, isChanged: Bool) {
  var kept = range
  while let first = kept.first, isHtmxSpace(scalars[first]) { kept.removeFirst() }
  while let last = kept.last, isHtmxSpace(scalars[last]) { kept.removeLast() }
  let read = scalars[kept]
  if read.count > 2 && read.first == "<" && read.suffix(2).elementsEqual(["/", ">"]) {
    kept = kept.dropFirst().dropLast(2)
  }
  let left = Array(range.lowerBound..<kept.lowerBound) + Array(kept.upperBound..<range.upperBound)
  var text = ""
  text.unicodeScalars.append(contentsOf: scalars[kept])
  let isAfterACommaOfAName = range.lowerBound > 0 && isQuoted[range.lowerBound - 1]
  let isDropped = range.lowerBound == scalars.count
  return (
    text,
    isAfterACommaOfAName && isDropped
      || left.contains { isQuoted[$0] || isAfterACommaOfAName && $0 < kept.lowerBound }
  )
}

/// Of each scalar, whether it stands in one of CSS's strings, its quotes among them, or after a "\".
private func quotedPlaces(_ scalars: [Unicode.Scalar]) -> [Bool] {
  var quote: Unicode.Scalar?
  var isEscaped = false
  return scalars.map { scalar in
    if isEscaped {
      isEscaped = false
      return true
    }
    if scalar == "\\" {
      isEscaped = true
    } else if let open = quote {
      if scalar == open { quote = nil }
      return true
    } else if scalar == "\"" || scalar == "'" {
      quote = scalar
    }
    return quote != nil
  }
}
