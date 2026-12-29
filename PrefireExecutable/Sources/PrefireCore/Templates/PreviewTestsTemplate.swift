extension EmbeddedTemplates {
    public static let previewTests = #"""
// swiftlint:disable all
// swiftformat:disable all

import XCTest
import SwiftUI
import Prefire
{% for import in argument.imports %}
import {{ import }}
{% endfor %}
{% if argument.mainTarget %}
@testable import {{ argument.mainTarget }}
{% endif %}
{% for import in argument.testableImports %}
@testable import {{ import }}
{% endfor %}
@_spi(Internals) import SnapshotTesting
{% set voiceOverStrategies argument.voiceOverSnapshots|split:"|" %}
{% if not argument.voiceOverSnapshots or ("image" in voiceOverStrategies) %}
#if canImport(AccessibilitySnapshot) && (os(iOS) || os(tvOS))
    import AccessibilitySnapshot
#endif
{% endif %}
{% if "text" in voiceOverStrategies %}
#if os(iOS)
    import AccessibilitySnapshotParser
    import PrefireVoiceOver
#endif
#if !os(iOS)
    #warning("voiceover_snapshots lists text, which is iOS only: this platform records no VoiceOver text")
#endif
{% endif %}
{% if "image" in voiceOverStrategies %}
#if !(canImport(AccessibilitySnapshot) && (os(iOS) || os(tvOS)))
    #warning("voiceover_snapshots lists image, which needs AccessibilitySnapshot on iOS or tvOS: this target records no accessibility image")
#endif
{% endif %}

@MainActor class {PREVIEW_FILE_NAME}Tests: XCTestCase {
    private let session = PrefireSnapshotSession(
        {% if argument.simulatorDevice %}
        simulatorDevice: "{{ argument.simulatorDevice }}",
        {% endif %}
        {% if argument.simulatorOSVersion %}
        osVersion: {{ argument.simulatorOSVersion }},
        {% endif %}
        {% if argument.snapshotDevices %}
        devices: {{ argument.snapshotDevices|split:"|" }},
        {% endif %}
        {% if argument.drawHierarchyInKeyWindowDefaultEnabled %}
        drawHierarchyInKeyWindow: {{ argument.drawHierarchyInKeyWindowDefaultEnabled }},
        {% endif %}
        {% if argument.fullPageSnapshots %}
        fullPage: true,
        {% endif %}
        waitDefaults: SnapshotWaitDefaults({% if argument.snapshotWaitForIdle %}waitForIdle: {{ argument.snapshotWaitForIdle }}{% if argument.snapshotWaitTimeout %}, {% endif %}{% endif %}{% if argument.snapshotWaitTimeout %}timeout: {{ argument.snapshotWaitTimeout }}{% endif %})
    )
    {% if argument.file %}

    private var file: StaticString { .init(stringLiteral: "{{ argument.file }}") }
    {% endif %}

    // MARK: - PreviewProvider

    {% for type in types.types where type.kind != "protocol" and (type.implements.PrefireProvider or type.based.PrefireProvider or type|annotated:"PrefireProvider") %}
    func test_{{ type.name|lowerFirstLetter|replace:"_Previews", ""|replace:".", "_" }}() {
        session.prepareEnvironment()

        assertSnapshots(of: {{ type.name }}._allPreviews)
    }
    {%- if not forloop.last %}

    {% endif %}
    {% endfor %}
    {% if argument.previewsMacrosDict %}

    // MARK: - Macros

    {% for macroModel in argument.previewsMacrosDict %}
{# Written once for both kinds of preview below, indented where it is used. #}
{% set snapshotAssertion %}assertSnapshots(for: PrefireSnapshot(
    {
        {% if macroModel.properties and not macroModel.hasArguments %}PreviewWrapper{{ macroModel.componentTestName }}(){% else %}{{ macroModel.body|indent:8 }}{% endif %}
    },
    name: "{{ macroModel.displayName }}{% if macroModel.hasArguments %}-\(previewArgumentIndex + 1)-\(String(describing: previewArgument)){% endif %}",
    isScreen: {% if macroModel.isScreen == 1 %}true{% else %}false{% endif %},
    device: session.device{% if macroModel.fixedLayoutSize %},
    fixedLayoutSize: {{ macroModel.fixedLayoutSize }}{% endif %}
)){% endset %}
    func test_{{ macroModel.componentTestName }}_Preview() {
        session.prepareEnvironment()

        {% if macroModel.hasArguments %}
        for (previewArgumentIndex, previewArgument) in ({{ macroModel.arguments }}).enumerated() {
            let {{ macroModel.argumentPattern }} = previewArgument

            {{ snapshotAssertion|indent:12 }}
        }
        {% else %}
        {% if macroModel.properties %}
        struct PreviewWrapper{{ macroModel.componentTestName }}: SwiftUI.View {
            {{ macroModel.properties }}
            var body: some View {
                {{ macroModel.body|indent:12 }}
            }
        }

        {% endif %}
        {{ snapshotAssertion|indent:8 }}
        {% endif %}
    }
    {%- if not forloop.last %}

    {% endif %}
    {% endfor %}
    {% endif %}

    // MARK: - SnapshotTesting

    private func assertSnapshots(of previews: [_Preview], testName: String = #function, filePath: StaticString = #filePath, line: UInt = #line) {
        for preview in previews {
            assertSnapshots(for: session.snapshot(of: preview, testName: testName), filePath: filePath, line: line)
        }
    }

    private func assertSnapshots<Content: SwiftUI.View>(for prefireSnapshot: PrefireSnapshot<Content>, filePath: StaticString = #filePath, line: UInt = #line) {
        for failure in session.failures(of: prefireSnapshot, verify: verify) {
            XCTFail(failure, file: filePath, line: line)
        }
    }

    private func verify(_ capture: PrefireSnapshotCapture) -> String? {
        let record: SnapshotTestingConfiguration.Record? = capture.record ? .all : nil
{% set reference %}record: record,{% if argument.file %} file: self.file,{% endif %}{% endset %}

        {% if not argument.voiceOverSnapshots or ("image" in voiceOverStrategies) %}
        #if canImport(AccessibilitySnapshot) && ({% if "text" in voiceOverStrategies %}os(tvOS){% else %}os(iOS) || os(tvOS){% endif %})
        SnapshotTesting.assertSnapshot(
            of: capture.accessibilityController(),
            as: .wait(for: capture.delay, on: .accessibilityImage(showActivationPoints: .always)),
            {{ reference }}
            testName: capture.name + ".accessibility"
        )
        #endif
        {% endif %}
        {% if "text" in voiceOverStrategies %}
        #if os(iOS)
        do {
            let transcript = try capture.voiceOverTranscript(elements: Self.voiceOverElements, timeout: session.waitDefaults.timeout){% if "image" in voiceOverStrategies %} { controller in
                #if canImport(AccessibilitySnapshot)
                SnapshotTesting.assertSnapshot(
                    of: controller,
                    as: .accessibilityImage(showActivationPoints: .always),
                    {{ reference }}
                    testName: capture.name + ".accessibility"
                )
                #endif
            }{% endif %}
            if let failure = verifySnapshot(
                of: transcript,
                as: .lines,
                {{ reference }}
                testName: capture.name + ".voiceover.text"
            ) {
                return failure
            }
        } catch {
            return "\(error)"
        }
        #endif
        {% endif %}

        let comparison = SnapshotTestingConfiguration.DiffTool { reference, actual in
            PrefireSnapshotFailure.comparison(reference: reference, actual: actual)
        }
        let tool = SnapshotTestingConfiguration.current?.diffTool ?? comparison
        return withSnapshotTesting(diffTool: tool) {
            verifyImage(capture, record: record)
        }
    }

    private func verifyImage(_ capture: PrefireSnapshotCapture, record: SnapshotTestingConfiguration.Record?) -> String? {
        switch capture.comparison {
        #if os(macOS)
        case let .view(size):
            return verifySnapshot(
                of: capture.view,
                as: .wait(
                    for: capture.delay,
                    on: .image(precision: capture.precision, perceptualPrecision: capture.perceptualPrecision, size: size)
                ),
                {{ reference }}
                testName: capture.name
            )
        #else
        case let .image(image):
            return verifySnapshot(
                of: image,
                as: .image(precision: capture.precision, perceptualPrecision: capture.perceptualPrecision, scale: capture.traits.displayScale),
                {{ reference }}
                testName: capture.name
            )
        case let .view(device):
            return verifySnapshot(
                of: capture.view,
                as: .wait(
                    for: capture.delay,
                    on: .image(
                        drawHierarchyInKeyWindow: session.drawHierarchyInKeyWindow,
                        precision: capture.precision,
                        perceptualPrecision: capture.perceptualPrecision,
                        layout: device.map { .device(config: ViewImageConfig(safeArea: $0.safeArea, size: $0.size, traits: $0.traits)) } ?? .sizeThatFits,
                        traits: capture.traits
                    )
                ),
                {{ reference }}
                testName: capture.name
            )
        #endif
        }
    }
    {% if "text" in voiceOverStrategies %}

    #if os(iOS)
    /// What VoiceOver focuses in `view`, as AccessibilitySnapshot's parser finds it.
    private static func voiceOverElements(in view: UIView) -> [VoiceOverTranscript.Element] {
        let elements: [[VoiceOverTranscript.Element]] = AccessibilityHierarchyParser().parseAccessibilityHierarchy(
            in: view,
            makeElement: { element, traversalIndex, source in
                [VoiceOverTranscript.Element(
                    traversalIndex: traversalIndex,
                    source: source,
                    spokenDescription: element.description,
                    hint: element.hint,
                    customActions: element.customActions,
                    customContent: element.customContent.map {
                        .init(label: $0.label, value: $0.value, isImportant: $0.isImportant)
                    },
                    customRotors: element.customRotors.map {
                        .init(name: $0.name, resultCount: $0.resultMarkers.count)
                    },
                    language: element.accessibilityLanguage
                )]
            },
            makeContainer: { _, children, _ in Array(children.joined()) }
        )
        return Array(elements.joined())
    }
    #endif
    {% endif %}
}
"""#
}
