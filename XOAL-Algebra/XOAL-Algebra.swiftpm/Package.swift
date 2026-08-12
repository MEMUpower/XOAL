// swift-tools-version: 5.9

import AppleProductTypes
import PackageDescription

let package = Package(
    name: "XOAL-Algebra",
    platforms: [
        .iOS("18.0")
    ],
    products: [
        .iOSApplication(
            name: "XOAL-Algebra",
            targets: ["AppModule"],
            bundleIdentifier: "com.memu.XOALAlgebra",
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
