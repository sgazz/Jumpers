import SpriteKit

final class LedgeSpawner {
    private let sceneWidth: CGFloat
    private var lastX: CGFloat

    init(sceneWidth: CGFloat) {
        self.sceneWidth = sceneWidth
        lastX = sceneWidth / 2
    }

    func startingLedge(y: CGFloat) -> LedgeNode {
        let ledge = LedgeNode(center: CGPoint(x: sceneWidth / 2, y: y))
        lastX = ledge.position.x
        return ledge
    }

    func nextLedge(above ledge: LedgeNode) -> LedgeNode {
        let width = CGFloat.random(in: GameConstants.ledgeMinWidth...GameConstants.ledgeMaxWidth)
        let size = CGSize(width: width, height: GameConstants.ledgeSize.height)
        let minX = width / 2 + 30
        let maxX = sceneWidth - minX
        let offset = CGFloat.random(in: -GameConstants.ledgeMaxHorizontalOffset...GameConstants.ledgeMaxHorizontalOffset)
        let x = min(max(lastX + offset, minX), maxX)
        let y = ledge.position.y + CGFloat.random(in: GameConstants.ledgeMinVerticalGap...GameConstants.ledgeMaxVerticalGap)
        lastX = x
        return LedgeNode(center: CGPoint(x: x, y: y), size: size)
    }
}
