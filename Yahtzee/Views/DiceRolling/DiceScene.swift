//
//  DiceScene.swift
//  Rollzee
//

import RealityKit
import UIKit
import YahtzeeKit

/// The RealityKit scene containing the row of five dice.
///
/// Knows how to draw and animate dice, but nothing about the rules or state of the game.
@MainActor
final class DiceScene {
    static let rollDuration: Duration = .seconds(DieEntity.spinDuration + DieEntity.settleDuration)

    /// Add this to a `RealityView` to show the scene.
    let root = Entity()

    private let dice: [DieEntity]
    private let backdrop = ModelEntity(mesh: .generatePlane(width: 100, height: 100))

    private static let slots: [DieSlot] = [.one, .two, .three, .four, .five]
    private static let dieSpacing: Float = 1.25

    init() {
        let resources = DieResources.shared

        dice = Self.slots.enumerated().map { index, slot in
            let die = DieEntity(slot: slot, resources: resources)
            die.position.x = Float(index - Self.slots.count / 2) * Self.dieSpacing
            return die
        }
        dice.forEach { root.addChild($0) }

        addCamera()
        addLights()

        backdrop.position.z = -5
        root.addChild(backdrop)
    }

    /// Fills the background, and adjusts the shadows to suit it.
    ///
    /// The shadows are translucent, and only blend correctly with something opaque in the same scene,
    /// rather than with whatever is behind the view.
    func setBackground(_ color: UIColor, isDark: Bool) {
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(tint: color)
        backdrop.model?.materials = [material]

        let resources = DieResources.shared
        let shadowMaterial = isDark ? resources.darkModeShadowMaterial : resources.shadowMaterial
        dice.forEach { $0.setShadowMaterial(shadowMaterial) }
    }

    func reset() {
        dice.forEach { $0.reset() }
    }

    /// Shows the dice as they are in the cup. Does not disturb dice that are already showing the right
    /// value, so it is safe to call while dice are rolling or bumping.
    func display(_ diceCup: DiceCup, animated: Bool) {
        guard let values = diceCup.values?.values else {
            reset()
            return
        }

        let held = [diceCup.die1, diceCup.die2, diceCup.die3, diceCup.die4, diceCup.die5].map(\.isHeld)

        for (index, die) in dice.enumerated() {
            die.show(values[index])
            die.setHeld(held[index], animated: animated)
        }
    }

    /// Rolls every die that isn't held. The animation takes `rollDuration`.
    func roll(_ values: DiceValues) {
        for (die, value) in zip(dice, values.values) where !die.isHeld {
            die.roll(to: value)
        }
    }

    /// Bumps the dice one after another, as a celebration.
    func bump() {
        for (index, die) in dice.enumerated() {
            die.bump(delay: Double(index) * 0.1)
        }
    }

    private func addCamera() {
        let camera = Entity()
        camera.components.set(
            PerspectiveCameraComponent(fieldOfViewInDegrees: 60, fieldOfViewOrientation: .vertical)
        )
        camera.position = [0, 0, 2.5]
        root.addChild(camera)
    }

    private func addLights() {
        let light = Entity()
        light.components.set(DirectionalLightComponent(color: .white, intensity: 2000))
        light.look(at: .zero, from: [0, 10, 10], relativeTo: nil)
        root.addChild(light)

        // Replace RealityKit's default ambient light, which is bright enough to wash out the dice.
        if let environment = DieResources.shared.ambientLight {
            let ambientLight = Entity()
            ambientLight.components.set(ImageBasedLightComponent(source: .single(environment)))
            root.addChild(ambientLight)
            dice.forEach { $0.receiveAmbientLight(from: ambientLight) }
        }
    }
}
