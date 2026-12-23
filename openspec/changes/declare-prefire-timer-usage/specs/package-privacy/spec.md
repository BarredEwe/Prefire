## ADDED Requirements

### Requirement: Declare timer access in SDK resources
Each Swift library target that uses systemUptime for local waits SHALL bundle a PrivacyInfo.xcprivacy declaring NSPrivacyAccessedAPICategorySystemBootTime with reason 35F9.1.

#### Scenario: An app links Prefire
- **WHEN** a client builds the Prefire library
- **THEN** its resource bundle includes the timer declaration independently of the VoiceOver library

#### Scenario: A test target includes VoiceOver support
- **WHEN** a client builds PrefireVoiceOver
- **THEN** that target includes its own timer declaration
