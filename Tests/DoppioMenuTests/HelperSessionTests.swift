import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

/// What AppModel only carries out: the link, the grace period's end, what VoiceOver hears and when, which
/// states count, and what a finished command leaves behind.
@Suite struct HelperSessionTests {
    typealias F = Fixture
    typealias Effects = HelperSession.Effects
    let start = Fixture.date(14, 15, 0)

    func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    /// Ready, with a first state.
    func ready(_ state: HelperState = Fixture.normal()) -> HelperSession {
        var session = HelperSession(startedAt: start, text: F.pl)
        _ = session.setLink(.ready, now: start)
        _ = session.receive(state, now: start)
        return session
    }

    func content(_ session: HelperSession, at now: Date, awaitingReply: Bool = false) -> MenuContent {
        MenuContent.make(session.menuInput(now: now, isDemo: false, busySince: nil,
                                           awaitingReply: awaitingReply))
    }

    // MARK: Grace period

    @Test func graceEndsTenSecondsAfterTheStartAndAfterEachLoss() {
        var session = HelperSession(startedAt: start, text: F.pl)
        #expect(session.graceEnd(after: start) == at(10))
        #expect(session.graceEnd(after: at(10)) == nil)
        _ = session.setLink(.ready, now: at(1))
        _ = session.receive(F.normal(), now: at(1))
        #expect(session.graceEnd(after: at(60)) == nil)
        let lost = session.setLink(.unavailable(.notRunning), now: at(60))
        #expect(lost == Effects(refresh: true))
        #expect(session.graceEnd(after: at(60)) == at(70))
        // The client repeats the same problem while it reconnects: nothing changes, the grace period stays.
        #expect(session.setLink(.unavailable(.notRunning), now: at(65)) == Effects())
        #expect(session.graceEnd(after: at(65)) == at(70))
        #expect(content(session, at: at(65)).header.title == "Łączenie z pomocnikiem…")
        #expect(content(session, at: at(70)).header.title == "Pomocnik Doppio nie działa")
    }

