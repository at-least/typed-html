import Testing
import TypedHTML

// Decision 27: how querySelectorAllExt of htmx 2.0.11 takes a selector and a list of them apart.

private let place: StaticString = "Pages/Jobs.swift"

private func refusals(_ hx: Hx) -> [String] {
  Div(hx: hx, children: []).check().map(\.withValue)
}

private func refusals(from selector: HxSelector) -> [String] {
  refusals(Hx(trigger: [HxTrigger(.click, from: .element(selector), fileID: place, line: 42)]))
}

/// The start tag as htmx reads its attributes.
private func written(_ hx: Hx) -> String {
  Div(hx: hx, children: []).render().html
    .replacing("&lt;", with: "<").replacing("&gt;", with: ">")
}

/// htmx splits a value at each comma but one between "<" and "/>", which it takes off, so a selector that holds a comma,
/// wherever it stands, is written between them, after a keyword too.
@Test(arguments: [
  ":is(header, body, main)", "[title='a,body,b']", "[title='a, b']", "form,fieldset", #"a\,b"#,
  "form, closest fieldset", "a,\u{FF9E}b",
])
func aSelectorThatHoldsACommaIsWrittenBetweenHtmxsMarks(css: String) {
  let selector = HxSelector.css("\(css)")
  let hx = Hx(
    target: .closest("\(css)"), indicator: [.find("\(css)"), .css("p")],
    disabledElt: [.next("\(css)"), .previous("\(css)")], include: [selector, .inherit],
    swapOOB: .bySelector(.innerHTML, "\(css)"))
  #expect(refusals(hx) == [])
  #expect(
    written(hx)
      == "<div hx-target=\"closest <\(css)/>\" hx-indicator=\"find <\(css)/>, p\" hx-disabled-elt=\"next <\(css)/>, previous <\(css)/>\" hx-include=\"<\(css)/>, inherit\" hx-swap-oob=\"innerHTML:<\(css)/>\"></div>"
  )
}

@Test func aSyncsAndAScrollsSelectorThatHoldsACommaIsWrittenBetweenHtmxsMarks() {
  let hx = Hx(
    swap: HxSwap(
      .innerHTML, scroll: .topOf("[title='a,b']"), show: .bottomOf(":is(header,main)")),
    sync: HxSync(.closest("form,fieldset"), strategy: .abort))
  #expect(refusals(hx) == [])
  #expect(
    written(hx)
      == "<div hx-swap=\"innerHTML scroll:<[title='a,b']/>:top show:<:is(header,main)/>:bottom\" hx-sync=\"closest <form,fieldset/>:abort\"></div>"
  )
}

/// `select:` and a trigger's `target:` are CSS to htmx, which reads no mark there, and an id's comma is an escape.
@Test func aSelectorThatHtmxDoesNotSplitIsWrittenAsItIs() {
  let hx = Hx(
    target: .id("a,b"), trigger: [HxTrigger(.click, target: "th,td")], select: "h1,p",
    include: [.css("form .field"), .closest("tr")])
  #expect(refusals(hx) == [])
  #expect(
    written(hx)
      == ##"<div hx-target="#a\00002cb" hx-trigger="click target:(th,td)" hx-select="h1,p" hx-include="form .field, closest tr"></div>"##
  )
}

private let theCSSAlone =
  ": give the CSS alone, as in \"form,fieldset\": the \"<\" before a selector and the \"/>\" after it are htmx's marks, which are written for you where the selector needs them"

/// Two marks around a selector would be one of them read as CSS.
@Test(arguments: ["<form,fieldset/>", " <form/>", "form,<fieldset/>", "<[title='a']/>"])
func aSelectorGivenWithHtmxsMarksIsRefused(css: String) {
  let want = "Pages/Jobs.swift:42: div: CSSSelector \"\(css)\"\(theCSSAlone)"
  for hx in [
    Hx(target: .css("\(css)"), fileID: place, line: 42),
    Hx(include: [.closest("\(css)"), .css("p")], fileID: place, line: 42),
    Hx(sync: HxSync(.find("\(css)")), fileID: place, line: 42),
    Hx(select: "\(css)", fileID: place, line: 42),
    Hx(swapOOB: .bySelector(.innerHTML, "\(css)"), fileID: place, line: 42),
    Hx(trigger: [HxTrigger(.click, target: "\(css)", fileID: place, line: 42)]),
  ] {
    #expect(refusals(hx) == [want])
  }
  #expect(refusals(from: .closest("\(css)")) == [want])
}

