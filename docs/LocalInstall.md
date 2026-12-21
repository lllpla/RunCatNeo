# Replacing a local RunCat Neo build

An existing installation keeps user-selected JSON files in security-scoped bookmarks
and prefs in its current macOS preferences domain. Keep the bundle ID, sandbox
mode and effective entitlements when replacing a local app. A build signed with
different sandbox entitlements can launch normally while showing a different
set of preferences and failing to read custom sources.

Before replacing it, compare the installed and staged application:
`codesign -d --entitlements - --xml /path/to/RunCatNeo.app`.
Compare decoded entitlements and the bundle IDs; staging must pass
`codesign --verify --deep --strict`. Stop if the replacement would change
sandbox mode; use the matching local profile, not a preference copy.
After launch, check that existing custom metrics load. RunCat logs
`Custom metric source loaded` in the `CustomMetrics` category, without
including metric values, names or paths.

For native collector tests: `swift test --package-path LocalPackage/Vendor/SystemInfoKit`.
