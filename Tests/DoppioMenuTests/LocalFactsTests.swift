import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

@Suite struct GraceTests {
    typealias F = Fixture
    let start = Fixture.date(14, 15, 0)

    func view(_ link: HelperLink, after seconds: TimeInterval) -> LinkView {
        LinkView(link: link, graceUntil: LocalFacts(startedAt: start).linkGraceUntil, now: start.addingTimeInterval(seconds))
    }

    @Test func notRunningLooksLikeConnectingForTenSeconds() {
        #expect(view(.unavailable(.notRunning), after: 3) == .connecting)
        #expect(view(.unavailable(.notResponding), after: 9) == .connecting)
        #expect(view(.unavailable(.notRunning), after: 10) == .problem(.notRunning))
        #expect(view(.unavailable(.notResponding), after: 11) == .problem(.notResponding))
        #expect(view(.connecting, after: 3) == .connecting)
        #expect(view(.connecting, after: 10) == .problem(.notResponding))
    }

    @Test func anotherVersionShowsAtOnce() {
        #expect(view(.unavailable(.otherVersion), after: 1) == .problem(.otherVersion))
        #expect(view(.unavailable(.unreadable), after: 1) == .problem(.unreadable))
    }

    @Test func readyShowsTheRealState() {
        #expect(view(.ready, after: 3) == .ready)
        let c = F.pl.content(F.normal(), link: view(.ready, after: 3))
        #expect(c.header.title == "Tryb normalny")
        #expect(c.icon == IconState(mode: .normal, badge: .none, connecting: false))
    }

    @Test func losingTheLinkStartsANewGracePeriod() {
        var facts = LocalFacts(startedAt: start)
        let lost = start.addingTimeInterval(60)
        facts.linkChanged(wasReady: true, isReady: false, noSleep: false, now: lost)
        #expect(facts.linkGraceUntil == lost.addingTimeInterval(10))
        let link = HelperLink.unavailable(.notRunning)
        #expect(LinkView(link: link, graceUntil: facts.linkGraceUntil, now: lost.addingTimeInterval(5)) == .connecting)
        #expect(LinkView(link: link, graceUntil: facts.linkGraceUntil, now: lost.addingTimeInterval(10)) == .problem(.notRunning))
        // A problem that follows a problem does not extend it.
        facts.linkChanged(wasReady: false, isReady: false, noSleep: false, now: lost.addingTimeInterval(20))
        #expect(facts.linkGraceUntil == lost.addingTimeInterval(10))
    }
}

@Suite struct NoticeTimeTests {
    typealias F = Fixture
    let notice = HelperState.Notice.guardTrip(.batteryLow(percent: 19, limitPercent: 20))

    @Test func arrival() {
        var facts = LocalFacts(startedAt: F.date(14, 12, 0))
        _ = facts.received(F.noSleep(), now: F.date(14, 12, 0))
        let changes = facts.received(F.normal(notice: notice), now: F.date(14, 14, 31))
        #expect(facts.noticeAt == F.date(14, 14, 31))
        #expect(changes.newNotice && changes.modeChanged)
    }

    @Test func sleepInNoSleepDatesTheNotice() {
        var facts = LocalFacts(startedAt: F.date(14, 12, 0))
        _ = facts.received(F.noSleep(), now: F.date(14, 12, 0))
        facts.willSleep(noSleep: true, now: F.date(14, 13, 10))
        _ = facts.received(F.normal(notice: notice), now: F.date(14, 14, 31))
        #expect(facts.noticeAt == F.date(14, 13, 10))
    }

    @Test func sleepInNormalModeDoesNot() {
        var facts = LocalFacts(startedAt: F.date(14, 12, 0))
        _ = facts.received(F.noSleep(), now: F.date(14, 12, 0))
        facts.willSleep(noSleep: false, now: F.date(14, 13, 10))
        _ = facts.received(F.normal(notice: notice), now: F.date(14, 14, 31))
        #expect(facts.noticeAt == F.date(14, 14, 31))
    }

    @Test func linkLossInNoSleepDatesTheNotice() {
        var facts = LocalFacts(startedAt: F.date(14, 12, 0))
        _ = facts.received(F.noSleep(), now: F.date(14, 12, 0))
        facts.linkChanged(wasReady: true, isReady: false, noSleep: true, now: F.date(14, 13, 45))
        _ = facts.received(F.normal(notice: notice), now: F.date(14, 14, 31))
        #expect(facts.noticeAt == F.date(14, 13, 45))
    }

