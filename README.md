# VPN-how

An iOS client project inspired by Xray-based VPN clients.

## Implemented

- SwiftUI Home, Profiles and Settings screens.
- Personal HTTPS subscription URL import (plain HTTP is rejected).
- Subscription refresh and local profile persistence.
- Base64 subscription decoding.
- URI parsing for VLESS, VMess, Trojan, Shadowsocks, Hysteria2, SOCKS and WireGuard.
- Local profile persistence, refresh and removal.
- Server list is populated from imported profiles; there are no hardcoded country servers.
- Xray-core is pinned as a Go dependency; CI builds a gomobile iOS XCFramework.
- Share-link to Xray JSON conversion for VLESS, VMess, Trojan, Shadowsocks, Hysteria2 and SOCKS profiles.
- Current Project X outbound schema and transport method names are used by the configuration builder.
- Profile selection runs a local JSON generation/serialization check.
- Network Extension target scaffold.

## Important status

This is **not yet a working VPN client**. Profile import and the Xray runtime bridge are foundations only.

A real VPN still requires:
1. Conversion of supported share links into validated Xray JSON outbounds.
2. A packetFlow-to-SOCKS/TUN adapter forwarding IPv4/IPv6 TCP and UDP between Apple's Packet Tunnel and Xray.
3. Runtime lifecycle integration, DNS handling, route exclusions, MTU handling and error reporting.
4. A valid Apple provisioning profile with the Network Extension entitlement.

The Packet Tunnel provider deliberately refuses to start until the packet adapter exists. This prevents false connected states and avoids black-holing device traffic. The Connect control remains unavailable until the data path is complete.

## Build

GitHub Actions installs Go 1.26, builds the Xray bridge as an iOS XCFramework, generates the Xcode project with XcodeGen, builds the app and Packet Tunnel extension without signing, and uploads an unsigned IPA artifact.

An unsigned IPA is not directly installable on a normal iPhone. A valid signing setup and Apple's Network Extension entitlement are required for device testing.
