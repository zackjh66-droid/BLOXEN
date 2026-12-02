"""Verify final MSIX bytes, not prepared intermediates. Never loads a game image.
Windows SignTool chain/policy verification remains mandatory in Build.ps1.
This audit does not establish how Xbox deployed those bytes or permit launch
when the console's OS integrity verdict is false.
"""
import argparse
import base64
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import xml.etree.ElementTree as ET
import zipfile

import signify.asn1.ctl  # Registers Authenticode and CTL ASN.1 content types.
from asn1crypto.cms import ContentInfo
from cryptography import x509
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa
from signify.authenticode.signed_file.pe import SignedPEFile


def require(value, operation):
    if not value:
        raise ValueError(operation)


def signed_content(raw, expected_certificate):
    signed = ContentInfo.load(raw, strict=True)
    require(signed['content_type'].native == 'signed_data', 'PKCS7 content type')
    signed = signed['content']
    require(len(signed['certificates']) == 1, 'exact development signer certificate')
    certificate = signed['certificates'][0].chosen.dump()
    require(certificate == expected_certificate, 'signer differs from build certificate')
    key = x509.load_der_x509_certificate(certificate).public_key()
    require(isinstance(key, rsa.RSAPublicKey) and key.key_size >= 2048, 'RSA signing key')
    require(len(signed['signer_infos']) == 1, 'single package signer')
    signer = signed['signer_infos'][0]
    require(signer['digest_algorithm']['algorithm'].native == 'sha256', 'SHA256 signer')
    require(signer['signature_algorithm']['algorithm'].native == 'rsassa_pkcs1v15', 'RSA signature algorithm')
    attributes = signer['signed_attrs']
    key.verify(signer['signature'].native, attributes.untag().dump(), padding.PKCS1v15(), hashes.SHA256())
    digests = [a['values'][0].native for a in attributes if a['type'].native == 'message_digest']
    types = [a['values'][0].native for a in attributes if a['type'].native == 'content_type']
    content = signed['encap_content_info']['content']
    require(len(digests) == 1 and hashlib.sha256(content.contents).digest() == digests[0], 'signed content digest')
    require(types == [signed['encap_content_info']['content_type'].native], 'signed content-type binding')
    return content.native


def audit(package, certificate):
    expected_certificate = certificate.read_bytes()
    with zipfile.ZipFile(package) as archive:
        paths = set()
        for entry in archive.infolist():
            name = entry.filename.replace('\\', '/')
            require(name == entry.filename and not name.startswith('/') and ':' not in name
                    and '..' not in PurePosixPath(name).parts, 'unsafe package path')
            require(name.casefold() not in paths, 'duplicate package path')
            paths.add(name.casefold())
        signature = archive.read('AppxSignature.p7x')
        require(signature[:4] == b'PKCX', 'APPX signature magic')
        content = signed_content(signature[4:], expected_certificate)
        digest = content['message_digest']
        require(digest['digest_algorithm']['algorithm'] == 'sha256', 'APPX digest algorithm')
        vector = digest['digest']
        require(vector[:4] == b'APPX' and len(vector) == 184, 'APPX footprint vector')
        roots = {vector[i:i+4]: vector[i+4:i+36] for i in range(4, len(vector), 36)}
        require(set(roots) == {b'AXPC', b'AXCD', b'AXCT', b'AXBM', b'AXCI'}, 'APPX footprint tags')
        footprints = {}
        for tag, name in [(b'AXCT', '[Content_Types].xml'), (b'AXBM', 'AppxBlockMap.xml'), (b'AXCI', 'AppxMetadata/CodeIntegrity.cat')]:
            actual = hashlib.sha256(archive.read(name)).digest()
            require(actual == roots[tag], 'signed footprint digest: ' + name)
            footprints[name] = actual.hex()
        catalog = signed_content(archive.read('AppxMetadata/CodeIntegrity.cat'), expected_certificate)
        members = {r['subject_identifier'] for r in catalog['trusted_subjects']}
        code_files = 0
        for entry in archive.infolist():
            if not entry.filename.lower().endswith(('.exe', '.dll')):
                continue
            raw = archive.read(entry)
            pe = SignedPEFile(io.BytesIO(raw))
            auth = pe.get_fingerprints(hashlib.sha256)
            require(auth['sha256'] in members, 'code-integrity membership: ' + entry.filename)
            code_files += 1
        require(code_files > 0, 'no executable package payload')
        root = ET.fromstring(archive.read('AppxBlockMap.xml'))
        ns = '{http://schemas.microsoft.com/appx/2010/blockmap}'
        require(root.tag == ns + 'BlockMap' and root.attrib['HashMethod'] == 'http://www.w3.org/2001/04/xmlenc#sha256', 'block-map algorithm')
        payload_paths = set()
        blocks = 0
        for record in root.findall(ns + 'File'):
            name = record.attrib['Name'].replace('\\', '/')
            require(name.casefold() not in payload_paths, 'duplicate block-map file')
            payload_paths.add(name.casefold())
            raw = archive.read(name)
            require(len(raw) == int(record.attrib['Size']), 'payload size: ' + name)
            records = record.findall(ns + 'Block')
            require(len(records) == (len(raw) + 65535) // 65536, 'payload block count: ' + name)
            for i, block in enumerate(records):
                expected = base64.b64decode(block.attrib['Hash'], validate=True)
                require(len(expected) == 32 and hashlib.sha256(raw[i*65536:(i+1)*65536]).digest() == expected, 'payload block hash: ' + name)
                blocks += 1
        excluded = {'appxsignature.p7x', 'appxblockmap.xml', 'appxmetadata/codeintegrity.cat', '[content_types].xml'}
        require(paths - excluded == payload_paths, 'block map does not cover exact payload')
        return {'result': 'PASS final signed metadata, catalog membership and payload hashes',
                'codeImagesChecked': code_files, 'catalogMembers': len(members),
                'payloadFilesChecked': len(payload_paths), 'payloadBlocksChecked': blocks,
                'signedFootprints': footprints, 'xboxDeploymentVerified': False,
                'chainTrust': 'Separate Windows SignTool /pa verification is required'}


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('package', type=Path)
    parser.add_argument('certificate', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    result = audit(args.package, args.certificate)
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result))
