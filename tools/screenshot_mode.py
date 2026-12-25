"""Prepares a throwaway copy of the app's source for App Store screenshots (ios-build.yml only).

Never commit what this changes. It edits the checked-out Swift files so that the pictures:
- show "Human player" instead of the human player's name (and so no photo), and
- skip iCloud, which an unsigned simulator build can't open without crashing.
"""
import pathlib
import sys

APP = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "ios/TradingGame")


def swap(name, old, new, count=1):
    path = APP / name
    text = path.read_text(encoding="utf-8")
    if text.count(old) != count:
        sys.exit(f"{name}: expected {count} of {old!r}, found {text.count(old)}")
    path.write_text(text.replace(old, new), encoding="utf-8")


swap("GameFeed.swift", "            return .success(data)\n        } catch {",
     "            let text = String(decoding: data, as: UTF8.self)\n"
     "                .replacingOccurrences(of: \"Richard\", with: \"Human player\")\n"
     "            return .success(Data(text.utf8))\n        } catch {")
NO_ICLOUD = "        if Bool(true) { throw CancellationError() }  // screenshots: no iCloud\n"
ME = "        let me = try await CKContainer(identifier: InstantAlerts.containerID).userRecordID()\n"
swap("RulesTab.swift", ME, NO_ICLOUD + ME)
swap("ScoreboardTab.swift", ME, NO_ICLOUD + ME)
QUERY = '        let query = CKQuery(recordType: "Vote", predicate: NSPredicate(format: "round == %d", round))\n'
swap("ScoreboardTab.swift", QUERY, NO_ICLOUD + QUERY)
print("Screenshot mode applied to", APP)
