import Testing
import TypedHTML

/// Each text that `Keyword.init?(rawValue:)` makes otherwise than it is wanted.
private func misreadKeywords<Keyword>(of _: Keyword.Type) -> [String]
where Keyword: CaseIterable & Equatable & RawRepresentable<String> {
  Keyword.allCases.flatMap { value in
    let upper = value.rawValue.uppercased()
    let others =
      [value.rawValue + "\u{301}"]
      + (upper.utf8.elementsEqual(value.rawValue.utf8) ? [] : [upper])
    let lost = Keyword(rawValue: value.rawValue) == value ? [] : [value.rawValue]
    return (lost + others.filter { Keyword(rawValue: $0) != nil }).map { "\(Keyword.self) \($0)" }
  }
}

/// Decision 68: the `init?(rawValue:)` of an enum of keywords written by hand knows each of its keywords by its bytes.
@Test func eachHandWrittenKeywordIsMadeOfItsTextAndOfNoOther() {
  let misread =
    misreadKeywords(of: HxSwapStyle.self) + misreadKeywords(of: HxQueue.self)
    + misreadKeywords(of: HxSyncStrategy.self) + misreadKeywords(of: StrokeLinecap.self)
    + misreadKeywords(of: StrokeLinejoin.self) + misreadKeywords(of: SVGAlignment.self)
    + misreadKeywords(of: SVGMeetOrSlice.self)
  #expect(misread == [])
}
