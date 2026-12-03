import SceneKit
import SwiftUI

// MARK: - EarthView

struct EarthView: UIViewRepresentable {
    func makeUIView(context _: Context) -> SCNView {
        let sceneView = SCNView()
        sceneView.scene = self.createScene()
        sceneView.allowsCameraControl = false
        sceneView.showsStatistics = false
        sceneView.backgroundColor = UIColor.black
        return sceneView
    }

    func updateUIView(_: SCNView, context _: Context) {}

    private func createScene() -> SCNScene {
        let scene = SCNScene()

        // Create and add the Earth node
        let earthNode = self.createEarthNode()
        scene.rootNode.addChildNode(earthNode)

        // Rotate the Earth node
        let rotation = CABasicAnimation(keyPath: "rotation")
        rotation.toValue = NSValue(
            scnVector4: SCNVector4(0, 1, 0, CGFloat.pi * 2)
        )
        rotation.duration = 60
        rotation.repeatCount = .infinity
        earthNode.addAnimation(rotation, forKey: "rotation")

        return scene
    }

    private func createEarthNode() -> SCNNode {
        let earth = SCNSphere(radius: 1.0)
        let earthMaterial = SCNMaterial()
        earthMaterial.diffuse.contents = UIColor.black
        earth.firstMaterial = earthMaterial
        // Decoding the night texture took about 140 ms of the main thread at
        // launch, so the globe starts dark, as it is at night, and the lights
        // come on once the texture is ready.
        Task {
            earthMaterial.diffuse.contents = await Self.nightTexture()
        }

        let earthNode = SCNNode(geometry: earth)
        earthNode.position = SCNVector3(0, 0, 0)
        return earthNode
    }
}

// MARK: - Texture

extension EarthView {
    /// The Earth at night, decoded away from the main thread.
    @concurrent nonisolated static func nightTexture() async -> UIImage? {
        await UIImage(named: "earth_night")?.byPreparingForDisplay()
    }
}

// MARK: - EarthSceneView_Previews

struct EarthSceneView_Previews: PreviewProvider {
    static var previews: some View {
        EarthView()
            .edgesIgnoringSafeArea(.all)
    }
}
