"""Call the existing bounded, hash-pinned recovery implementation, not a launcher."""
import argparse
import json
import sys
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("manifest", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--receipt", required=True, type=Path)
    args = parser.parse_args()
    private_tools = Path(__file__).resolve().parents[1] / "native-client-0.5.0" / "private-package"
    sys.path.insert(0, str(private_tools))
    from fetch_code_prefix import fetch_code_prefix
    from fetch_inputs import fallback

    try:
        result = fetch_code_prefix(args.manifest, args.output)
    except Exception as prefix_error:
        # Reuse the project's existing mirror validation. A RAR archive is a
        # different packaging: every selected native-file hash must still match.
        original = json.loads(args.manifest.read_text())
        original["files"] = [f for f in original["files"] if f["path"].lower().endswith((".exe", ".dll"))]
        selected = args.output.parent / "native-input-selection.json"
        selected.write_text(json.dumps(original))
        try:
            result = fallback(selected, args.output)
            result["originalZipArchiveHashClaimed"] = False
        except Exception as mirror_error:
            # No raw exception URL, credential or archive contents enter CI logs.
            result = {"recovered": False, "prefixErrorType": type(prefix_error).__name__, "mirrorErrorType": type(mirror_error).__name__, "executed": False}
            args.receipt.write_text(json.dumps(result, indent=2) + "\n")
            print(json.dumps(result))
            return 1
    result["recovered"] = True
    args.receipt.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps({key: value for key, value in result.items() if key != "omittedNonCodeFiles"}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
