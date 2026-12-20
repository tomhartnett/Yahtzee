//
//  DieResources.swift
//  Rollzee
//

import RealityKit
import UIKit

/// Meshes and materials shared by all of the dice.
@MainActor
final class DieResources {
    static let shared = DieResources()

    let cubeMesh = MeshResource.generateBox(width: 1, height: 1, depth: 1, cornerRadius: 0.1, splitFaces: true)
    let cubeMaterials: [any Material]

    let ambientLight = DieResources.uniformLight(brightness: 0.5)

    let shadowMesh = MeshResource.generatePlane(width: 1.3, depth: 0.85)
    let shadowMaterial: any Material

    /// A shadow can't be seen against a black background, so dark mode has a faint, pale one instead.
    let darkModeShadowMaterial: any Material


    private init() {
        // `splitFaces` orders the faces front, top, back, bottom, right, left.
        // Opposite faces of a real die add up to seven.
        cubeMaterials = [1, 4, 6, 3, 5, 2].map { Self.faceMaterial(imageName: "die-face-\($0)") }

        shadowMaterial = Self.shadowMaterial(color: .black, opacity: 0.55)
        darkModeShadowMaterial = Self.shadowMaterial(color: .white, opacity: 0.1)
    }

    private static func faceMaterial(imageName: String) -> any Material {
        var material = PhysicallyBasedMaterial()
        material.roughness = 0.8
        material.specular = 0.2
        material.metallic = 0.0

        if let image = UIImage(named: imageName)?.cgImage,
           let texture = try? TextureResource(image: image, options: .init(semantic: .color)) {
            material.baseColor = .init(texture: .init(texture))
        }

        return material
    }

    /// Makes an unlit, translucent ellipse with soft edges.
    private static func shadowMaterial(color: UIColor, opacity: Float) -> any Material {
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        material.color = .init(tint: color)

        let mask = grayscaleImage(width: 128, height: 128) { x, y in
            1 - smoothstep(0.2, 1, hypot(x, y * 2 - 1))
        }

        if let mask, let texture = try? TextureResource(image: mask, options: .init(semantic: .raw)) {
            material.blending = .transparent(opacity: .init(scale: opacity, texture: .init(texture)))
        } else {
            material.blending = .transparent(opacity: 0.0)
        }

        return material
    }

    /// Makes light that is the same from every direction.
    private static func uniformLight(brightness: Double) -> EnvironmentResource? {
        guard let image = grayscaleImage(width: 64, height: 32, brightness: { _, _ in brightness }) else {
            return nil
        }
        return try? EnvironmentResource(equirectangular: image)
    }

    /// - Parameter brightness: The value at a point, where x is -1...1 and y is 0 (top) to 1 (bottom).
    private static func grayscaleImage(
        width: Int,
        height: Int,
        brightness: (_ x: Double, _ y: Double) -> Double
    ) -> CGImage? {
        let pixels = (0..<width * height).map { index in
            let x = (Double(index % width) + 0.5) / Double(width) * 2 - 1
            let y = (Double(index / width) + 0.5) / Double(height)
            return UInt8(min(max(brightness(x, y), 0), 1) * 255)
        }

        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }

        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    private static func smoothstep(_ edge0: Double, _ edge1: Double, _ value: Double) -> Double {
        let t = min(max((value - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
