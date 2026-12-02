import Rules
import SwiftUI

/// The program panel: status, the queue (and Stitch routine), edit tools, the palette and playback.
struct ProgramPad: View {
    let game: GameModel
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 5 : 7) {
            Text("PROGRAM")
                .font(Theme.font(11, .semibold))
                .tracking(1.3)
                .foregroundStyle(Theme.mutedInk)
            Text(game.status)
                .font(Theme.font(13, .semibold))
                .foregroundStyle(statusColor)
                .fontWeight(game.statusResult == .won ? .heavy : .semibold)
                .frame(maxWidth: .infinity, minHeight: compact ? 18 : 35, alignment: .topLeading)
                .accessibilityAddTraits(.updatesFrequently)
            queues
            if game.isEditing { tools }
            palette
            playback
            if !compact {
                Text("Tap a card to edit it. Reset keeps your program.")
                    .font(Theme.font(11, .semibold))
                    .foregroundStyle(Theme.hintInk)
            }
        }
        .padding(compact ? 8 : 12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.panelBorder, lineWidth: 1))
        .background(Theme.panelShadow.clipShape(RoundedRectangle(cornerRadius: 18)).offset(y: 3))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Program controls")
    }

    private var statusColor: Color {
        switch game.statusResult {
        case .ready: Theme.statusInk
        case .blocked: Theme.blocked
        case .won: Theme.won
        }
    }

    // MARK: Queues

    @ViewBuilder private var queues: some View {
        if game.level.hasRoutine && compact {
            // Side by side, to leave the palette and playback room on a phone.
            HStack(spacing: 5) {
                QueueBox(game: game, queue: .main, showsTab: true)
                QueueBox(game: game, queue: .routine, showsTab: true)
            }
        } else if game.level.hasRoutine {
            VStack(spacing: 6) {
                QueueBox(game: game, queue: .main, showsTab: true)
                QueueBox(game: game, queue: .routine, showsTab: true)
            }
        } else {
            QueueBox(game: game, queue: .main, showsTab: false)
        }
    }

    // MARK: Tools

    private var tools: some View {
        HStack(spacing: 5) {
            Button("Earlier") { game.moveSelected(by: -1) }.disabled(!game.canMoveEarlier)
            Button("Later") { game.moveSelected(by: 1) }.disabled(!game.canMoveLater)
            if game.canChangeRepeats {
                Button("Repeats") { game.cycleRepeats() }
            }
            Button("Remove") { game.removeSelected() }
            Button("Done") { game.finishEditing() }
        }
        .buttonStyle(PadButtonStyle())
    }

    // MARK: Palette

    private var palette: some View {
        let commands = game.level.palette
        let columns = commands.count <= 5 ? commands.count : commands.count <= 6 ? 3 : 4
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: columns), spacing: 5) {
            ForEach(commands, id: \.self) { command in
                Button { game.place(command) } label: {
                    CommandFace(command: command, label: command.paletteLabel)
                }
                .buttonStyle(PadButtonStyle(fill: paletteFill(command), border: paletteBorder(command)))
                .disabled(!game.canPlace(command))
                .accessibilityLabel(command.paletteLabel)
            }
        }
        .accessibilityLabel("Available commands")
    }

    private func paletteFill(_ command: Command) -> Color {
        switch command {
        case .loop, .endLoop: Theme.loopCard
        case .stitch: Theme.stitchCard
        case .useLever: Theme.leverCard
        case .ifBridgeUp, .otherwise, .endIf: Theme.ifCard
        case .whileClear, .endWhile: Theme.whileCard
        default: Theme.paletteButton
        }
    }

    private func paletteBorder(_ command: Command) -> Color {
        switch command {
        case .loop, .endLoop: Theme.loopBorder
        case .stitch: Theme.stitchBorder
        case .ifBridgeUp, .otherwise, .endIf: Theme.ifBorder
        case .whileClear, .endWhile: Theme.whileBorder
        default: Theme.buttonBorder
        }
    }

    // MARK: Playback

    private var playback: some View {
        HStack(spacing: 5) {
            Button(game.isRunning ? "Ⅱ Pause" : "▶ Run") { game.toggleRun() }
                .buttonStyle(game.isRunning
                    ? PadButtonStyle(fill: Theme.pause, border: Theme.pause, text: .white)
                    : PadButtonStyle(fill: Theme.go, border: Theme.goBorder, text: .white))
                .disabled(!game.canRun)
            Button("▷ Step") { game.step() }
                .buttonStyle(PadButtonStyle(fill: Theme.step))
                .disabled(!game.canStep)
            Button("↺ Reset") { game.restart() }
                .buttonStyle(PadButtonStyle(fill: Theme.reset))
            #if DEBUG
            // A shortcut for testing; players solve each level themselves.
            Button("✦ Solve") { game.solve() }
                .buttonStyle(PadButtonStyle(fill: Theme.solve, border: Theme.solveBorder))
            #endif
        }
    }
}

