import SwiftUI

extension Image {

    /// Pixfin's app icon, for the pictures that show it: the notification banner on onboarding's
    /// reminders page, and the Home Screen, the Lock Screen's list of apps and the Watch app's
    /// in the widget how-to, where it is round, as a watch draws it.
    ///
    /// **A flattened copy of the icon's layers** (`App/Resources/AppIcon.icon`), which no package
    /// can load: an Icon Composer icon is compiled into the app's own asset catalog in a form no
    /// bundle lookup returns. Redo it if the icon changes. It is square and 120 px, enough for the
    /// 38 pt banner and the smaller Home Screen; each picture rounds its corners to its own size.
    public static var pixfinAppIcon: Image {
        Image("pixfin-app-icon", bundle: .module)
    }
}