    @Test func aLinkProblemIsAnnouncedOnceWhenItShows() {
        var session = HelperSession(startedAt: start, text: F.pl)
        // Within the grace period it looks like connecting: nothing to say yet.
        #expect(session.setLink(.unavailable(.notRunning), now: at(2)) == Effects(refresh: true))
        #expect(session.graceEnded(now: at(10)) == Effects(announcements: [.init("Pomocnik Doppio nie działa.")],
                                                            refresh: true))
        #expect(session.graceEnded(now: at(11)).announcements.isEmpty)
        // Another problem is news; so is the same one after the link was ready again.
        #expect(session.setLink(.unavailable(.notResponding), now: at(20)).announcements
                == [.init("Pomocnik Doppio nie odpowiada.")])
        _ = session.setLink(.ready, now: at(30))
        _ = session.setLink(.unavailable(.notResponding), now: at(40))
        #expect(session.graceEnded(now: at(50)).announcements == [.init("Pomocnik Doppio nie odpowiada.")])
    }

    @Test func anotherVersionShowsAndIsAnnouncedAtOnce() {
        var session = HelperSession(startedAt: start, text: F.pl)
        let effects = session.setLink(.unavailable(.otherVersion), now: at(1))
        #expect(effects.announcements == [.init("Pomocnik Doppio ma inną wersję.")])
        #expect(session.linkView(now: at(1)) == .problem(.otherVersion))
        #expect(content(session, at: at(1)).icon.badge == .alert)
    }

    // MARK: States and replies

    @Test func statesCountOnlyWhileTheLinkIsReady() {
        var session = HelperSession(startedAt: start, text: F.pl)
        #expect(session.receive(F.noSleep(), now: start) == Effects())
        #expect(session.state == nil)
        _ = session.setLink(.ready, now: start)
        _ = session.receive(F.noSleep(), now: start)
        #expect(session.isNoSleep)
        _ = session.setLink(.unavailable(.notRunning), now: at(5))
        #expect(session.state == nil)
        // A late reply after the link went does not bring its state back.
        #expect(session.receive(HelperReply(outcome: .ok, state: F.noSleep()), now: at(6)) == Effects())
        #expect(session.state == nil)
        #expect(content(session, at: at(6)).header.title == "Łączenie z pomocnikiem…")
    }

    @Test func aReplyFromAnotherVersionSetsTheLink() {
        var session = ready(F.noSleep())
        let effects = session.receive(HelperReply(outcome: .protocolMismatch, state: F.noSleep()), now: at(20))
        #expect(session.link == .unavailable(.otherVersion))
        #expect(session.state == nil)
        #expect(effects.announcements == [.init("Pomocnik Doppio ma inną wersję.")])
        #expect(content(session, at: at(20)).header.title == "Pomocnik Doppio ma inną wersję")
    }

    @Test func modeChangesAndNewNoticesAreReported() {
        var session = ready()
        #expect(session.receive(F.normal(), now: at(1)) == Effects(refresh: true))
        #expect(session.receive(F.noSleep(), now: at(60)) == Effects(modeChanged: true, refresh: true))
        let ended = session.receive(F.normal(notice: .guardTrip(.batteryLow(percent: 19, limitPercent: 20))), now: at(120))
        #expect(ended == Effects(modeChanged: true,
                                 announcements: [.init("Tryb bez uśpienia zakończony: bateria 19 procent.", high: true)],
                                 refresh: true))
        #expect(content(session, at: at(120)).icon.badge == .notice)
        let first = session.menuOpened()
        let again = session.menuOpened()
        #expect(first && !again)
        #expect(content(session, at: at(121)).icon.badge == .none)
    }

    @Test func aModeChangeAcrossALostLinkIsReported() {
        var session = ready(F.noSleep())
        _ = session.setLink(.unavailable(.notRunning), now: at(10))
        _ = session.setLink(.ready, now: at(20))
        #expect(session.receive(F.normal(), now: at(20)).modeChanged)
    }

    // MARK: Commands

    @Test func aCommandThatWorked() {
        var session = ready()
        let outcome = session.finished(.enable, .reply(HelperReply(outcome: .ok, state: F.noSleep(until: F.date(14, 18, 50)))),
                                       now: F.now)
        #expect(outcome.ok)
        #expect(outcome.alert == nil)
        #expect(outcome.effects == Effects(modeChanged: true, announcements: [.init("Tryb bez uśpienia włączony do 18:50.")],
                                           refresh: true))
        #expect(session.isNoSleep)
    }

    @Test func commandsThatFailed() {
        var session = ready(F.noSleep())
        let noAnswer = session.finished(.disable, .noAnswer, now: F.now)
        #expect(!noAnswer.ok)
        #expect(noAnswer.alert?.title == "Nie można wyłączyć trybu bez uśpienia")
        #expect(noAnswer.effects == Effects(refresh: true))
        #expect(session.isNoSleep)
        let conflict = session.finished(.changeLimit, .reply(HelperReply(outcome: .conflict, state: F.noSleep())),
                                        now: F.now)
        #expect(!conflict.ok)
        #expect(conflict.alert?.text == "Stan zmienił się w tej samej chwili. Wybierz jeszcze raz.")
        #expect(conflict.effects.announcements.isEmpty)
        // Another version: the link says so, no alert.
        let mismatch = session.finished(.disable, .reply(HelperReply(outcome: .protocolMismatch, state: F.normal())),
                                        now: F.now)
        #expect(!mismatch.ok)
        #expect(mismatch.alert == nil)
        #expect(session.link == .unavailable(.otherVersion))
    }

    @Test func theMenuInputCarriesTheRunnersWait() {
        let session = ready()
        let input = session.menuInput(now: at(30), isDemo: true, busySince: nil, awaitingReply: true)
        #expect(input.state == F.normal())
        #expect(input.link == .ready)
        #expect(input.isDemo)
        #expect(input.endsModeOnQuit)
        #expect(!session.menuInput(now: at(30), isDemo: false, busySince: nil,
                                   awaitingReply: false).endsModeOnQuit)
    }
}
