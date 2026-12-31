internal import AttributeRules

// What the library says of a selector that htmx 2.0.11 takes apart otherwise than it is given (decision 27). The taking
// apart is AttributeRules' HtmxSelector.swift.

/// Where an `HxSelector` stands: in an attribute of its own, or in a trigger's `from:`.
enum HxSelectorPlace {
  case attribute
  case triggerSource
}

extension HtmxKeyword {
  /// The case that says it, if any.
  fileprivate var use: Wording? {
    switch self {
    case .this: ".this"
    case .closest: ".closest"
    case .find: ".find"
    case .next: ".next or .nextSibling"
    case .nextElementSibling: ".nextSibling"
    case .previous: ".previous or .previousSibling"
    case .previousElementSibling: ".previousSibling"
    case .inherit: ".inherit, which stands only in include, indicator or disabledElt"
    case .document, .window, .root, .host, .global: nil
    }
  }

  /// What a trigger's `from:` takes in its place.
  fileprivate var inTriggerSource: Wording? {
    switch self {
    case .this: ": \(leaveFromOut)"
    case .document: ": write from: .document"
    case .window: ": write from: .window"
    default: nil
    }
  }
}

let leaveFromOut: Wording = "leave from: out, as a trigger listens on its own element"

extension CSSSelector {
  /// What a refusal of `.css` says after the selector where it starts with a word of htmx's.
  func keywordRefusal(in place: HxSelectorPlace) -> Wording? {
    guard let keyword = keyword(in: place) else { return nil }
    let start: Wording = " starts with htmx's keyword \(code: keyword.rawValue)"
    if place == .triggerSource, let fix = keyword.inTriggerSource { return "\(start)\(fix)" }
    if let use = keyword.use { return "\(start): use \(use)" }
    return
      "\(start), which no case of HxSelector says: leave it out, and name an element of the page"
  }

  /// Of a selector that stands where no `HxSelector` does and that htmx reads as one. `subject` begins each refusal;
  /// `window` is the fix where the place has a case for it.
  func checkInSwap(_ subject: Wording, window: Wording? = nil, into found: inout InitRefusals) {
    let refusedBefore = found.list.count
    check(into: &found)
    guard !holdsHtmxsMarks(value) else { return }
    if let word = keyword(in: .attribute)?.rawValue {
      let fix: Wording =
        window.flatMap { word == "window" ? $0 : nil }
        ?? ", which is no CSS: give the CSS of the element itself, such as a class or \"main>form\""
      found.refuse(
        subject, .escaped(value), " starts with htmx's keyword \(code: word)\(fix)")
    }
    if !isOneItem(markedForHtmx(value), isLast: true) {
      found.refuse(subject, .escaped(value), marksInASwapsSelector)
    }
    // Of one between htmx's marks it takes the marks off after it has trimmed.
    if found.list.count == refusedBefore,
      let lost = escapedWhitespaceLostAtTheEnd(of: markedForHtmx(value))
    {
      found.refuse(subject, .escaped(value), endSpaceOfACSSSelector(lost))
    }
  }

  private func keyword(in place: HxSelectorPlace) -> HtmxKeyword? {
    htmxKeyword(startsIn: place == .triggerSource ? htmxPieces(value)[0].text : value)
  }
}

private func marksInAString(_ examples: Wording) -> Wording {
  ": htmx counts each \"<\" and each \"/>\" in its strings among the marks that it puts around a selector, and splits it, or the list that it stands in, at another comma: write them as CSS's escapes, as in \(examples)"
}

let marksInAnHxSelector = marksInAString(
  ##".css(#"[title='a \00003c\000020b']"#) for the title "a < b" and .css(#"[title='a\00002f>b']"#) for the title "a/>b""##
)

/// Each example is the literal alone, and holds no space, at which hx-swap is split.
private let marksInASwapsSelector = marksInAString(
  ##"#"[title='a\00003cb']"# for the title "a<b" and #"[title='a\00002f>b']"# for the title "a/>b""##
)

/// A space alone of the whitespace htmx trims is seen as itself inside the class name the words quote, `class "a "`; a
/// tab or a no-break space there would be invisible or taken for a space, so of another whitespace the words name its
/// escape alone. `example`: how the literal of CSS is written in the place.
private func endSpace(_ lost: Unicode.Scalar, _ example: (Wording) -> Wording) -> Wording {
  let literal: Wording = "#\".a\(code: cssEscape(lost))\"#"
  if lost == " " {
    return
      " ends in an escaped space, which htmx takes off: write it as CSS's escape, as in \(example(literal)) for an element of the class \"a \""
  }
  return
    " ends in an escaped whitespace, which htmx takes off: write that whitespace as CSS's escape, as in \(example(literal))"
}

func endSpaceOfAnHxSelector(_ lost: Unicode.Scalar) -> Wording {
  endSpace(lost) { ".css(\($0))" }
}

/// Of a list, which need not end in the whitespace itself.
func endSpaceInAnHxSelectorsList(_ lost: [Unicode.Scalar]) -> Wording {
  let escapes = cssEscapes(of: lost)
  if escapes == [cssEscape(" ")] {
    return
      ##" lists a selector that ends in an escaped space, which htmx takes off: write it as CSS's escape, as in .css(#".a\000020"#) for an element of the class "a ""##
  }
  let write: Wording =
    escapes.count == 1 ? "write that whitespace as CSS's escape" : eachEscapeFix(escapes)
  return
    " lists a selector that ends in an escaped whitespace, which htmx takes off: \(write), as in .css(#\".a\(code: escapes.first ?? "")\"#)"
}

/// The example is the literal alone.
func endSpaceOfACSSSelector(_ lost: Unicode.Scalar) -> Wording {
  endSpace(lost) { $0 }
}
