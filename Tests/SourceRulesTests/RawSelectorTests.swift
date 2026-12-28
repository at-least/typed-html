import AttributeRules
import Testing
import TypedHTML

// Decision 58: a selector of from: or root: in HxTrigger.raw that querySelectorAllExt of htmx 2.0.11 reads as another.

private func page(_ trigger: StaticString) -> Div {
  let hx = Hx(trigger: [.raw(trigger, fileID: "Page.swift", line: 1), HxTrigger(.keyup)])
  return Div(hx: hx, children: [])
}

private func refusals(_ trigger: StaticString) -> [String] {
  page(trigger).check().map(\.withValue)
}

private func refusal(_ trigger: StaticString, _ rule: String) -> String {
  "Page.swift:1: div: HxTrigger.raw \(trigger.description.debugDescription): \(rule)"
}

/// The selector with each escape of CSS as the character it stands for.
private func unescaped(_ css: String) -> String {
  css.replacing(/\\(?:([0-9a-f]{1,6})\s?|(.))/) { escape in
    escape.1.flatMap { UInt32($0, radix: 16) }.flatMap(Unicode.Scalar.init)
      .map { String(Character($0)) } ?? String(escape.2 ?? "")
  }
}

private let literal = "which a Swift literal holds between #\" and \"#: "

private func split(_ word: String) -> String {
  "htmx splits the selector of \(word): at its commas, one of a string or a name too, "
}

private func text(_ word: String) -> String {
  split(word)
    + "but at none between a \"<\" and a \"/>\", and then reads another than this: write what is text there as CSS's escapes, "
}

private func without(_ keyword: String) -> String {
  split("from")
    + "and reads what follows one without \(keyword): write \(keyword) before each selector, each of which then finds an element of its own, and a comma that is text as CSS's escape, "
}

private let endOfASelector = "htmx takes the whitespace off the end of a selector, "

private let space =
  endOfASelector + "an escaped space too: write that space as CSS's escape, \\000020, "

private func whitespace(_ escape: String) -> String {
  endOfASelector + "an escaped one too: write that whitespace as CSS's escape, \(escape), "
}

private func several(_ escapes: String) -> String {
  endOfASelector + "an escaped one too: write each of those as CSS's escape, \(escapes), "
}

