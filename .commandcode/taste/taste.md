# Taste (Continuously Learned by [CommandCode][cmd])

[cmd]: https://commandcode.ai/

# architecture
- Centralize shared logic in ProfileKit rather than duplicating across CLI/UI targets. When a feature spans targets (e.g., launch), add the method to ProfileManager and have all targets call it. Confidence: 0.80
- When adding a constructor parameter to ProfileManager, update all existing call sites (CLI + tests) so the package still builds and existing tests stay green. Confidence: 0.72

# testing
- When a method triggers external side effects (e.g., launching a GUI app via Process), inject a closure/typealias seam so unit tests can substitute a spy instead of spawning real processes during `swift test`. Confidence: 0.70

# workflow
- In implementation plans, clearly split work into: unit-testable (TDD) and manual-only verification steps. Flag manual steps explicitly in the plan. Confidence: 0.70
- Write specs to docs/superpowers/specs/ and implementation plans to docs/superpowers/plans/. Confidence: 0.60

# macos
- Locally-built SwiftPM binaries are ad-hoc signed on Apple Silicon and carry no quarantine xattr, so `open` works without Gatekeeper prompts. The "right-click → Open" dance is only needed as a fallback if macOS actually complains. Confidence: 0.70

