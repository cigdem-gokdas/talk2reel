import Foundation
import Testing
@testable import EditCore

private func talk() -> Edit {
    var i = ["Merhaba", "ben", "ben", "Ayşe.", "Bugün", "çamur", "yoğuracağız."].enumerated().map { word($0.offset + 1, $0.element, Double($0.offset) * 0.5, Double($0.offset) * 0.5 + 0.4) }
    i.append(Item(id: 8, kind: .quiet, text: "moves", start: 3.4, end: 6)); i.append(Item(id: 9, kind: .sound, text: "", start: 6, end: 6.5)); i.append(word(10, "Bitti.", 6.6, 7))
    var e = edit(i, length: 8); e.keeps = [Keep(from: 8, to: 8, why: "moves")]; return e
}

@Test func changesAreShortLines() throws {
    let e = try talk().changed(["cut 2 repeated", "cut 9,5-6 um", "fix 7 yoğuracağız!", "set captions=false captionFont=Avenir Next maxPause=0.2", "# a remark", "", #"add zooms {"from": 4, "to": 4, "scale": 1.3}"#, #"add shots {"from": 7, "to": 7, "file": "a b.jpg"}"#, #"replace zooms 1 {"from": 7, "to": 7}"#])
    #expect(e.cuts.map(\.from) == [2, 5, 9] && e.cuts[0].why == "repeated" && e.fixes["7"] == "yoğuracağız!")
    #expect(!e.settings.captions && e.settings.captionFont == "Avenir Next" && e.settings.maxPause == 0.2 && e.zooms == [Zoom(from: 7, to: 7)] && e.shots[0].file == "a b.jpg")
    let f = try e.changed(["uncut 5", "unkeep 8", "keep 8 the cup", "remove shots 1", "fix 7"])
    #expect(f.cuts.map(\.from) == [2, 6, 9] && f.keeps == [Keep(from: 8, to: 8, why: "the cup")] && f.shots.isEmpty && f.fixes.isEmpty)
    #expect(try talk().changed(["cut 1-7 x", "uncut 3-4"]).cuts.map { [$0.from, $0.to] } == [[1, 2], [5, 7]])
}

@Test func aWrongLineChangesNothing() {
    for bad in ["cut 2 um\ncut 99", "cut abc", "cut 9, 14", "cut 5-2", "dance 3", "set colour=red", "set zoom=big", "add shots {\"from\": 1, \"fil\": \"x\"}", "add shots", "remove zooms 1", "keep 3", "fix x y", "set zoom=9"] {
        #expect(throws: Mistakes.self, "\(bad)") { try talk().changed(bad.split(separator: "\n").map(String.init)) }
    }
}

@Test func whatWasDecidedCanBeSaidAgain() throws {
    var e = try talk().changed(["cut 2 repeated", "fix 7 yoğuracağız!", "set captions=false", #"add music {"file": "s.m4a", "start": 1.08}"#, #"add transitions {"before": 5, "kind": "whip"}"#])
    e.settings.width = 1920; e.settings.height = 1080
    let said = e.decisions()
    #expect(said.contains("cut 2 repeated") && said.contains("keep 8 moves") && said.contains { $0.hasPrefix("music 1 {\"file\": \"s.m4a\"") && $0.contains("\"start\": 1.08") }, "\(said)")
    #expect(said.last!.contains("width=1920") && said.last!.contains("captions=false") && !said.last!.contains("loudness"))
    var again = talk(); again.keeps = []
    again = try again.changed(said.map { l in l.hasPrefix("music 1") ? "add music" + l.dropFirst(7) : l.hasPrefix("transitions 1") ? "add transitions" + l.dropFirst(13) : l })
    #expect(again.cuts == e.cuts && again.keeps == e.keeps && again.fixes == e.fixes && again.music == e.music && again.transitions == e.transitions && again.settings == e.settings)
}

@Test func theTranscriptCountsSentences() throws {
    let e = try talk().changed(["cut 2 repeated"]), l = e.lines()
    #expect(l.map { [$0.from, $0.to] } == [[1, 4], [5, 7], [8, 8], [9, 10]])
    #expect(l[0].text == "Merhaba [x 2: ben] ben Ayşe." && l[2].text == "(silence 2.6s, the picture moves)" && l[3].text == "(9: sound 0.5s) Bitti.")
    // Every word is there, cut or not.
    for i in e.items where i.kind == .word { #expect(l.contains { $0.text.contains(i.text) }) }
    #expect(e.reading() == ["Merhaba ben Ayşe.", "Bugün çamur yoğuracağız.", "Bitti."])
    #expect(e.reading([Span(6.4, 7.5), Span(-0.1, 0.45)]) == ["Bitti.", "Merhaba"])
}