/// `written` is the whole trigger that the refusal has written in the given one's place, and `pieces` are the selectors that
/// the given one means, each as it is given there.
@Test(
  arguments: [
    (#"click from:(.a\,)"#, text("from"), #"click from:(.a\00002c)"#, [#".a\,"#]),
    (#"click from:(.a\, b)"#, text("from"), #"click from:(.a\00002c  b)"#, [#".a\, b"#]),
    (#"intersect root:(.a\,)"#, text("root"), #"intersect root:(.a\00002c)"#, [#".a\,"#]),
    (
      #"intersect root:(.a\, b) once"#, text("root"), #"intersect root:(.a\00002c  b) once"#,
      [#".a\, b"#]
    ),
    (
      "click from:([title='a, b'])", text("from"), #"click from:([title='a\00002c  b'])"#,
      ["[title='a, b']"]
    ),
    (
      "click from:([title='a,body,b'])", text("from"),
      #"click from:([title='a\00002cbody\00002cb'])"#, ["[title='a,body,b']"]
    ),
    (
      #"click from:(.a\,closest b)"#, text("from"), #"click from:(.a\00002cclosest b)"#,
      [#".a\,closest b"#]
    ),
    (
      "click from:(closest [title='a,b'])", text("from"),
      #"click from:(closest [title='a\00002cb'])"#, ["closest [title='a,b']"]
    ),
    (
      "click from:(p, next [title='a,b'])", text("from"),
      #"click from:(p, next [title='a\00002cb'])"#, ["p", "next [title='a,b']"]
    ),
    (
      #"click from:(global next .a\,b)"#, text("from"), #"click from:(global next .a\00002cb)"#,
      [#"global next .a\,b"#]
    ),
    (
      "click from:([title='a<b'],closest c)", text("from"),
      #"click from:([title='a\00003cb'],closest c)"#, ["[title='a<b']", "closest c"]
    ),
    (
      "click from:([title='a/>b'],closest c)", text("from"),
      #"click from:([title='a\00002f>b'],closest c)"#, ["[title='a/>b']", "closest c"]
    ),
    // A line break after a "\" is none of the string's text, and ends an escape before it.
    (
      "click from:([title='a, b\\\n c'])", text("from"), #"click from:([title='a\00002c  b c'])"#,
      ["[title='a, b c']"]
    ),
    (
      "click from:([title='a,\\\n b\\2c\\\nc, d'])", text("from"),
      #"click from:([title='a\00002c  b\2c c\00002c  d'])"#, [#"[title='a, b\2c c, d']"#]
    ),
    (#"click from:(.a\ )"#, space, #"click from:(.a\000020)"#, [#".a\ "#]),
    (#"intersect root:(.a\ )"#, space, #"intersect root:(.a\000020)"#, [#".a\ "#]),
    (#"click from:(.a\ ,b)"#, space, #"click from:(.a\000020,b)"#, [#".a\ "#, "b"]),
    (#"click target:(.a\ )"#, space, #"click target:(.a\000020)"#, [#".a\ "#]),
    (#"click target:{p,.a\ } once"#, space, #"click target:(p,.a\000020) once"#, ["p", #".a\ "#]),
    (#"click from:closest (.a\ )"#, space, #"click from:(closest .a\000020)"#, [#"closest .a\ "#]),
    (#"click from:next {.a\ } once"#, space, #"click from:(next .a\000020) once"#, [#"next .a\ "#]),
    (
      "click from:closest (form,fieldset)", without("closest"),
      "click from:(closest form,closest fieldset)", ["closest form", "closest fieldset"]
    ),
    (
      "click from:find (a, b) once", without("find"), "click from:(find a,find b) once",
      ["find a", "find b"]
    ),
    (
      "click from:next (a,closest b)", without("next"), "click from:(next a,closest b)",
      ["next a", "closest b"]
    ),
    (
      "click from:find (a, next , body)", without("find"), "click from:(find a,next,body)",
      ["find a", "next", "body"]
    ),
    (
      "click from:previous {a,[title='b,c']}", without("previous"),
      #"click from:(previous a,previous [title='b\00002cc'])"#,
      ["previous a", "previous [title='b,c']"]
    ),
    (
      #"click from:closest (.a\,b)"#, without("closest"), #"click from:(closest .a\00002cb)"#,
      [#"closest .a\,b"#]
    ),
    (
      #"click from:closest (.a\,)"#, without("closest"), #"click from:(closest .a\00002c)"#,
      [#"closest .a\,"#]
    ),
    (
      #"click from:closest (.a\ ,b)"#, without("closest"),
      #"click from:(closest .a\000020,closest b)"#, [#"closest .a\ "#, "closest b"]
    ),
    (
      #"click from:closest (a,.b\ )"#, without("closest"),
      #"click from:(closest a,closest .b\000020)"#, ["closest a", #"closest .b\ "#]
    ),
    ("click from:closest (a,)", without("closest"), "click from:(closest a)", ["closest a"]),
    // htmx reads the first selector after the word whatever it begins with.
    (
      #"click from:closest (next .a\ )"#, space, #"click from:(closest next .a\000020)"#,
      [#"closest next .a\ "#]
    ),
    (
      "click from:closest (body, form)", without("closest"),
      "click from:(closest body,closest form)", ["closest body", "closest form"]
    ),
    // A "\" before a CRLF is one line break to CSS.
    (
      "click from:([title='a, b\\\r\n c'])", text("from"), #"click from:([title='a\00002c  b c'])"#,
      ["[title='a, b c']"]
    ),
    // An escaped "\" ends an escape by its number.
    (
      "click from:([title='a, b\\2c\\\\\\\nc'])", text("from"),
      #"click from:([title='a\00002c  b\2c\\c'])"#, [#"[title='a, b\2c\\c']"#]
    ),
    // htmx takes off a "global " at the very start alone, and reads this one's second as CSS.
    (
      #"click from:(global  global .a\ )"#, space, #"click from:(global  global .a\000020)"#,
      [#"global  global .a\ "#]
    ),
    // htmx takes "global " off again while the rest starts with it.
    (
      #"click from:(global global next .a\,b)"#, text("from"),
      #"click from:(global global next .a\00002cb)"#, [#"global global next .a\,b"#]
    ),
    ("click from:(.a\\\t)", whitespace(#"\000009"#), #"click from:(.a\000009)"#, [".a\\\t"]),
    (
      "click target:(.a\\\u{A0})", whitespace(#"\0000a0"#), #"click target:(.a\0000a0)"#,
      [".a\\\u{A0}"]
    ),
    (
      "click from:(.a\\\t,.b\\ ,.c\\\t)", several(#"\000009 and \000020"#),
      #"click from:(.a\000009,.b\000020,.c\000009)"#, [".a\\\t", #".b\ "#, ".c\\\t"]
    ),
    (
      "click from:([title='a\\\n,b'])", text("from"), #"click from:([title='a\00002cb'])"#,
      ["[title='a,b']"]
    ),
    (
      "click from:(.a\\ ,[title='b\\\n,c'])", text("from"),
      #"click from:(.a\000020,[title='b\00002cc'])"#, [#".a\ "#, "[title='b,c']"]
    ),
    (
      "click from:([title='a\\\r,b'])", text("from"), #"click from:([title='a\00002cb'])"#,
      ["[title='a,b']"]
    ),
    (
      "click from:(.a\\ ,[title='b\\\r,c'])", text("from"),
      #"click from:(.a\000020,[title='b\00002cc'])"#, [#".a\ "#, "[title='b,c']"]
    ),
    (
      "click from:([title='a\\\r\n,b'])", text("from"), #"click from:([title='a\00002cb'])"#,
      ["[title='a,b']"]
    ),
    (
      "click from:(.a\\ ,[title='b\\\r\n,c'])", text("from"),
      #"click from:(.a\000020,[title='b\00002cc'])"#, [#".a\ "#, "[title='b,c']"]
    ),
    (
      "click from:([title='a\\\u{C},b'])", text("from"), #"click from:([title='a\00002cb'])"#,
      ["[title='a,b']"]
    ),
    (
      "click from:(.a\\ ,[title='b\\\u{C},c'])", text("from"),
      #"click from:(.a\000020,[title='b\00002cc'])"#, [#".a\ "#, "[title='b,c']"]
    ),
    // An escaped "\" escapes nothing after it: the space is the string's own, and the comma is what is misread.
    (
      #"click from:([title='a\\ ,b'])"#, text("from"), #"click from:([title='a\\ \00002cb'])"#,
      [#"[title='a\\ ,b']"#]
    ),
  ] as [(StaticString, String, StaticString, [String])])
func aRawSelectorThatHtmxReadsAsAnotherIsRefusedWithTheTriggerToWrite(
  given: StaticString, rule: String, written: StaticString, pieces: [String]
) throws {
  let selector = try #require(written.description.firstMatch(of: /(?:from|root|target):\((.*)\)/))
  #expect(refusals(given) == [refusal(given, rule + literal + selector.0)])
  #expect(page(given).render().html == #"<div hx-trigger="keyup"></div>"#)
  #expect(refusals(written) == [])
  #expect(htmxPieces(String(selector.1)).map { unescaped($0.text) } == pieces.map(unescaped))
}

/// htmx's marks around a selector may hold commas of its list, so no text is written there.
@Test(
  arguments: [
    (
      "click from:closest (<a,b/>,<c/>)",
      split("from")
        + "and reads what follows one without closest: write closest before each selector, each of which then finds an element of its own, leave out htmx's marks, the \"<\" before a selector and the \"/>\" after it, and write a comma that is text as CSS's escape, \\00002c"
    ),
    (
      "click from:(<[title='a<b'],c/>,<d/>)",
      text("from")
        + "\\00002c for a comma, \\00003c for a \"<\" and \\00002f for a \"/\", and leave out htmx's marks, the \"<\" before a selector and the \"/>\" after it"
    ),
    (
      "click from:closest (,)",
      "from:closest has no selector: write one after it, such as from:closest form"
    ),
    (
      "click from:next ( , )",
      "from:next has no selector: write one after it, or the sibling as from:nextElementSibling"
    ),
    (
      #"click from:(<closest .a\ />, <c/>)"#,
      endOfASelector + "an escaped space too: write that space as CSS's escape, \\000020"
    ),
    (
      #"click from:(<find .a\ />, <c/>)"#,
      endOfASelector + "an escaped space too: write that space as CSS's escape, \\000020"
    ),
    (
      #"click from:(<next .a\ />, <c/>)"#,
      endOfASelector + "an escaped space too: write that space as CSS's escape, \\000020"
    ),
    (
      #"click from:(<previous .a\ />, <c/>)"#,
      endOfASelector + "an escaped space too: write that space as CSS's escape, \\000020"
    ),
    (
      #"click from:(global global <closest .a\ />, <c/>)"#,
      endOfASelector + "an escaped space too: write that space as CSS's escape, \\000020"
    ),
    (
      "click from:(<.a/>,<.b/>,.c\\\t)",
      endOfASelector + "an escaped one too: write that whitespace as CSS's escape, \\000009"
    ),
    (
      "click from:(<.a/>,<.b/>,.c\\\t,.d\\ )",
      endOfASelector
        + "an escaped one too: write each of those as CSS's escape, \\000009 and \\000020"
    ),
    (
      "click from:(<.a/>,<.b/>,[title='a\\\n,b'])",
      text("from")
        + "\\00002c for a comma, \\00003c for a \"<\" and \\00002f for a \"/\", and leave out htmx's marks, the \"<\" before a selector and the \"/>\" after it"
    ),
    (
      "click from:(<.a/>,<.b/>,[title='a\\\r,b'])",
      text("from")
        + "\\00002c for a comma, \\00003c for a \"<\" and \\00002f for a \"/\", and leave out htmx's marks, the \"<\" before a selector and the \"/>\" after it"
    ),
    (
      "click from:(<.a/>,<.b/>,[title='a\\\r\n,b'])",
      text("from")
        + "\\00002c for a comma, \\00003c for a \"<\" and \\00002f for a \"/\", and leave out htmx's marks, the \"<\" before a selector and the \"/>\" after it"
    ),
    (
      "click from:(<.a/>,<.b/>,[title='a\\\u{C},b'])",
      text("from")
        + "\\00002c for a comma, \\00003c for a \"<\" and \\00002f for a \"/\", and leave out htmx's marks, the \"<\" before a selector and the \"/>\" after it"
    ),
  ] as [(StaticString, String)])
func aRawSelectorWithNoTextToWriteInItsPlaceIsRefusedSayingWhatToDo(
  given: StaticString, rule: String
) {
  #expect(refusals(given) == [refusal(given, rule)])
}

/// What the words of an escaped whitespace are chosen and named by. Not one after an escaped "\", which escapes nothing,
/// nor a line break after a "\" in a string, which stands for nothing there.
@Test(
  arguments: [
    (#".a\ "#, [" "]), (".a\\\t", ["\t"]), (#".a\\\ "#, [" "]), (#"[title='a\\ "#, []),
    ("[title='a\\\\\t", []), ("[title='a\\\n,b']", []), ("[title='a\\\r,b']", []),
    ("[title='a\\\r\n,b']", []), ("[title='a\\\u{C},b']", []), (".a\\ ,[title='b\\\n,c']", [" "]),
  ] as [(String, [Unicode.Scalar])])
func onlyAWhitespaceThatCSSReadsAsEscapedIsCountedAsLost(selector: String, lost: [Unicode.Scalar]) {
  #expect(htmxPieces(selector).flatMap(\.lost) == lost)
}
