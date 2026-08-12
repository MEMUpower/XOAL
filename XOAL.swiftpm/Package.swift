// swift-tools-version: 5.9
// Hallmark · pre-emit critique: P5 H4 E5 S4 R5 V5

import AppleProductTypes
import PackageDescription

let package = Package(
    name: "XOAL",
    platforms: [
        .iOS("18.0")
    ],
    products: [
        .iOSApplication(
            name: "XOAL",
            targets: ["AppModule"],
            bundleIdentifier: "com.memu.XOAL",
            displayVersion: "0.0.0",
            bundleVersion: "1",
            supportedDeviceFamilies: [
                .pad
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ]
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "."
        )
    ]
)
