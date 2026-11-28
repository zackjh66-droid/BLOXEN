"""Bounded exact-build service authorities; no code execution or TLS bypass."""
from pathlib import Path
import hashlib
import json
import re
import pefile

INPUT_SHA256 = '95196e6a0e5ab1e23a15dabfe60c0948825adf1b93cb58d87b10655efb037f92'
TARGET = 'hollowwake.jihnjohn10.chatgpt.site'
OBSERVED_ACCOUNT_HOSTS = {
    'account-public-service-prod03.ol.epicgames.com',
    'account-public-service-prod.ak.epicgames.com',
}
HOST = re.compile(r'(?:account|fortnite)-public-service-[a-z0-9-]+\.(?:ol|ak)\.epicgames\.com', re.I)
LEGACY = re.compile(r'(?:account|fortnite)-public-service-[a-z0-9-]+\.ol\.epicgames\.com', re.I)
URL = re.compile(r'https://(?P<host>(?:account|fortnite)-public-service-[a-z0-9-]+\.(?:ol|ak)\.epicgames\.com)(?P<port>:443)?(?P<tail>(?:[/?#].*)?)\Z', re.I)


def rewrite_literal(text):
    if HOST.fullmatch(text):
        return TARGET, text.lower(), 'bare-host'
    match = URL.fullmatch(text)
    if match:
        # Replace the authority only. Keep HTTPS, explicit port, path, query,
        # fragment and formatting placeholders; never insert a NUL into a path.
        start, end = match.span('host')
        return text[:start] + TARGET + text[end:], match['host'].lower(), 'https-url'
    return None


def patch(path, expected_sha256=INPUT_SHA256):
    path = Path(path)
    data = path.read_bytes()
    if hashlib.sha256(data).hexdigest() != expected_sha256:
        raise ValueError('Unexpected exact converted client; no host patch applied')
    pe = pefile.PE(data=data, fast_load=True)
    output, changes, observed = bytearray(data), [], set()
    legacy, legacy_accounts = 0, 0
    try:
        if pe.FILE_HEADER.Machine != 0x8664:
            raise ValueError('x64 client required')
        for encoding, pattern, terminator in [
            ('utf-16-le', rb'(?:[\x20-\x7e]\x00){12,}\x00\x00', b'\0\0'),
            ('ascii', rb'[\x20-\x7e]{12,}\x00', b'\0'),
        ]:
            for match in re.finditer(pattern, data):
                text = match.group()[:-len(terminator)].decode(encoding)
                rewritten = rewrite_literal(text)
                if rewritten is None:
                    continue
                replacement, host, kind = rewritten
                start, end = match.span()
                section = next((s for s in pe.sections if s.PointerToRawData <= start
                                and end <= s.PointerToRawData + s.SizeOfRawData), None)
                if section is None or section.Characteristics & 0x20000000:
                    raise ValueError('Service authority is not bounded nonexecutable data: ' + host)
                encoded = replacement.encode(encoding) + terminator
                if len(encoded) > end-start:
                    raise ValueError('Rewritten complete service literal exceeds allocation')
                changed = encoded.ljust(end-start, b'\0')
                output[start:end] = changed
                if encoding == 'utf-16-le' and kind == 'bare-host' and LEGACY.fullmatch(text):
                    legacy += 1
                    legacy_accounts += host.startswith('account-')
                observed.add(host)
                changes.append({
                    'host': host, 'fileOffset': start, 'rva': pe.get_rva_from_offset(start),
                    'originalBytes': end-start, 'encoding': encoding, 'kind': kind,
                    'targetHost': TARGET,
                    'originalLiteralSha256': hashlib.sha256(data[start:end]).hexdigest(),
                    'replacementLiteralSha256': hashlib.sha256(changed).hexdigest(),
                })
        # Preserve the established inventory and explicitly require the actual
        # failing OAuth origins. A host assembled from PAK/config data will fail
        # here instead of receiving an unsupported claim of working redirection.
        if legacy != 27 or legacy_accounts != 2:
            raise ValueError('Exact legacy service inventory differs: total=%d account=%d' % (legacy, legacy_accounts))
        missing = sorted(OBSERVED_ACCOUNT_HOSTS-observed)
        if missing:
            raise ValueError('Observed OAuth origins absent from static literals; native URL/config integration required: ' + ', '.join(missing))
        if len(output) != len(data):
            raise ValueError('Service rewrite changed native image length')
        path.write_bytes(output)
        return {
            'inputSha256': expected_sha256, 'outputSha256': hashlib.sha256(output).hexdigest(),
            'targetOrigin': 'https://' + TARGET, 'changes': changes,
            'legacyBareUtf16Literals': legacy, 'observedAccountOriginsPatched': sorted(OBSERVED_ACCOUNT_HOSTS),
            'instructionsChanged': False, 'tlsValidationDisabled': False, 'urlPathsPreserved': True,
            'executed': False, 'nativeClientLoginTested': False,
            'scope': 'Static authority rewrite only; requires private inventory and actual client login tests',
        }
    finally:
        pe.close()


if __name__ == '__main__':
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument('image')
    parser.add_argument('report')
    args = parser.parse_args()
    result = patch(args.image)
    Path(args.report).write_text(json.dumps(result, indent=2))
    print(json.dumps({'patchedLiterals': len(result['changes']), 'sha256': result['outputSha256'], 'executed': False}))
