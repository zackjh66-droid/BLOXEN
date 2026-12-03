"""Translate only the exact dump's non-Windows certificate-directory encoding.

These three pinned files declare out-of-file, high-bit sizes in directory 4.
Those entries cannot describe a Windows WIN_CERTIFICATE table. Windows SignTool
rejects the package with ERROR_BAD_EXE_FORMAT. Preserve the original values in
the signed conversion report; do not disable a verifier, forge a certificate,
touch executable sections or claim that Xbox loader semantics are established.
"""
from array import array
import hashlib
import struct
import sys
import pefile

INPUTS={
 '5f1e458509f3eda496c5d8caa9b963702423e8a86418ca1776f7ee4e84472a80':(8225792,2147606048),
 '9d2c7f4adf178a2d2d38c446d827a44a41fbd7b92f0481c4144120873b8694b6':(60928,2147483648),
 '2cc753e4fdfcde309de81edd87e4bd24a4b49f74ac6d38fb42d51adfb4a91bd9':(1897472,2147487456),
}

def checksum(data,offset):
    data[offset:offset+4]=b'\0'*4
    words=array('H',data+(b'\0' if len(data)%2 else b''))
    if sys.byteorder!='little':words.byteswap()
    total=sum(words)
    while total>>16:total=(total&65535)+(total>>16)
    value=(total+len(data))&0xffffffff
    struct.pack_into('<I',data,offset,value)
    return value

def normalize(raw):
    sha=hashlib.sha256(raw).hexdigest()
    if sha not in INPUTS:raise ValueError('Unrecognized native image; no generic signature removal permitted')
    image=pefile.PE(data=raw,fast_load=True)
    security=image.OPTIONAL_HEADER.DATA_DIRECTORY[4]
    expected=INPUTS[sha]
    if (security.VirtualAddress,security.Size)!=expected or not security.Size&0x80000000 or security.VirtualAddress+security.Size<=len(raw):
        raise ValueError('Pinned non-Windows native directory does not match; valid certificates must never be cleared')
    at=security.get_file_offset();out=bytearray(raw);out[at:at+8]=b'\0'*8
    check_at=image.OPTIONAL_HEADER.get_field_absolute_offset('CheckSum')
    value=checksum(out,check_at)
    for section in image.sections:
        begin,end=section.PointerToRawData,section.PointerToRawData+section.SizeOfRawData
        if out[begin:end]!=raw[begin:end]:raise ValueError('Format conversion altered a section')
    record=dict(originalSha256=sha,originalDirectoryOffset=at,
        originalDirectoryAddress=security.VirtualAddress,originalDirectorySize=security.Size,
        windowsCertificateRangeWasValid=False,windowsCertificateDirectory=[0,0],
        originalChecksum=image.OPTIONAL_HEADER.CheckSum,checksumOffset=check_at,checksum=value,
        executableSectionsChanged=False,entryOrTlsChanged=False,
        originalXboxMetadataSemanticsVerified=False,windowsTrustVerificationDisabled=False)
    return out,record
