//
//  DieEntity.swift
//  Rollzee
//

import RealityKit
import UIKit
import YahtzeeKit

/// A single die, and the shadow that it casts on the surface beneath it while it is held.
///
/// The movements are split across nested entities so that they can overlap without interfering:
///
///     DieEntity       fixed position in the row, and the tap target
///     ├── lift        moves up and down, when held or bumped
///     │   └── cube    rotates, when rolled
///     └── shadow      fades in and out, when held
final class DieEntity: Entity {
    static let spinDuration = 0.5
    static let settleDuration = 0.25

    private(set) var slot: DieSlot = .one
    private(set) var isHeld = false

    private var value: DieValue?
    private let lift = Entity()
    private let cube = Entity()
    private let shadow = Entity()

    private static let heldHeight: Float = 0.3
    private static let floorHeight: Float = -0.85
    private static let bumpHeight: Float = 0.25
    private static let holdDuration = 0.25
    private static let frameRate = 60.0

    convenience init(slot: DieSlot, resources: DieResources) {
        self.init()
        self.slot = slot

        cube.components.set(ModelComponent(mesh: resources.cubeMesh, materials: resources.cubeMaterials))
        lift.addChild(cube)
        addChild(lift)

        shadow.components.set(ModelComponent(mesh: resources.shadowMesh, materials: [resources.shadowMaterial]))
        shadow.position.y = Self.floorHeight
        shadow.components.set(OpacityComponent(opacity: 0))
        addChild(shadow)

        // Taller than the die, to make it easier to tap.
        components.set(CollisionComponent(shapes: [.generateBox(size: [1, 2.5, 1])]))
        components.set(InputTargetComponent())

        reset()
    }

    func setShadowMaterial(_ material: any Material) {
        shadow.components[ModelComponent.self]?.materials = [material]
    }

    func receiveAmbientLight(from light: Entity) {
        cube.components.set(ImageBasedLightReceiverComponent(imageBasedLight: light))
    }

    /// Hides the die and releases it.
    func reset() {
        cube.stopAllAnimations()
        value = nil
        isEnabled = false
        setHeld(false, animated: false)
    }

    /// Shows a value immediately. Does nothing if the die already shows the value, or is rolling to it.
    func show(_ newValue: DieValue) {
        guard value != newValue else { return }

        cube.stopAllAnimations()
        cube.orientation = newValue.orientation
        value = newValue
        isEnabled = true
    }

    func roll(to newValue: DieValue) {
        value = newValue
        isEnabled = true
        cube.stopAllAnimations()
        cube.orientation = newValue.orientation
        play(Self.rollAnimation(to: newValue.orientation), on: cube)
    }

    func setHeld(_ newValue: Bool, animated: Bool) {
        guard newValue != isHeld || !animated else { return }

        isHeld = newValue

        let transform = Transform(translation: restingPosition)
        let opacity: Float = isHeld ? 1 : 0

        if animated {
            lift.move(to: transform, relativeTo: self, duration: Self.holdDuration, timingFunction: .easeInOut)

            shadow.isEnabled = true
            shadow.components.set(OpacityComponent(opacity: opacity))
            play(
                FromToByAnimation<Float>(
                    from: 1 - opacity,
                    to: opacity,
                    duration: Self.holdDuration,
                    timing: .easeInOut,
                    bindTarget: .opacity
                ),
                on: shadow
            )
        } else {
            lift.stopAllAnimations(recursive: false)
            lift.transform = transform
            shadow.stopAllAnimations()
            shadow.components.set(OpacityComponent(opacity: opacity))
            shadow.isEnabled = isHeld
        }
    }

    func bump(delay: Double) {
        let resting = Transform(translation: restingPosition)
        let raised = Transform(translation: restingPosition + [0, Self.bumpHeight, 0])
        let duration = 0.25
        let frameCount = Int(2 * duration * Self.frameRate)

        // Start with the delay, so that the die stays where it is until its turn.
        let delayFrames = Array(repeating: resting, count: Int(delay * Self.frameRate))
        let bumpFrames = (0...frameCount).map { frame in
            let progress = Float(frame) / Float(frameCount)
            return Transform(translation: simd_mix(
                resting.translation,
                raised.translation,
                SIMD3(repeating: sin(progress * .pi))
            ))
        }

        play(Self.sampled(delayFrames + bumpFrames), on: lift)
    }

    private var restingPosition: SIMD3<Float> {
        [0, isHeld ? Self.heldHeight : 0, 0]
    }

    /// Plays an animation. The entity should already be in its final state, which is where it stays when
    /// the animation ends. The animation must not use a `forwards` fill mode, because that would go on
    /// overriding any later change to the entity.
    private func play(_ animation: some AnimationDefinition, on entity: Entity) {
        guard let resource = try? AnimationResource.generate(with: animation) else { return }
        entity.playAnimation(resource)
    }

    /// Tumbles a full turn from a random angle, then settles by the shortest route.
    ///
    /// This is sampled, rather than animating between start and end orientations, because interpolating
    /// between two orientations can never turn by more than half a revolution.
    private static func rollAnimation(to finalOrientation: simd_quatf) -> SampledAnimation<Transform> {
        let startAngle = Float.random(in: 0...(2 * .pi))

        func tumble(_ progress: Float) -> simd_quatf {
            simd_quatf(angle: startAngle - progress * 2 * .pi, axis: [1, 0, 0])
                * simd_quatf(angle: progress * .pi, axis: [0, 1, 0])
        }

        let spinFrames = Int(spinDuration * frameRate)
        let settleFrames = Int(settleDuration * frameRate)

        let spin = (0..<spinFrames).map { tumble(Float($0) / Float(spinFrames)) }
        let settle = (0...settleFrames).map {
            simd_slerp(tumble(1), finalOrientation, Float($0) / Float(settleFrames))
        }

        return sampled((spin + settle).map { Transform(rotation: $0) })
    }

    private static func sampled(_ frames: [Transform]) -> SampledAnimation<Transform> {
        SampledAnimation(
            frames: frames,
            frameInterval: Float(1 / frameRate),
            bindTarget: .transform
        )
    }
}

private extension DieValue {
    /// The orientation that turns this value's face toward the camera.
    var orientation: simd_quatf {
        switch self {
        case .one:
            simd_quatf(angle: 0, axis: [1, 0, 0])
        case .two:
            simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        case .three:
            simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        case .four:
            simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        case .five:
            simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
        case .six:
            simd_quatf(angle: .pi, axis: [1, 0, 0])
        }
    }
}
