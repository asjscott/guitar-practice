import Testing
import TheoryCore

@Suite("Circle of fourths")
struct CircleOfFourthsTests {
    private func names(_ keys: [Key]) -> String {
        keys.map(\.shortName).joined(separator: " ")
    }

    @Test func fromEMajor() {
        #expect(names(Key.major(.e).circleOfFourths) == "E A D G C F B♭ E♭ A♭ D♭ F♯ B")
    }

    @Test func fromCSharpMinor() {
        #expect(names(Key.minor(.cSharp).circleOfFourths) == "C♯m F♯m Bm Em Am Dm Gm Cm Fm B♭m D♯m G♯m")
    }

    @Test func fromCMajorIsTheGlossaryOrder() {
        #expect(names(Key.major(.c).circleOfFourths) == "C F B♭ E♭ A♭ D♭ F♯ B E A D G")
    }

    @Test func fromAMinor() {
        #expect(names(Key.minor(.a).circleOfFourths) == "Am Dm Gm Cm Fm B♭m D♯m G♯m C♯m F♯m Bm Em")
    }

    /// From every one of the 24 app keys: the same circle, rotated to start there.
    @Test(arguments: Key.appMajorKeys + Key.appMinorKeys)
    func everyAppKeyStartsTheSameCircleAtItself(key: Key) {
        let circle = key.circleOfFourths
        let reference = key.mode == .major
            ? "C F B♭ E♭ A♭ D♭ F♯ B E A D G" : "Am Dm Gm Cm Fm B♭m D♯m G♯m C♯m F♯m Bm Em"
        let order = reference.split(separator: " ").map(String.init)
        let start = order.firstIndex(of: key.shortName)!
        #expect(circle.map(\.shortName) == Array(order[start...] + order[..<start]))
        #expect(circle.first == key)
        #expect(Set(circle).count == 12)
        #expect(circle.allSatisfy { $0.mode == key.mode })
        #expect(Set(circle) == Set(Key.appKeys(key.mode)))
    }
}
