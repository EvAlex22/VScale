import Flutter
import UIKit
import GoogleSignIn

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(name: "com.bioscale/health",
                                       binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler(HealthExport().handle)
    let account = FlutterMethodChannel(name: "com.bioscale/google",
                                       binaryMessenger: engineBridge.applicationRegistrar.messenger())
    account.setMethodCallHandler { call, reply in
      let sdk = GIDSignIn.sharedInstance
      let configured = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String != nil
      func identity(_ user: GIDGoogleUser?) -> [String: String]? {
        guard let id = user?.userID else { return nil }
        return ["id": id, "name": user?.profile?.name ?? "", "email": user?.profile?.email ?? ""]
      }
      switch call.method {
      case "configured":
        reply(configured)
      case "restore":
        guard configured && sdk.hasPreviousSignIn() else { reply(nil); return }
        sdk.restorePreviousSignIn { user, _ in reply(identity(user)) }
      case "cloudIdentity":
        guard Bundle.main.object(forInfoDictionaryKey: "GIDServerClientID") as? String != nil else {
          reply(FlutterError(code: "cloud_config", message: nil, details: nil)); return
        }
        func sendToken(_ user: GIDGoogleUser?) {
          guard let user = user else { reply(nil); return }
          user.refreshTokensIfNeeded { refreshed, error in
            if error != nil {
              reply(FlutterError(code: "cloud_auth", message: nil, details: nil)); return
            }
            guard let refreshed = refreshed, let sub = refreshed.userID,
                  let token = refreshed.idToken?.tokenString else { reply(nil); return }
            reply(["sub": sub, "token": token])
          }
        }
        if let user = sdk.currentUser { sendToken(user) }
        else if sdk.hasPreviousSignIn() {
          sdk.restorePreviousSignIn { user, _ in sendToken(user) }
        } else { reply(nil) }
      case "signOut":
        sdk.signOut()
        reply(nil)
      case "signIn":
        guard configured, let controller = UIApplication.shared.connectedScenes
          .compactMap({ $0 as? UIWindowScene }).flatMap({ $0.windows })
          .first(where: { $0.isKeyWindow })?.rootViewController else {
          reply(FlutterError(code: "unavailable", message: nil, details: nil))
          return
        }
        sdk.signIn(withPresenting: controller) { result, error in
          if let error = error as NSError? {
            // GoogleSignIn defines kGIDSignInErrorCodeCanceled as -5.
            if error.domain == "com.google.GIDSignIn" && error.code == -5 {
              reply(nil)
            } else {
              reply(FlutterError(code: "google", message: error.localizedDescription, details: nil))
            }
          } else {
            reply(identity(result?.user))
          }
        }
      default: reply(FlutterMethodNotImplemented)
      }
    }
  }
}
