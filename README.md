# VPN-how

Minimalist iOS VPN client interface prototype.

## Current stage

- SwiftUI interface with Home, Profiles and Settings tabs.
- Working demo connection button with animated states and live session timer.
- Server/location selector (UI only).
- No VPN tunnel, proxy engine, server connection, or traffic routing is implemented yet.

## Build

GitHub Actions generates the Xcode project with XcodeGen, builds the iOS app without code signing, and uploads an unsigned IPA artifact.

**Important:** the generated IPA is unsigned and cannot be installed directly on a normal iPhone. A valid Apple signing certificate, provisioning profile, and the required Network Extension entitlement will be needed for an installable VPN client.

## Local generation

Install XcodeGen, then run:

```sh
xcodegen generate
xcodebuild -project VPNHow.xcodeproj -scheme VPNHow -sdk iphoneos CODE_SIGNING_ALLOWED=NO build
```