/// One queue of cards, wrapping and scrolling on its own, with the playing card highlighted.
struct QueueBox: View {
    let game: GameModel
    let queue: GameModel.Queue
    let showsTab: Bool

    private var cards: [Command] { game.cards(queue) }
    private var isActive: Bool { showsTab && (game.selection?.queue ?? game.activeQueue) == queue }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if showsTab {
                Button { game.chooseQueue(queue) } label: {
                    Text(queue == .main
                         ? "MAIN · \(cards.count)/\(game.limit(.main))"
                         : "STITCH ROUTINE · \(cards.count)/\(game.limit(.routine))")
                        .font(Theme.font(11, .bold))
                        .tracking(0.7)
                        .foregroundStyle(isActive ? Theme.selected : Theme.mutedInk)
                        .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
            ScrollViewReader { reader in
                ScrollView {
                    if cards.isEmpty {
                        Text(queue == .routine ? "Tap Stitch routine, then add cards" : "No commands yet")
                            .font(Theme.font(14, .semibold))
                            .foregroundStyle(Theme.mutedInk)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(7)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 58, maximum: 76), spacing: 5)],
                                  alignment: .leading, spacing: 5) {
                            ForEach(Array(cards.enumerated()), id: \.offset) { index, command in
                                card(command, index)
                                    .id(index)
                            }
                        }
                        .padding(EdgeInsets(top: 2, leading: 3, bottom: 5, trailing: 3))
                    }
                }
                .onChange(of: cards.count) { old, new in
                    if new > old { withAnimation { reader.scrollTo(new - 1, anchor: .bottom) } }
                }
                .onChange(of: game.run.next) {
                    if let index = cards.indices.first(where: { game.isCurrent(queue, $0) }) {
                        withAnimation { reader.scrollTo(index) }
                    }
                }
            }
            .frame(minHeight: 46)
            .background(Theme.queue, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.selected, lineWidth: isActive ? 2 : 0))
            .accessibilityLabel(queue == .main ? "Command queue" : "Stitch routine")
        }
        .frame(maxHeight: .infinity)
    }

    private func card(_ command: Command, _ index: Int) -> some View {
        let current = game.isCurrent(queue, index)
        let selected = game.isSelected(queue, index)
        let fill: Color = current ? Theme.current
            : command.isLoopCard ? Theme.loopCard : command == .stitch ? Theme.stitchCard
            : command.isIfCard ? Theme.ifCard : command.isWhileCard ? Theme.whileCard : Theme.button
        let border: Color = current ? Theme.currentBorder
            : command.isLoopCard ? Theme.loopBorder : command == .stitch ? Theme.stitchBorder
            : command.isIfCard ? Theme.ifBorder : command.isWhileCard ? Theme.whileBorder : Theme.buttonBorder
        return Button { game.tapCard(queue, index) } label: {
            CommandFace(command: command, label: command.label, iconSize: 15, labelSize: 10)
                .padding(.top, 5)
        }
        .buttonStyle(PadButtonStyle(fill: fill, border: border))
        .overlay(alignment: .topLeading) {
            Text("\(index + 1)").font(Theme.font(9)).foregroundStyle(Theme.ink).padding(4)
                .allowsHitTesting(false)
        }
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Theme.selected, lineWidth: selected ? 2 : 0))
        .disabled(game.isBusy)
        .accessibilityLabel("\(index + 1). \(command.label)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
