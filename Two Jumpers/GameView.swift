import SpriteKit
import SwiftUI

struct GameView: View {
    private var scene: SKScene {
        let scene = GameScene(size: GameConstants.sceneSize)
        scene.scaleMode = .resizeFill
        return scene
    }

    var body: some View {
        SpriteView(scene: scene, options: [.ignoresSiblingOrder])
            .ignoresSafeArea()
            .background(Color.black)
    }
}

#Preview {
    GameView()
}
