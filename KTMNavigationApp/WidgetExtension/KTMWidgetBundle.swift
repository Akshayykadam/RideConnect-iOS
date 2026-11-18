import SwiftUI
import WidgetKit

@main
struct KTMWidgetBundle: WidgetBundle {
    var body: some Widget {
        KTMNavigationLiveActivityWidget()
        KTMBikeStatusWidget()
    }
}
