import SwiftUI

struct FtueTargetModifier: ViewModifier {
    let key: FtueStepKey
    let shapeType: FtueShapeType

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { geo in
                    Color.clear
                        .preference(
                            key: FtueTargetPreferenceKey.self,
                            value: [
                                key: FtueTargetData(
                                    key: key,
                                    bounds: geo.frame(in: .named("FtueCoordinateSpace")),
                                    shapeType: shapeType
                                )
                            ]
                        )
                }
            )
    }
}

extension View {
    func ftueTarget(_ key: FtueStepKey, shape: FtueShapeType = .roundedRect) -> some View {
        modifier(FtueTargetModifier(key: key, shapeType: shape))
    }
}
