import SpriteKit

final class ClimberNode: SKShapeNode {
    private let glowNode: SKShapeNode

    init(color: SKColor) {
        let radius = GameConstants.climberRadius
        let path = CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2), transform: nil)
        glowNode = SKShapeNode(path: path)
        super.init()

        self.path = path
        fillColor = color
        strokeColor = .white.withAlphaComponent(0.65)
        lineWidth = 2
        zPosition = 20

        glowNode.fillColor = color.withAlphaComponent(0.24)
        glowNode.strokeColor = .clear
        glowNode.setScale(1.75)
        glowNode.zPosition = -1
        addChild(glowNode)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setAnchored(_ anchored: Bool) {
        glowNode.alpha = anchored ? 0.75 : 1
        setScale(anchored ? 0.95 : 1)
        if anchored {
            zRotation = 0
        }
    }

    func setFlightLean(_ tilt: CGFloat) {
        zRotation = tilt * 0.14
    }
}
