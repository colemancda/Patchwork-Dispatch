import Foundation
import Testing
@testable import Rules

/// A program the web build played, from WebTraces.swift.
struct WebCase: Sendable, CustomTestStringConvertible {
    struct Snapshot: Sendable {
        let command: String
        let position: Point
        let heading: Int
        let load: String
        let result: String
        let message: String
        let bridgeDown: Bool
        let crates: String
        let filled: String
    }

    let level: Level.ID
    let kind: String
    let main: String
    let routine: String
    let problem: String?
    let steps: [Snapshot]
    let result: String?
    let message: String?

    var testDescription: String {
        "\(level.rawValue) \(kind): \(main)\(routine.isEmpty ? "" : " | routine: \(routine)")"
    }

    static let all: [WebCase] = {
        let list = try! JSONSerialization.jsonObject(with: Data(webTracesJSON.utf8)) as! [[String: Any]]
        return list.map { item in
            WebCase(
                level: Level.ID(rawValue: item["level"] as! String)!,
                kind: item["kind"] as! String,
                main: item["main"] as! String,
                routine: item["routine"] as! String,
                problem: item["problem"] as? String,
                steps: (item["steps"] as? [[Any]] ?? []).map { step in
                    Snapshot(
                        command: step[0] as! String,
                        position: Point(step[1] as! Int, step[2] as! Int),
                        heading: step[3] as! Int,
                        load: step[4] as! String,
                        result: step[5] as! String,
                        message: step[6] as! String,
                        bridgeDown: (step[7] as! Int) == 1,
                        crates: step[8] as! String,
                        filled: step[9] as! String
                    )
                },
                result: item["result"] as? String,
                message: item["message"] as? String
            )
        }
    }()
}

/// The load names the web build uses.
private func webName(_ load: SimState.Load) -> String {
    switch load {
    case .waiting: "cell"
    case .carried: "carried"
    case .delivered: "socket"
    }
}

private func queue(_ keys: String) -> [Command] {
    keys.split(separator: " ").map { Command(key: String($0))! }
}

@Suite("Matches the web build")
struct WebParityTests {
    @Test("The trace covers every level and outcome")
    func coverage() {
        let cases = WebCase.all
        #expect(cases.count > 200)
        // Cascade Falls, Windmill Bridges and Hedge Maze were made for this app, so the web build has no trace of them.
        for id in Level.ID.allCases where ![.cascade, .mill, .maze, .twins, .falls].contains(id) {
            #expect(cases.contains { $0.level == id && $0.result == "won" }, "no win on \(id)")
            #expect(cases.contains { $0.level == id && $0.result == "blocked" }, "no blocked run on \(id)")
        }
        #expect(cases.contains { $0.problem != nil })
    }

    @Test("Plays each program step for step", arguments: WebCase.all)
    func plays(_ web: WebCase) {
        let level = Level.level(web.level)
        let program = Program(main: queue(web.main), routine: queue(web.routine))
        var run = Run(level: level, program: program)

        if let problem = web.problem {
            #expect(run.problem == problem)
            run.advance()
            #expect(run.state.result == .blocked)
            #expect(run.state.message == problem)
            return
        }
        #expect(run.problem == nil)

        var states: [SimState] = []
        var commands: [Command] = []
        while let _ = run.advance() {
            commands.append(run.steps[run.current!].command)
            states.append(run.state)
        }
        // The game keeps the courier to paths, stairs and bridges, which the web build does not. A
        // trace that leaves them matches up to that step, where the game blocks instead.
        let leaves = web.steps.firstIndex { step in
            let filled = Set(step.filled.split(separator: " ").map { pair in
                let parts = pair.split(separator: ",").map { Int($0)! }
                return Point(parts[0], parts[1])
            })
            return !level.isWalkway(step.position, filled: filled)
        }
        if let leaves {
            #expect(states.count == leaves + 1)
            let before = leaves == 0 ? level.start : web.steps[leaves - 1].position
            #expect(run.state.result == .blocked)
            #expect(run.state.message == Level.offPath)
            #expect(run.state.position == before)
            #expect(run.isFinished)
        } else {
            #expect(states.count == web.steps.count)
        }
        for (index, (state, expected)) in zip(states, web.steps.prefix(leaves ?? web.steps.count)).enumerated() {
            let crates = state.crates.map { $0.map { "\($0.x),\($0.z)" } ?? "-" }.joined(separator: " ")
            let filled = state.filled.map { "\($0.x),\($0.z)" }.sorted().joined(separator: " ")
            let label = "step \(index + 1), \(expected.command)"
            #expect(commands[index].key == expected.command, "\(label)")
            #expect(state.position == expected.position, "\(label)")
            #expect(state.heading == expected.heading, "\(label)")
            #expect(webName(state.load) == expected.load, "\(label)")
            #expect(state.result.rawValue == expected.result, "\(label)")
            #expect(state.bridgeDown == expected.bridgeDown, "\(label)")
            #expect(crates == expected.crates, "\(label)")
            #expect(filled == expected.filled, "\(label)")
            // The web build runs Loop cards as steps, so a run that ends on End loop reports the
            // ending on that step; the final state is compared below instead.
            if index < states.count - 1 || leaves != nil {
                #expect(state.message == expected.message, "\(label)")
            }
        }
        guard leaves == nil else { return }
        #expect(run.state.result.rawValue == web.result)
        #expect(run.state.message == web.message)
        #expect(run.isFinished)
    }
}
