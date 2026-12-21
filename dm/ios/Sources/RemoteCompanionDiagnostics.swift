// SPDX-License-Identifier: GPL-3.0-or-later
// Local Debug-build observations. Release packages contain no probe registry.
#if os(iOS) && DEBUG
import Foundation

@MainActor enum RemoteCompanionDiagnostics {
    static weak var connection:RemoteCompanionConnection?
    static weak var model:CompanionModel?
    static weak var artwork:RemoteCompanionArtwork?
    static var workspaceBodies=0
    static var screenBodies=0
    static var catalogProjections=0
}
#endif
