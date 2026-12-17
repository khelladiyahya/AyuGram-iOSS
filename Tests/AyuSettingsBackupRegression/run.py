import os
import subprocess
import tempfile
from pathlib import Path

suite = Path(__file__).resolve().parent
sources = suite.parents[1] / "Swiftgram" / "SGSimpleSettings" / "Sources"


def section(filename, start, end):
    text = (sources / filename).read_text()
    first = text.index(start)
    return text[first:text.index(end, first)]


source = "\n".join([
    "import Foundation",
    "#if os(Linux)",
    "extension URL { func startAccessingSecurityScopedResource() -> Bool { false }; func stopAccessingSecurityScopedResource() {} }",
    "#endif",
    'let testDomain = "Ayu.Settings.Test." + UUID().uuidString',
    'let APP_GROUP_IDENTIFIER = testDomain + ".group"',
    'let testDefaults = UserDefaults(suiteName: testDomain)!',
    'let sandbox = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)',
    'let support = sandbox.appendingPathComponent("Support", isDirectory: true)',
    'enum AyuGramSettings { static let didChange = Notification.Name("AyuGram.Test") }',
    "enum AyuGramTabBarLayout { static func reloadFromStore() {} }",
    "enum SGSimpleSettings {",
    section("SimpleSettings.swift", "    public enum Keys:", "    @UserDefault(key: Keys.hidePhoneInSettings"),
    "}",
    "enum AyuBadgeStore {",
    section("AyuGramBadgeStudio.swift", "    public static func isValidId(", "    public func badgeDirectory("),
    "}",
    section("AyuGramSending.swift", "public struct AyuSendingRule:", "public struct AyuSendingEntity:"),
    (sources / "AyuGramPersonalization.swift").read_text(),
    (sources / "AyuGramNotificationRules.swift").read_text(),
    (sources / "AyuGramSettingsBackup.swift").read_text(),
]).replace("FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first", "Optional(support)") \
  .replace("FileManager.default.temporaryDirectory", "sandbox") \
  .replace("UserDefaults.standard", "testDefaults") \
  .replace("storedValues(.standard, domain: Bundle.main.bundleIdentifier", "storedValues(testDefaults, domain: testDomain")

with tempfile.TemporaryDirectory(prefix="ayu-backup-") as work:
    swift = Path(work) / "main.swift"
    swift.write_text(source + "\n" + (suite / "Backup.swift").read_text())
    real_sandbox = Path(work) / "sandbox"
    real_sandbox.mkdir()
    alias = Path(work) / "sandbox-alias"
    alias.symlink_to(real_sandbox, target_is_directory=True)
    subprocess.run([os.environ.get("SWIFT", "swift"), "-warnings-as-errors", "-module-cache-path",
                    str(Path(work) / "modules"), str(swift), str(alias)], check=True,
                   env={**os.environ, "HOME": work, "XDG_CONFIG_HOME": work, "TMPDIR": work})
