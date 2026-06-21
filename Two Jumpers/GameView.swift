import SpriteKit
import SwiftUI

struct GameView: View {
    @State private var scene = GameScene(size: GameConstants.sceneSize)

    var body: some View {
        SpriteView(scene: scene, options: [.ignoresSiblingOrder])
            .ignoresSafeArea()
            .background(Color.black)
    }
}

#Preview {
    GameView()
}
