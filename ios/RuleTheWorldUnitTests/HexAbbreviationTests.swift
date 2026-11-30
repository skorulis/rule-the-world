import Foundation
import Testing
@testable import RuleTheWorld

struct HexAbbreviationTests {
    @Test func keepsSmallValuesUnabbreviated() {
        #expect(0.hexAbbreviated == "0")
        #expect(42.hexAbbreviated == "42")
        #expect(999.hexAbbreviated == "999")
    }

    @Test func abbreviatesThousands() {
        #expect(1000.hexAbbreviated == "1K")
        #expect(1500.hexAbbreviated == "1.5K")
        #expect(9_940.hexAbbreviated == "9.9K")
    }

    @Test func usesTwoSignificantDigitsAboveTen() {
        #expect(10_400.hexAbbreviated == "10K")
        #expect(99_500.hexAbbreviated == "99K")
        #expect(14_900.hexAbbreviated == "15K")
    }

    @Test func keepsThreeDigitsAboveHundred() {
        #expect(100_000.hexAbbreviated == "100K")
        #expect(200_000.hexAbbreviated == "200K")
        #expect(999_000.hexAbbreviated == "999K")
    }

    @Test func abbreviatesMillionsAndBeyond() {
        #expect(1_000_000.hexAbbreviated == "1M")
        #expect(1_500_000.hexAbbreviated == "1.5M")
        #expect(1_234_567.hexAbbreviated == "1.2M")
        #expect(2_000_000_000.hexAbbreviated == "2B")
        #expect(3_000_000_000_000.hexAbbreviated == "3T")
    }

    @Test func rollsUpWhenRoundingCrossesSuffixBoundary() {
        #expect(999_500.hexAbbreviated == "1M")
        #expect(999_949.hexAbbreviated == "1M")
    }
}
