import DoppioCore
import Foundation
import Testing
@testable import DoppioMenu

/// A clock and a delay driven by hand.
final class ManualTime {
    var now = Fixture.now
    private var pending: [(at: Date, body: () -> Void)] = []

    func delay(_ interval: TimeInterval, _ body: @escaping () -> Void) {
        pending.append((now.addingTimeInterval(interval), body))
    }

    func advance(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
        let due = pending.filter { $0.at <= now }
        pending.removeAll { $0.at <= now }
        due.forEach { $0.body() }
    }
}

@Suite struct CommandRunnerTests {
    let time = ManualTime()
    let reply = HelperReply(outcome: .ok, state: Fixture.noSleep())

    func runner() -> CommandRunner {
        CommandRunner(clock: { [time] in time.now }, delay: { [time] in time.delay($0, $1) })
    }

    @Test func replyFinishesTheCommand() {
        let runner = runner()
        var results: [CommandRunner.Result] = []
        var answer: ((HelperReply?) -> Void)?
        runner.run({ answer = $0 }, late: { _ in Issue.record("not late") }, finish: { results.append($0) })
        #expect(runner.busySince == time.now)
        #expect(runner.awaitingReply)
        answer?(reply)
        #expect(results == [.reply(reply)])
        #expect(runner.busySince == nil)
        #expect(!runner.awaitingReply)
        time.advance(10)
        #expect(results.count == 1)
    }

    @Test func timeLimitEndsTheCommand() {
        let runner = runner()
        var results: [CommandRunner.Result] = []
        runner.run({ _ in }, late: { _ in }, finish: { results.append($0) })
        time.advance(9.9)
        #expect(results.isEmpty)
        #expect(runner.busySince != nil)
        time.advance(0.1)
        #expect(results == [.noAnswer])
        #expect(runner.busySince == nil)
    }

    @Test func lateReplyOnlyCarriesState() {
        let runner = runner()
        var results: [CommandRunner.Result] = []
        var late: [HelperReply?] = []
        var answer: ((HelperReply?) -> Void)?
        runner.run({ answer = $0 }, late: { late.append($0) }, finish: { results.append($0) })
        time.advance(10)
        answer?(reply)
        #expect(results == [.noAnswer])
        #expect(late == [reply])
        // Only the first answer counts.
        answer?(nil)
        answer?(reply)
        #expect(late.count == 1)
    }

    /// Past the time limit the menu is free again (busy ends), but the helper may still carry the command out:
    /// quitting must still end the mode until the answer comes.
    @Test func awaitingReplyOutlivesTheTimeLimit() {
        let runner = runner()
        var late: [HelperReply?] = []
        var answer: ((HelperReply?) -> Void)?
        runner.run({ answer = $0 }, late: { late.append($0) }, finish: { _ in })
        time.advance(10)
        #expect(runner.busySince == nil)
        #expect(runner.awaitingReply)
        answer?(reply)
        #expect(!runner.awaitingReply)
        #expect(late == [reply])
    }

    @Test func aFailureAfterTheLimitAlsoEndsTheWait() {
        let runner = runner()
        var late: [HelperReply?] = []
        var answer: ((HelperReply?) -> Void)?
        runner.run({ answer = $0 }, late: { late.append($0) }, finish: { _ in })
        time.advance(10)
        answer?(nil)
        #expect(late == [nil])
        #expect(!runner.awaitingReply)
    }

    @Test func aNewCommandAfterTheLimitKeepsWaitingForTheOldAnswer() {
        let runner = runner()
        var first: ((HelperReply?) -> Void)?
        var second: ((HelperReply?) -> Void)?
        var finished: [CommandRunner.Result] = []
        runner.run({ first = $0 }, late: { _ in }, finish: { _ in })
        time.advance(10)
        #expect(runner.run({ second = $0 }, late: { _ in }, finish: { finished.append($0) }))
        second?(reply)
        #expect(finished == [.reply(reply)])
        #expect(runner.awaitingReply)
        first?(reply)
        #expect(!runner.awaitingReply)
    }

    @Test func noConnectionIsNoAnswer() {
        let runner = runner()
        var results: [CommandRunner.Result] = []
        runner.run({ $0(nil) }, late: { _ in }, finish: { results.append($0) })
        #expect(results == [.noAnswer])
        #expect(runner.busySince == nil)
        #expect(!runner.awaitingReply)
        time.advance(10)
        #expect(results.count == 1)
    }

    @Test func oneCommandAtATime() {
        let runner = runner()
        var answer: ((HelperReply?) -> Void)?
        var finished = 0
        #expect(runner.run({ answer = $0 }, late: { _ in }, finish: { _ in finished += 1 }))
        #expect(!runner.run({ _ in Issue.record("not sent") }, late: { _ in }, finish: { _ in finished += 100 }))
        answer?(reply)
        #expect(finished == 1)
        // The first command's timer must not end the next one.
        var second: [CommandRunner.Result] = []
        time.advance(5)
        #expect(runner.run({ _ in }, late: { _ in }, finish: { second.append($0) }))
        time.advance(5)
        #expect(second.isEmpty)
        time.advance(5)
        #expect(second == [.noAnswer])
    }
}
