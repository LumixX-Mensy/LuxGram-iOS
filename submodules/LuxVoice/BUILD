load("@rules_cc//cc:objc_library.bzl", "objc_library")

# LuxGram: another voice for voice messages and video messages. The files in Core are the same on all systems.
objc_library(
    name = "LuxVoice",
    enable_modules = True,
    module_name = "LuxVoice",
    srcs = [
        "Core/lux_voice.cpp",
        "Core/lux_voice.h",
        "Sources/LuxVoice.mm",
    ],
    hdrs = [
        "PublicHeaders/LuxVoice/LuxVoice.h",
    ],
    textual_hdrs = [
        "Core/lux_voice_neutral.inc",
    ],
    includes = [
        "PublicHeaders",
    ],
    copts = [
        "-I{}/Core".format(package_name()),
        "-std=c++17",
        # It works while something is recorded, so it has to be quick.
        "-O3",
    ],
    sdk_frameworks = [
        "Foundation",
        "CoreAudio",
        "CoreMedia",
    ],
    sdk_dylibs = [
        "c++",
    ],
    visibility = [
        "//visibility:public",
    ],
)