    @Test func noticeInTheFirstStateHasNoTime() {
        var facts = LocalFacts(startedAt: F.date(14, 12, 0))
        let changes = facts.received(F.normal(notice: .systemRestarted), now: F.date(14, 12, 0))
        #expect(facts.noticeAt == nil)
        #expect(facts.noticeUnread)
        #expect(!changes.newNotice)
        let c = F.pl.content(F.normal(notice: .systemRestarted), noticeAt: facts.noticeAt)
        #expect(c.header.rows.first?.title == "Zakończono: restart systemu")
    }

    @Test func dotOnNewNoticeOffWhenTheMenuOpens() {
        var facts = LocalFacts(startedAt: F.date(14, 12, 0))
        _ = facts.received(F.normal(), now: F.date(14, 12, 0))
        #expect(!facts.noticeUnread)
        _ = facts.received(F.normal(notice: notice), now: F.date(14, 12, 5))
        #expect(facts.noticeUnread)
        facts.menuOpened()
        #expect(!facts.noticeUnread)
        // The same notice again keeps it off; another notice lights it again, a change of parameters too.
        _ = facts.received(F.normal(notice: notice), now: F.date(14, 12, 6))
        #expect(!facts.noticeUnread)
        let changes = facts.received(F.normal(notice: .appGone), now: F.date(14, 12, 7))
        #expect(facts.noticeUnread && changes.newNotice)
        facts.menuOpened()
        _ = facts.received(F.normal(notice: .guardTrip(.batteryLow(percent: 18, limitPercent: 20))), now: F.date(14, 12, 7, 30))
        #expect(facts.noticeUnread)
        facts.menuOpened()
        _ = facts.received(F.normal(), now: F.date(14, 12, 8))
        #expect(!facts.noticeUnread && facts.noticeAt == nil)
    }
}

@Suite struct LimitEndTests {
    typealias F = Fixture
    let deadline = Fixture.date(14, 18, 50)

    @Test func expiryLeavesAQuietRow() {
        var facts = LocalFacts(startedAt: F.date(14, 15, 0))
        _ = facts.received(F.noSleep(until: deadline), now: F.date(14, 15, 0))
        let changes = facts.received(F.normal(), now: F.date(14, 18, 50, 1))
        #expect(changes.modeChanged && !changes.newNotice)
        #expect(facts.limitEndedAt == deadline)
        #expect(!facts.noticeUnread)
        let c = F.pl.content(F.normal(), limitEndedAt: facts.limitEndedAt, now: F.date(14, 18, 51))
        #expect(c.header.rows.first?.title == "Limit minął o 18:50")
        #expect(c.icon.badge == .none)
    }

    @Test func expiryAlsoAfterALostLink() {
        var facts = LocalFacts(startedAt: F.date(14, 15, 0))
        _ = facts.received(F.noSleep(until: deadline), now: F.date(14, 15, 0))
        facts.linkChanged(wasReady: true, isReady: false, noSleep: true, now: F.date(14, 17, 0))
        _ = facts.received(F.normal(), now: F.date(14, 19, 30))
        #expect(facts.limitEndedAt == deadline)
    }

    @Test func aNoticeInsteadOfTheRow() {
        var facts = LocalFacts(startedAt: F.date(14, 15, 0))
        _ = facts.received(F.noSleep(until: deadline), now: F.date(14, 15, 0))
        _ = facts.received(F.normal(notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20))), now: F.date(14, 18, 50, 1))
        #expect(facts.limitEndedAt == nil)
    }

    @Test func turningTheModeOffBeforeTheEndIsNoExpiry() {
        var facts = LocalFacts(startedAt: F.date(14, 15, 0))
        _ = facts.received(F.noSleep(until: deadline), now: F.date(14, 15, 0))
        _ = facts.received(F.normal(), now: F.date(14, 16, 0))
        #expect(facts.limitEndedAt == nil)
    }

    @Test func goneAfterTwelveHoursOrTheNextStart() {
        var facts = LocalFacts(startedAt: F.date(14, 15, 0))
        _ = facts.received(F.noSleep(until: deadline), now: F.date(14, 15, 0))
        _ = facts.received(F.normal(), now: F.date(14, 18, 50, 1))
        let late = F.pl.content(F.normal(), limitEndedAt: facts.limitEndedAt, now: deadline.addingTimeInterval(12 * 3600 + 1))
        #expect(!late.header.rows.contains { $0.title.hasPrefix("Limit minął") })
        _ = facts.received(F.noSleep(), now: F.date(14, 19, 0))
        #expect(facts.limitEndedAt == nil)
    }
}
