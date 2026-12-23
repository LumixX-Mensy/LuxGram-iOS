load("@rules_cc//cc:objc_library.bzl", "objc_library")

# LuxGram: Santa flies over the screen when another account comes. The files in Core are the same on all systems.
objc_library(
    name = "LuxSleigh",
    enable_modules = True,
    module_name = "LuxSleigh",
    srcs = [
        "Core/lux_glass_arc.cpp",
        "Core/lux_glass_arc.h",
        "Core/lux_santa.cpp",
        "Core/lux_santa.h",
        "Core/lux_santa_drawing.h",
        "Sources/LuxSleigh.mm",
    ],
    hdrs = [
        "PublicHeaders/LuxSleigh/LuxSleigh.h",
    ],
    includes = [
        "PublicHeaders",
    ],
    copts = [
        "-I{}/Core".format(package_name()),
        "-std=c++17",
        # Every frame is computed in time for the screen.
        "-O3",
    ],
    sdk_frameworks = [
        "Foundation",
        "CoreGraphics",
    ],
    sdk_dylibs = [
        "c++",
    ],
    visibility = [
        "//visibility:public",
    ],
)
