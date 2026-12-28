# iPhone push notifications

The app bundle identifier is `com.epsilon.education`.

1. In Apple Developer, enable Push Notifications for this App ID and regenerate any manually managed provisioning profiles.
2. Create an APNs authentication key in Apple Developer. Keep the `.p8` private; do not commit it.
3. In Firebase Console → Project settings → Cloud Messaging → Apple app configuration, upload the APNs key with its Key ID and Apple Team ID (`UJ7PAHLYF5`). The App Store Connect upload key is a separate credential.
4. Register the iOS app in the same Firebase project used by the server sender. Download its `GoogleService-Info.plist`; its bundle ID must match `com.epsilon.education`.
5. For local builds, put that file at `ios/Runner/GoogleService-Info.plist`. GitHub builds use the reviewed plist committed to this repository. Xcode now includes the file in the app resources.
6. Build a new signed app with the existing Build iOS workflow and install it through TestFlight. Allow notifications in iOS settings.
7. Sign in and verify that the user row receives a nonempty `push_token` without sharing the token publicly. Send a test notification from Firebase to that token, first with the app in the background and then open. Finally test an admin announcement through the server.

The server already sends APNs alert payloads through FCM. Firebase must have valid APNs credentials; source changes alone cannot configure those credentials or verify delivery. A local device build also needs a provisioning profile with the appropriate APNs environment.

Reference: https://firebase.google.com/docs/cloud-messaging/flutter/get-started

## Separate iOS Firebase project

Keep FIREBASE_SERVICE_ACCOUNT unchanged. Add FIREBASE_IOS_SERVICE_ACCOUNT with the full service-account JSON from epsiloneducation-614a1. Apply migration 20261251_push_project.sql before deploying the push function and releasing the app. New clients save their Firebase project alongside their token; existing tokens default to the original credential. Announcements to the all topic are sent through both configured projects. The iOS workflow uses the committed iOS plist.
