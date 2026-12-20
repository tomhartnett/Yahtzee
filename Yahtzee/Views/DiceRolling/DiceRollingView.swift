//
//  DiceRollingView.swift
//  Yahtzee
//
//  Created by Tom Hartnett on 10/20/24.
//

import RealityKit
import SwiftUI
import YahtzeeKit

struct DiceRollingView: View {
    let game: Game

    @Environment(\.self) private var environment

    @State private var scene: DiceScene?
    @State private var isSceneReady = false
    @State private var rollTask: Task<Void, Never>?

    var body: some View {
        RealityView { content in
            content.camera = .virtual

            let scene = DiceScene()
            scene.setBackground(backgroundColor, isDark: environment.colorScheme == .dark)
            content.add(scene.root)
            self.scene = scene
        }
        .onChange(of: backgroundColor) {
            scene?.setBackground(backgroundColor, isDark: environment.colorScheme == .dark)
        }
        .gesture(
            SpatialTapGesture()
                .targetedToAnyEntity()
                .onEnded { tap in
                    guard let die = tap.entity as? DieEntity else { return }
                    toggleHold(die.slot)
                }
        )
        .task {
            // Entities can't be animated until they have been added to the view's scene.
            while scene?.root.scene == nil {
                do {
                    try await Task.sleep(for: .milliseconds(10))
                } catch {
                    return
                }
            }

            // The cup holds the player's dice, which shouldn't appear during the opponent's turn.
            if !game.isOpponentTurn {
                scene?.display(game.diceCup, animated: false)
            }
            isSceneReady = true
            performDiceAction()
        }
        .onChange(of: game.diceAction) {
            performDiceAction()
        }
        .onChange(of: game.diceCup) {
            // A roll changes the cup too, but is animated by its action.
            if case .rollDice = game.diceAction { return }
            performDiceAction()
        }
        .onDisappear {
            // An interrupted roll is still the game's current action, so it plays again next time.
            rollTask?.cancel()
        }
    }

    private var backgroundColor: UIColor {
        UIColor(cgColor: Color(.systemBackground).resolve(in: environment).cgColor)
    }

    private func performDiceAction() {
        guard isSceneReady, let scene else { return }

        switch game.diceAction {
        case .resetDice:
            scene.reset()
        case .rollDice(let values, let score):
            scene.roll(values)
            completeRoll(values, score: score)
        case .toggleDieHold, .none:
            scene.display(game.diceCup, animated: true)
        }
    }

    private func toggleHold(_ slot: DieSlot) {
        guard !game.isOpponentTurn else { return }

        game.diceAction = .toggleDieHold
        game.diceCup.hold(slot)
    }

    /// Updates the game once the dice have stopped rolling.
    private func completeRoll(_ dice: DiceValues, score: ScoreBox?) {
        rollTask?.cancel()
        rollTask = Task {
            do {
                try await Task.sleep(for: DiceScene.rollDuration)

                if game.isOpponentTurn {
                    // Give the player time to see what the opponent rolled.
                    try await Task.sleep(for: .seconds(1))
                }
            } catch {
                return
            }

            rollDidComplete(dice, score: score)
        }
    }

    private func rollDidComplete(_ dice: DiceValues, score: ScoreBox?) {
        if game.isOpponentTurn {
            guard let score else { return }
            game.opponentScore(score: score, values: dice)
            game.isRollInProgress = false
            game.diceAction = nil
        } else {
            game.playerScorecard.evaluate(dice)
            game.isRollInProgress = false
            game.diceAction = nil

            if dice.isYahtzee {
                scene?.bump()
            }

            game.autoScoreFinalTurnIfNeeded()
        }
    }
}

#Preview {
    @Previewable @State var game = {
        let game = Game.previewSample
        game.diceCup.roll(DiceValues(.one, .two, .three, .four, .five))
        game.diceCup.hold(.two)
        game.diceCup.hold(.five)
        game.diceAction = nil
        return game
    }()

    DiceRollingView(game: game)
        .aspectRatio(3, contentMode: .fit)
}