private let marksInAString =
  ": htmx counts each \"<\" and each \"/>\" in its strings among the marks that it puts around a selector, and splits it, or the list that it stands in, at another comma: write them as CSS's escapes, as in "
private let marksInAnHxSelector =
  marksInAString
  + ##".css(#"[title='a \00003c\000020b']"#) for the title "a < b" and .css(#"[title='a\00002f>b']"#) for the title "a/>b""##
private let marksInASwapsSelector =
  marksInAString
  + ##"#"[title='a\00003cb']"# for the title "a<b" and #"[title='a\00002f>b']"# for the title "a/>b""##

/// htmx counts the "<" and the "/>" of the whole list, those of a string too, and reads the items after an odd one as
/// one selector with it. After the last item none is lost.
@Test(arguments: [
  (HxSelector.css("[title='a<b']"), "css", "[title='a<b']"),
  (.css("[title='a/>b']"), "css", "[title='a/>b']"),
  (.closest("[title='a<b,c']"), "closest", "[title='a<b,c']"),
])
func aMarkInAStringThatJoinsTheNextItemIsRefused(
  selector: HxSelector, name: String, text: String
) {
  let want =
    "Pages/Jobs.swift:42: div: HxSelector.\(name)(\(text.debugDescription))\(marksInAnHxSelector)"
  let list = [selector, .closest("#w")]
  for hx in [
    Hx(include: list, fileID: place, line: 42), Hx(indicator: list, fileID: place, line: 42),
    Hx(disabledElt: list, fileID: place, line: 42),
  ] {
    #expect(refusals(hx) == [want])
  }
  #expect(refusals(Hx(target: selector, include: [.closest("#w"), selector])) == [])
}

/// The "/>" of a string ends the mark before the selector, and the comma after it splits the selector itself.
@Test func aMarkInAStringThatEndsHtmxsBeforeACommaIsRefusedWhereverItStands() {
  let css = "[title='a/>b,c']"
  let argument = "(\(css.debugDescription))"
  for (hx, want) in [
    (
      Hx(target: .css("\(css)"), fileID: place, line: 42),
      "HxSelector.css\(argument)\(marksInAnHxSelector)"
    ),
    (
      Hx(include: [.find("\(css)")], fileID: place, line: 42),
      "HxSelector.find\(argument)\(marksInAnHxSelector)"
    ),
    (
      Hx(sync: HxSync(.next("\(css)")), fileID: place, line: 42),
      "HxSelector.next\(argument)\(marksInAnHxSelector)"
    ),
    (
      Hx(swapOOB: .bySelector(.innerHTML, "\(css)"), fileID: place, line: 42),
      "Hx swapOOB: .bySelector's selector \(css.debugDescription)\(marksInASwapsSelector)"
    ),
    (
      Hx(swap: HxSwap(.innerHTML, show: .topOf("\(css)"), fileID: place, line: 42)),
      "HxSwap show: selector \(css.debugDescription)\(marksInASwapsSelector)"
    ),
  ] {
    #expect(refusals(hx) == ["Pages/Jobs.swift:42: div: \(want)"])
  }
  #expect(refusals(Hx(target: .css("[title='a,b/>c']"))) == [])
  #expect(refusals(Hx(target: .css("[title='<a/>,b']"))) == [])
}

