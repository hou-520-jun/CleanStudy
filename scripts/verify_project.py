import os
import plistlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def check_required_files(errors: list[str]) -> None:
    required = [
        "project.yml",
        ".github/workflows/ios-build.yml",
        "README.md",
        "docs/product-blueprint.md",
        "CleanStudy/Info.plist",
        "CleanStudy/CleanStudy.entitlements",
        "CleanStudy/CleanStudyApp.swift",
        "CleanStudy/Assets.xcassets/Contents.json",
        "CleanStudy/Assets.xcassets/AppIcon.appiconset/Contents.json",
        "CleanStudy/Assets.xcassets/AccentColor.colorset/Contents.json",
        "CleanStudyShareExtension/Info.plist",
        "CleanStudyShareExtension/CleanStudyShareExtension.entitlements",
        "CleanStudyShareExtension/ShareViewController.swift",
        "CleanStudyCore/Models/StudyModels.swift",
        "CleanStudyCore/Models/ContentRecognitionModels.swift",
        "CleanStudyCore/Models/AIConnectorModels.swift",
        "CleanStudyCore/Services/ParagraphMerger.swift",
        "CleanStudyCore/Services/VisionOCRService.swift",
        "CleanStudyCore/Services/TranslationService.swift",
        "CleanStudyCore/Services/AIAssistantService.swift",
        "CleanStudyCore/Services/ContentRecognitionService.swift",
        "CleanStudyCore/Services/AIConnectorRegistry.swift",
        "CleanStudyCore/Storage/AppGroupConfig.swift",
        "CleanStudyCore/Storage/AppGroupInbox.swift",
        "CleanStudyCore/Storage/HistoryStore.swift",
        "CleanStudyCore/Storage/KeychainStore.swift",
        "CleanStudyCore/Storage/SettingsStore.swift",
        "CleanStudyTests/ParagraphMergerTests.swift",
        "CleanStudyTests/HistoryStoreTests.swift",
        "CleanStudyTests/AppGroupInboxTests.swift",
        "CleanStudyTests/AIAssistantTests.swift",
        "CleanStudyTests/TaskContextTests.swift",
        "CleanStudyTests/ContentRecognitionTests.swift",
        "CleanStudyTests/AIConnectorTests.swift",
    ]
    for rel in required:
        if not (ROOT / rel).is_file():
            errors.append(f"Missing required file: {rel}")


def check_plists(errors: list[str]) -> None:
    app_plist_path = ROOT / "CleanStudy/Info.plist"
    ext_plist_path = ROOT / "CleanStudyShareExtension/Info.plist"
    app_ent_path = ROOT / "CleanStudy/CleanStudy.entitlements"
    ext_ent_path = ROOT / "CleanStudyShareExtension/CleanStudyShareExtension.entitlements"

    with open(app_plist_path, "rb") as f:
        app_plist = plistlib.load(f)
    schemes = []
    for item in app_plist.get("CFBundleURLTypes", []):
        schemes.extend(item.get("CFBundleURLSchemes", []))
    if "cleanstudy" not in schemes:
        errors.append("CleanStudy/Info.plist missing 'cleanstudy' URL scheme")

    with open(ext_plist_path, "rb") as f:
        ext_plist = plistlib.load(f)
    ns_ext = ext_plist.get("NSExtension", {})
    if "NSExtensionMainStoryboard" in ns_ext:
        errors.append("CleanStudyShareExtension/Info.plist must not contain NSExtensionMainStoryboard")
    if ns_ext.get("NSExtensionPrincipalClass") != "$(PRODUCT_MODULE_NAME).ShareViewController":
        errors.append("CleanStudyShareExtension/Info.plist has unexpected NSExtensionPrincipalClass")

    with open(app_ent_path, "rb") as f:
        app_ent = plistlib.load(f)
    with open(ext_ent_path, "rb") as f:
        ext_ent = plistlib.load(f)

    app_groups = app_ent.get("com.apple.security.application-groups", [])
    ext_groups = ext_ent.get("com.apple.security.application-groups", [])
    if "group.com.cleanstudy.shared" not in app_groups:
        errors.append("App entitlements missing group.com.cleanstudy.shared")
    if app_groups != ext_groups:
        errors.append("App and ShareExtension App Group entitlements do not match")


def check_swift_files(errors: list[str]) -> list[Path]:
    swift_files = sorted(ROOT.rglob("*.swift"))
    secret_patterns = [
        re.compile(r"sk-[A-Za-z0-9]{20,}"),
        re.compile(r"AIza[0-9A-Za-z\-_]{30,}"),
    ]

    for path in swift_files:
        text = path.read_text(encoding="utf-8")
        for pat in secret_patterns:
            if pat.search(text):
                errors.append(f"Potential hardcoded secret in {path.relative_to(ROOT)}")

        # Basic delimiter balance check ignoring string literals and comments
        balance_err = check_delimiters(text)
        if balance_err:
            errors.append(f"{path.relative_to(ROOT)}: {balance_err}")

    return swift_files


def check_delimiters(source: str) -> str | None:
    pairs = {"(": ")", "[": "]", "{": "}"}
    closing = {v: k for k, v in pairs.items()}
    stack: list[tuple[str, int]] = []
    i = 0
    n = len(source)
    line = 1
    in_line_comment = False
    block_comment_depth = 0
    in_string = False
    in_multiline_string = False

    while i < n:
        ch = source[i]
        nxt = source[i + 1] if i + 1 < n else ""

        if ch == "\n":
            line += 1
            in_line_comment = False
            i += 1
            continue

        if in_line_comment:
            i += 1
            continue

        if block_comment_depth > 0:
            if ch == "/" and nxt == "*":
                block_comment_depth += 1
                i += 2
                continue
            if ch == "*" and nxt == "/":
                block_comment_depth -= 1
                i += 2
                continue
            i += 1
            continue

        if in_multiline_string:
            if source[i : i + 3] == '"""':
                in_multiline_string = False
                i += 3
                continue
            if ch == "\\" and nxt:
                i += 2
                continue
            i += 1
            continue

        if in_string:
            if ch == "\\":
                i += 2
                continue
            if ch == '"':
                in_string = False
            i += 1
            continue

        if ch == "/" and nxt == "/":
            in_line_comment = True
            i += 2
            continue
        if ch == "/" and nxt == "*":
            block_comment_depth = 1
            i += 2
            continue
        if source[i : i + 3] == '"""':
            in_multiline_string = True
            i += 3
            continue
        if ch == '"':
            in_string = True
            i += 1
            continue

        if ch in pairs:
            stack.append((ch, line))
        elif ch in closing:
            if not stack or stack[-1][0] != closing[ch]:
                return f"Unmatched '{ch}' at line {line}"
            stack.pop()

        i += 1

    if stack:
        open_ch, open_line = stack[-1]
        return f"Unclosed '{open_ch}' opened at line {open_line}"
    return None


def main() -> int:
    errors: list[str] = []
    check_required_files(errors)
    check_plists(errors)
    swift_files = check_swift_files(errors)

    print(f"Checked {len(swift_files)} Swift files, plists, entitlements, and project layout.")
    if errors:
        print("VERIFICATION FAILED:")
        for err in errors:
            print(f"  - {err}")
        return 1

    print("VERIFICATION PASSED: All static checks succeeded.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
