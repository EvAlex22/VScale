import Flutter
import UIKit
import GoogleSignIn

class SceneDelegate: FlutterSceneDelegate {
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    let unhandled = URLContexts.filter { !GIDSignIn.sharedInstance.handle($0.url) }
    if !unhandled.isEmpty { super.scene(scene, openURLContexts: Set(unhandled)) }
  }

}
