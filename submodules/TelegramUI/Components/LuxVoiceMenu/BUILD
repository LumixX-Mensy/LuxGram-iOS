load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "LuxVoiceMenu",
    module_name = "LuxVoiceMenu",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/AppBundle",
        "//submodules/ContextUI",
        "//submodules/Display",
        "//submodules/SSignalKit/SwiftSignalKit",
        "//submodules/TelegramPresentationData",
    ],
    visibility = [
        "//visibility:public",
    ],
)