/// htmx looks for the word in the whole attribute, whatever its marks and its keywords.
@Test func inheritBetweenTwoCommasOfAListsSelectorIsRefused() {
  let css = "[title='a, inherit ,b']"
  for (hx, name, label) in [
    (Hx(include: [.css("\(css)")], fileID: place, line: 42), "css", "include"),
    (Hx(indicator: [.closest("\(css)")], fileID: place, line: 42), "closest", "indicator"),
    (
      Hx(disabledElt: [.css("p"), .find("\(css)")], fileID: place, line: 42), "find", "disabledElt"
    ),
  ] {
    #expect(
      refusals(hx) == [
        ##"Pages/Jobs.swift:42: div: HxSelector.\##(name)(\##(css.debugDescription)) holds the word inherit between two commas, for which htmx adds what an ancestor's \##(label) names: give .inherit as an item of the list where that is meant, or, in a string, write a comma beside the word as CSS's escape, as in .css(#"[title='a\00002cinherit,b']"#) for the title "a,inherit,b""##
      ])
  }
  #expect(refusals(Hx(target: .css("\(css)"), sync: HxSync(.css("\(css)")))) == [])
  for css in ["inherit,a", "a,inherit", "[title='a,inherit b,c']"] {
    #expect(refusals(Hx(include: [.closest("\(css)")])) == [])
  }
}

private let anEscapedComma =
  ##"where the comma stands in a string or a name, write it as CSS's escape, as in .css(#"[title='a\00002c\000020b']"#) for the title "a, b" and .css(#".a\00002c  b"#), with two spaces, for a b in an element of the class "a,""##

/// The parser of hx-trigger starts a string at the "/" of a mark, so in `from:` htmx splits at each comma, and a piece
/// that is one of these, or begins with a keyword and its space, is no CSS to it.
@Test(arguments: [
  "[title='a,body,b']", "a, document ,b", "a,window", "a,root", "a,host", "a,next", "a,previous",
  "a,nextElementSibling", "a,\u{FEFF}previousElementSibling", "a,closest b", "a,find b",
  "a,next b", "a,previous b", "[title='a, b']", "[title=\"a ,b\"]", #"[title="a\", b"]"#,
  "[title='a,<b/>,c']", #".a\, b"#, ".a\\,\tb", #".a\,"#, #"a,b\,"#,
])
func aCommaOfATriggersSourceThatChangesItIsRefused(css: String) {
  #expect(
    refusals(from: .css("\(css)")) == [
      "Pages/Jobs.swift:42: div: HxSelector.css(\(css.debugDescription)) in from: is split by htmx at its commas, one in brackets or in a string too, and a piece of it is then read as another: give each selector an HxTrigger of its own, or, \(anEscapedComma)"
    ])
}

@Test(arguments: [
  (HxSelector.closest("form,fieldset"), "closest", "form,fieldset"),
  (.find("a, b"), "find", "a, b"),
  (.next("[title='a,b']"), "next", "[title='a,b']"), (.previous("a,b"), "previous", "a,b"),
])
func aCommaOfATriggersSourceAfterAKeywordIsRefused(
  selector: HxSelector, name: String, css: String
) {
  #expect(
    refusals(from: selector) == [
      "Pages/Jobs.swift:42: div: HxSelector.\(name)(\(css.debugDescription)) in from: is split by htmx at its commas, one in brackets or in a string too, and what follows one is read without \(name): name the elements by a class, or, \(anEscapedComma)"
    ])
}

