import Foundation
import Testing

/// Four files give the version of the app. A release raises it in all of them (CONTRIBUTING.md, Releases).
@Suite struct ReleaseTests {
    @Test func everyFileGivesTheSameVersion() throws {
        let plist = try PropertyListSerialization.propertyList(
            from: Data(RecoveryGuideFileTests.source("Resources/Info.plist").utf8), format: nil) as? [String: Any]
        let version = try #require(plist?["CFBundleShortVersionString"] as? String)

        for (file, badge) in [("README.md", #/\[!\[Version ([\d.]+)\]\(\S+/version-([\d.]+)-/#),
                              ("README.pl.md", #/\[!\[Wersja ([\d.]+)\]\(\S+/wersja-([\d.]+)-/#)] {
            let found = try RecoveryGuideFileTests.source(file).firstMatch(of: badge)
            let numbers = try #require(found, "\(file) has no version badge")
            #expect(numbers.1 == version, "\(file): the text of the badge")
            #expect(numbers.2 == version, "\(file): the picture of the badge")
        }

        let found = try RecoveryGuideFileTests.source("CHANGELOG.md")
            .firstMatch(of: #/\n## ([\d.]+) - \d{4}-\d{2}-\d{2}\n/#)
        let newest = try #require(found, "CHANGELOG.md has no release with a date")
        #expect(newest.1 == version, "CHANGELOG.md: the newest release")
    }
}
