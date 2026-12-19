//
//  EarbudsScene.swift
//  Hatch
//
//  A real 3D pair of black earbuds, built from primitives in SceneKit and
//  lit like a product shot. They spin in from behind and settle when the
//  connect card opens. SceneKit only draws while the spin is running, and
//  the view is torn down with the card, so it costs nothing afterwards.
//

import SceneKit
import SwiftUI

struct EarbudsSceneView: NSViewRepresentable {
    func makeNSView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.rendersContinuously = false
        view.allowsCameraControl = false
        view.preferredFramesPerSecond = 60
        view.scene = EarbudsScene.make()
        view.isPlaying = true
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {}

    static func dismantleNSView(_ nsView: SCNView, coordinator: ()) {
        nsView.isPlaying = false
        nsView.scene = nil
    }
}

enum EarbudsScene {
    static func make() -> SCNScene {
        let scene = SCNScene()

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 30
        camera.position = SCNVector3(0, 0, 5.3)
        scene.rootNode.addChildNode(camera)

        addLights(to: scene.rootNode)

        let pair = SCNNode()
        let left = makeBud()
        left.position = SCNVector3(-0.6, 0.42, 0)
        left.eulerAngles = SCNVector3(0.15, 0.55, 0.32)
        let right = makeBud()
        right.scale = SCNVector3(-1, 1, 1)   // mirror image
        right.position = SCNVector3(0.6, 0.34, 0.1)
        right.eulerAngles = SCNVector3(0.15, -0.55, -0.32)
        pair.addChildNode(left)
        pair.addChildNode(right)
        scene.rootNode.addChildNode(pair)

        // Entrance: start turned away, small and low, then swing round and settle.
        pair.eulerAngles = SCNVector3(0.35, -.pi * 1.1, 0)
        pair.scale = SCNVector3(0.55, 0.55, 0.55)
        pair.position = SCNVector3(0, -0.35, 0)
        let turn = SCNAction.rotateTo(x: 0.08, y: 0.12, z: 0, duration: 1.15, usesShortestUnitArc: false)
        turn.timingMode = .easeOut
        let grow = SCNAction.scale(to: 1, duration: 0.8)
        grow.timingMode = .easeOut
        let rise = SCNAction.move(to: SCNVector3(0, 0, 0), duration: 0.8)
        rise.timingMode = .easeOut
        // One slow drift after landing so they feel alive, then stop drawing.
        let drift = SCNAction.rotateTo(x: 0.04, y: -0.1, z: 0, duration: 2.2, usesShortestUnitArc: true)
        drift.timingMode = .easeInEaseOut
        pair.runAction(.sequence([.group([turn, grow, rise]), drift]))

        return scene
    }

    private static func addLights(to root: SCNNode) {
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 120
        root.addChildNode(ambient)

        // Key light from the top left, a cool rim from behind right.
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 1100
        key.eulerAngles = SCNVector3(-0.7, -0.6, 0)
        root.addChildNode(key)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .directional
        rim.light?.intensity = 1400
        rim.light?.color = NSColor(calibratedRed: 0.78, green: 0.85, blue: 1, alpha: 1)
        rim.eulerAngles = SCNVector3(-0.2, 2.6, 0)
        root.addChildNode(rim)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .omni
        fill.light?.intensity = 260
        fill.position = SCNVector3(2, -1.5, 3)
        root.addChildNode(fill)
    }

    private static func glossyBlack() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor(white: 0.07, alpha: 1)
        m.metalness.contents = 0.15
        m.roughness.contents = 0.22
        m.clearCoat.contents = 1.0
        m.clearCoatRoughness.contents = 0.08
        return m
    }

    private static func matteTip() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor(white: 0.012, alpha: 1)
        m.roughness.contents = 0.6
        m.metalness.contents = 0.0
        return m
    }

    private static func accent() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor(white: 0.5, alpha: 1)
        m.metalness.contents = 1.0
        m.roughness.contents = 0.3
        return m
    }

    /// One earbud: a rounded head, a short stem angled down, a silicone tip
    /// pointing into the ear and a small metal mic grille at the stem's end.
    private static func makeBud() -> SCNNode {
        let bud = SCNNode()

        let head = SCNNode(geometry: SCNSphere(radius: 0.42))
        head.geometry?.firstMaterial = glossyBlack()
        head.scale = SCNVector3(1, 0.92, 0.88)
        (head.geometry as? SCNSphere)?.segmentCount = 64
        bud.addChildNode(head)

        let stem = SCNNode(geometry: SCNCapsule(capRadius: 0.13, height: 0.9))
        stem.geometry?.firstMaterial = glossyBlack()
        stem.position = SCNVector3(0.09, -0.55, -0.02)
        stem.eulerAngles = SCNVector3(0, 0, 0.16)
        bud.addChildNode(stem)

        let grille = SCNNode(geometry: SCNCylinder(radius: 0.1, height: 0.02))
        grille.geometry?.firstMaterial = accent()
        grille.position = SCNVector3(0.165, -0.99, -0.02)
        grille.eulerAngles = SCNVector3(0, 0, 0.16)
        bud.addChildNode(grille)

        let tip = SCNNode(geometry: SCNSphere(radius: 0.17))
        tip.geometry?.firstMaterial = matteTip()
        tip.scale = SCNVector3(1, 1, 0.7)
        tip.position = SCNVector3(-0.27, 0.05, 0.27)
        bud.addChildNode(tip)

        let nozzle = SCNNode(geometry: SCNCylinder(radius: 0.15, height: 0.18))
        nozzle.geometry?.firstMaterial = glossyBlack()
        nozzle.position = SCNVector3(-0.22, 0.04, 0.17)
        nozzle.eulerAngles = SCNVector3(.pi / 2, 0, 0.9)
        bud.addChildNode(nozzle)

        return bud
    }
}