/// htmx trims the selector after its word too, and of `.a\\ ` asks for `.a\\`, which is no CSS.
@Test(
  arguments: [
    (HxSelector.css(#".a\ "#), "css"), (.closest(#".a\ "#), "closest"), (.find(#".a\ "#), "find"),
    (.next(#".a\ "#), "next"), (.previous(#".a\ "#), "previous"),
  ])
func anEscapedSpaceAtTheEndOfATriggersSourceIsRefused(selector: HxSelector, name: String) {
  #expect(
    refusals(from: selector) == [
      ##"Pages/Jobs.swift:42: div: HxSelector.\##(name)(".a\\ ") in from: ends in an escaped space, which htmx takes off: write it as CSS's escape, as in .css(#".a\000020"#) for an element of the class "a ""##
    ])
  #expect(refusals(from: .closest(#".a\000020"#)) == [])
}

private func endSpace(_ example: String) -> String {
  " ends in an escaped space, which htmx takes off: write it as CSS's escape, as in \(example) for an element of the class \"a \""
}

/// normalizeSelector trims the selector of every attribute that querySelectorAllExt reads, and hx-trigger's parser that of
/// `target:`, which it gives to the browser's `matches`.
@Test(arguments: [
  HxSelector.css, HxSelector.closest, HxSelector.find, HxSelector.next, HxSelector.previous,
])
func anEscapedSpaceAtTheEndIsRefusedInEachAttributeThatHtmxTrims(
  make: @Sendable (CSSSelector) -> HxSelector
) throws {
  let item = make(#".a\ "#)
  let name = try #require("\(item)".prefix { $0 != "(" }.split(separator: ".").last)
  let want =
    ##"Pages/Jobs.swift:42: div: HxSelector.\##(name)(".a\\ ")"##
    + endSpace(##".css(#".a\000020"#)"##)
  let nothing = ":not(*)"
  for (hx, html) in [
    (Hx(target: item, fileID: place, line: 42), "hx-target=\"\(nothing)\""),
    (Hx(indicator: [item], fileID: place, line: 42), "hx-indicator=\"\(nothing)\""),
    (Hx(disabledElt: [.css("p"), item], fileID: place, line: 42), "hx-disabled-elt=\"p\""),
    (Hx(include: [item, .css("p")], fileID: place, line: 42), "hx-include=\"p\""),
    (Hx(sync: HxSync(item), fileID: place, line: 42), "hx-sync=\"unset\""),
    (Hx(sync: HxSync(item, strategy: .abort), fileID: place, line: 42), "hx-sync=\"unset\""),
  ] {
    #expect(refusals(hx) == [want])
    #expect(written(hx) == "<div \(html)></div>")
  }
}

@Test func anEscapedSpaceAtTheEndOfACSSSelectorIsRefusedWhereHtmxTrimsIt() {
  let end = endSpace(##"#".a\000020"#"##)
  for (hx, want) in [
    (
      Hx(swapOOB: .bySelector(.innerHTML, #".a\ "#), fileID: place, line: 42),
      ##"Hx swapOOB: .bySelector's selector ".a\\ ""## + end
    ),
    (
      Hx(trigger: [HxTrigger(.click, target: #".a\ "#, fileID: place, line: 42)]),
      ##"HxTrigger selector ".a\ ""## + end
    ),
    (
      Hx(trigger: [HxTrigger(.click, target: #"p,.a\ "#, fileID: place, line: 42)]),
      ##"HxTrigger selector "p,.a\ ""## + end
    ),
    // Split at the space before, so refused for each.
    (
      Hx(swap: HxSwap(.innerHTML, scroll: .topOf(#".a\ "#), fileID: place, line: 42)),
      ##"HxSwap scroll: selector ".a\ ": htmx splits hx-swap at each space: give a selector holding none, such as the element's id ("#results"), a class or "main>form""##
    ),
    (
      Hx(swap: HxSwap(.innerHTML, show: .bottomOf(#".a\ "#), fileID: place, line: 42)),
      ##"HxSwap show: selector ".a\ ": htmx splits hx-swap at each space: give a selector holding none, such as the element's id ("#results"), a class or "main>form""##
    ),
  ] {
    #expect(refusals(hx) == ["Pages/Jobs.swift:42: div: \(want)"])
  }
}

/// htmx gives `select:` to the browser as it is. A selector that holds a comma stands between its marks, which it takes off
/// after it has trimmed, and a trigger's `target:` is trimmed at its ends alone.
@Test func anEscapedSpaceThatHtmxKeepsIsTaken() {
  let css: CSSSelector = #"p,.a\ "#
  let hx = Hx(
    target: .css(css), swap: HxSwap(.innerHTML), trigger: [HxTrigger(.click, target: #".a\ ,p"#)],
    select: #".a\ "#, indicator: [.closest(css), .css("p")],
    sync: HxSync(.find(css), strategy: .abort),
    swapOOB: .bySelector(.innerHTML, css))
  #expect(refusals(hx) == [])
  #expect(
    written(hx)
      == #"<div hx-target="<p,.a\ />" hx-swap="innerHTML" hx-trigger="click target:(.a\ ,p)" hx-select=".a\ " hx-indicator="closest <p,.a\ />, p" hx-sync="find <p,.a\ />:abort" hx-swap-oob="innerHTML:<p,.a\ />"></div>"#
  )
}

@Test func theEscapeOfASpaceAtTheEndIsTakenWhereverASelectorStands() {
  let css: CSSSelector = #".a\000020"#
  let hx = Hx(
    target: .css(css), swap: HxSwap(.innerHTML, scroll: .topOf(css), show: .bottomOf(css)),
    trigger: [HxTrigger(.click, from: .element(.closest(css)), target: css, consume: true)],
    select: css, indicator: [.closest(css), .css("p")], disabledElt: [.find(css), .next(css)],
    include: [.css(css), .previous(css)], sync: HxSync(.css(css), strategy: .abort),
    swapOOB: .bySelector(.innerHTML, css))
  #expect(refusals(hx) == [])
  #expect(
    written(hx)
      == #"<div hx-target=".a\000020" hx-swap="innerHTML scroll:.a\000020:top show:.a\000020:bottom" hx-trigger="click from:closest .a\000020 target:.a\000020 consume" hx-select=".a\000020" hx-indicator="closest .a\000020, p" hx-disabled-elt="find .a\000020, next .a\000020" hx-include=".a\000020, previous .a\000020" hx-sync=".a\000020:abort" hx-swap-oob="innerHTML:.a\000020"></div>"#
  )
}

/// htmx joins the pieces that begin with no word of its own by commas again.
@Test(arguments: [
  "th,td", "form, .field", "[title='a,b']", "[title='a,this b']", "[title='a,inherit b']",
  "[title='a,closest']", "[title='a,next-b']", "[title='a,inherit,b']", "[title='a<b, body, c']",
  #"[title='a\00002cbody']"#,
  #".a\,b"#, "a , b", #".a\,b , c"#, #".a\00002c  b"#,
])
func aCommaOfATriggersSourceThatChangesNothingIsTaken(css: String) {
  #expect(refusals(from: .css("\(css)")) == [])
  #expect(
    written(Hx(trigger: [HxTrigger(.click, from: .element(.css("\(css)")))]))
      == "<div hx-trigger=\"click from:\(css.contains(",") || css.contains(" ") ? "(\(css))" : css)\"></div>"
  )
}

/// "this" is htmx's word where it is the whole value, and in a list an element named so, which there is none of.
@Test func thisInAListIsRefusedWhereverAListStands() {
  let list: [HxSelector] = [.this, .find("button")]
  for (hx, label) in [
    (Hx(disabledElt: list, fileID: place, line: 42), "disabledElt"),
    (Hx(include: list, fileID: place, line: 42), "include"),
    (Hx(indicator: list, fileID: place, line: 42), "indicator"),
  ] {
    #expect(
      refusals(hx) == [
        "Pages/Jobs.swift:42: div: Hx \(label): htmx takes .this alone, not in a list: give it alone or name the element"
      ])
  }
}

/// Each comma of these is the list's own, and htmx loses the escaped space of one of its selectors alone.
@Test(arguments: [#"p,.a\ "#, #".a\ ,p"#, #"p, .a\ , b"#, #".a\ ,"#])
func anEscapedSpaceAtTheEndOfASelectorOfATriggersListIsRefusedInTheWordsOfTheSpace(css: String) {
  #expect(
    refusals(from: .css("\(css)")) == [
      "Pages/Jobs.swift:42: div: HxSelector.css(\(css.debugDescription)) in from: lists a selector that ends in an escaped space, which htmx takes off: write it as CSS's escape, as in .css(#\".a\\000020\"#) for an element of the class \"a \""
    ])
  #expect(refusals(from: .css("\(css.replacing(#"\ "#, with: #"\000020"#))")) == [])
}

/// Where a comma is misread too, the escape of the space would leave the selector refused.
@Test(arguments: [
  #"[title='a, b'],.c\ "#, #"form,closest b\ "#, #".a\, b,.c\ "#,
  // A line break after a "\" in a string stands for nothing, and is no escaped whitespace.
  "[title='a\\\n,b']", "[title='a\\\r,b']", "[title='a\\\r\n,b']", "[title='a\\\u{C},b']",
  ".a\\ ,[title='b\\\n,c']", #"[title='a\\ ,b']"#,
])
func anEscapedSpaceBesideACommaThatHtmxMisreadsIsRefusedInTheWordsOfTheComma(css: String) {
  #expect(
    refusals(from: .css("\(css)")) == [
      "Pages/Jobs.swift:42: div: HxSelector.css(\(css.debugDescription)) in from: is split by htmx at its commas, one in brackets or in a string too, and a piece of it is then read as another: give each selector an HxTrigger of its own, or, \(anEscapedComma)"
    ])
}

/// Such a line break that htmx does not misread is no fault beside an escaped space.
@Test(arguments: ["\n", "\r", "\r\n", "\u{C}"])
func aLineBreakInAStringThatHtmxKeepsLeavesTheWordsOfTheSpace(lineBreak: String) {
  let css = ".a\\ ,[title='b\\\(lineBreak)c']"
  #expect(
    refusals(from: .css("\(css)")) == [
      "Pages/Jobs.swift:42: div: HxSelector.css(\(css.debugDescription)) in from: lists a selector that ends in an escaped space, which htmx takes off: write it as CSS's escape, as in .css(#\".a\\000020\"#) for an element of the class \"a \""
    ])
}

/// Another whitespace than a space after the "\" is named by its own escape, which htmx takes.
@Test(arguments: [("\t", #"\000009"#), ("\u{A0}", #"\0000a0"#)])
func anotherEscapedWhitespaceAtTheEndIsNamedByItsEscape(whitespace: String, escape: String) {
  let css = ".a\\\(whitespace)"
  let end =
    " ends in an escaped whitespace, which htmx takes off: write that whitespace as CSS's escape, as in "
  let listed =
    " lists a selector that ends in an escaped whitespace, which htmx takes off: write that whitespace as CSS's escape, as in "
  let want = { (subject: String, rest: String) in ["Pages/Jobs.swift:42: div: \(subject)\(rest)"] }
  let literal = "#\".a\(escape)\"#"
  let argument = "(\(css.debugDescription))"

  #expect(
    refusals(Hx(target: .css("\(css)"), fileID: place, line: 42))
      == want("HxSelector.css\(argument)", "\(end).css(\(literal))"))
  #expect(
    refusals(Hx(include: [.closest("\(css)"), .css("p")], fileID: place, line: 42))
      == want("HxSelector.closest\(argument)", "\(end).css(\(literal))"))
  #expect(
    refusals(Hx(swapOOB: .bySelector(.innerHTML, "\(css)"), fileID: place, line: 42))
      == want("Hx swapOOB: .bySelector's selector \(css.debugDescription)", "\(end)\(literal)"))
  #expect(
    refusals(Hx(trigger: [HxTrigger(.click, target: "\(css)", fileID: place, line: 42)]))
      == want("HxTrigger selector \"\(css)\"", "\(end)\(literal)"))
  for (selector, name) in [
    (HxSelector.css("\(css)"), "css"), (.closest("\(css)"), "closest"), (.find("\(css)"), "find"),
    (.next("\(css)"), "next"), (.previous("\(css)"), "previous"),
  ] {
    #expect(
      refusals(from: selector)
        == want("HxSelector.\(name)\(argument)", " in from:\(end).css(\(literal))"))
  }
  for list in ["p,\(css)", "\(css),p", "\(css),"] {
    #expect(
      refusals(from: .css("\(list)"))
        == want("HxSelector.css(\(list.debugDescription))", " in from:\(listed).css(\(literal))"))
  }
  let several = "\(css),.b\\ "
  #expect(
    refusals(from: .css("\(several)"))
      == want(
        "HxSelector.css(\(several.debugDescription))",
        " in from: lists a selector that ends in an escaped whitespace, which htmx takes off: write each of those as CSS's escape, \(escape) and \\000020, as in .css(#\".a\(escape)\"#)"
      ))
  #expect(refusals(from: .css(".a\\000009,.b\\0000a0")) == [])
}
