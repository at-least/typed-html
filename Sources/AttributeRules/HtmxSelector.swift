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
/// before it, those in a string too. `isMarkOpen`: at the end they are not as many, and what follows is of the last piece.
private func splitByHtmx(
  _ scalars: [Unicode.Scalar]
) -> (pieces: [Range<Int>], isMarkOpen: Bool) {
  var pieces: [Range<Int>] = []
  var start = 0
  var marks = 0
  for index in scalars.indices {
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

/// The selector of a `from:` or a `root:` in htmx's own words, written so that htmx reads each of its selectors as it stands
/// (decision 58); nil where it does. `keyword`: the word before its parentheses, which htmx reads for the first piece alone.
package func rewrittenForHtmx(_ list: String, after keyword: String?) -> String? {
  guard list.utf8.contains(UInt8(ascii: ",")) else { return nil }
  let global = "global "
  let read = String(list.unicodeScalars.drop(while: isHtmxSpace))
  if keyword == nil, read.utf8.starts(with: global.utf8) {
    let rest = String(read.unicodeScalars.dropFirst(global.utf8.count))
    return rewrittenForHtmx(rest, after: nil).map { global + $0 }
  }
  let scalars = Array(list.unicodeScalars)
  let isQuoted = quotedPlaces(scalars)
  let pieces = htmxPieces(list)
  let commas = scalars.indices.filter { scalars[$0] == "," && !isQuoted[$0] }
  let selectors = zip([0] + commas.map { $0 + 1 }, commas + [scalars.count])
    .map { piece(scalars, isQuoted, $0..<$1).text }
  let isChanged = pieces.contains(where: \.isChanged)
  if let keyword {
    guard isChanged || pieces.count > 1 else { return nil }
    return selectors.filter { !$0.isEmpty }.map { "\(keyword) \(escapedForHtmx($0))" }
      .joined(separator: ",")
  }
  // What is no word of htmx's it joins by commas again, those of a string or a name too.
  let words = { (texts: [String]) -> [ByteText] in
    texts.filter(isOfHtmxsWords).map { ByteText($0) }
  }
  guard isChanged || words(pieces.map(\.text)) != words(selectors) else { return nil }
  let written = escapedForHtmx(list)
  // A "<" outside a string is no CSS, and no escape makes it that.
  return written.hasBytes(of: list) ? nil : written
}

/// `selector` with CSS's escape for what htmx reads in a string or a name: a comma, a mark, and an escaped whitespace, which
/// it takes off an end.
private func escapedForHtmx(_ selector: String) -> String {
  let scalars = Array(selector.unicodeScalars)
  let isQuoted = quotedPlaces(scalars)
  var written = String.UnicodeScalarView()
  var isEscaped = false
  for (index, scalar) in scalars.enumerated() {
    let next = index + 1 < scalars.count ? scalars[index + 1] : nil
    let isReadByHtmx =
      scalar == "," || scalar == "<" || scalar == "/" && next == ">"
      || isEscaped && isHtmxSpace(scalar)
    if isQuoted[index] && isReadByHtmx {
      if isEscaped { written.removeLast() }
      written.append(contentsOf: cssEscape(scalar).unicodeScalars)
      // CSS takes one whitespace after an escape for its end.
      if next.map(isHtmxSpace) == true { written.append(" ") }
    } else {
      written.append(scalar)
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
