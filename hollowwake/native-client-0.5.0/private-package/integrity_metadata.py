"""Regenerate 6.21 image-integrity DATA after the intentional EXE/DLL conversion.

The original guard, its inputs/ranges, relocation normalization, comparisons and
failure branches remain executable and unchanged. This does not report startup
success. The signed package and its SHA-256 inventory still cover the full file.
"""
import array
import bisect
import functools
import hashlib
import operator
import struct
from pathlib import Path

import pefile

SOURCE_CHECKSUM = 0x99F4A301
CHECKSUM_RVA = 0x136417A
RANGES_RVA = 0x5FAEE46
RANGES_END = 0x600D48C
RELOCATIONS_RVA = 0x60484C6
RELOCATIONS_END = 0x6068B46
PREFERRED_BASE = 0x140000000
ORIGINAL_IMAGE_BYTES = 0x6314000
SEED = 0xFE4D45EA


def _fold(data):
    """The original reverse DWORD XOR loop followed by its prefix-byte loop."""
    prefix = len(data) % 4
    words = array.array('I', data[prefix:])
    if __import__('sys').byteorder != 'little':
        words.byteswap()
    return functools.reduce(operator.xor, words, int.from_bytes(data[:prefix], 'little'))


def _layout(raw):
    pe = pefile.PE(data=raw, fast_load=True)
    if (pe.FILE_HEADER.Machine != 0x8664 or pe.OPTIONAL_HEADER.ImageBase != PREFERRED_BASE
            or pe.OPTIONAL_HEADER.SizeOfImage < ORIGINAL_IMAGE_BYTES):
        raise ValueError('Exact 6.21 native image layout required')
    image = pe.get_memory_mapped_image()
    if len(image) < ORIGINAL_IMAGE_BYTES:
        raise ValueError('Incomplete mapped image')
    position, end, regions = RANGES_RVA, 0, []

    def number():
        nonlocal position
        value = 0
        for shift in range(0, 35, 7):
            if position >= RANGES_END:
                raise ValueError('Truncated integrity range table')
            part = image[position]
            position += 1
            if shift == 28 and part & 0xF0:
                raise ValueError('Integrity range ULEB32 overflow')
            value |= (part & 127) << shift
            if not part & 128:
                return value
        raise ValueError('Unterminated integrity range value')

    for _ in range(160000):
        start = (end + number()) & 0xFFFFFFFF
        if start == 0xFFFFFFFF:
            break
        length = number()
        if start < end or not 0 < length <= ORIGINAL_IMAGE_BYTES - start:
            raise ValueError('Invalid protected image range')
        regions.append((start, length))
        end = start + length
    else:
        raise ValueError('Missing integrity range sentinel')
    if position != RANGES_END or len(regions) != 159394:
        raise ValueError('Original integrity range inventory differs')
    relocations = []
    for position in range(RELOCATIONS_RVA, RELOCATIONS_END, 8):
        rva, mask = struct.unpack_from('<II', image, position)
        if mask != 0xFFFFFFFF or rva >= ORIGINAL_IMAGE_BYTES - 8 or (relocations and rva < relocations[-1] + 8):
            raise ValueError('Original normalized-pointer inventory differs')
        pointer = struct.unpack_from('<Q', image, rva)[0]
        if not PREFERRED_BASE <= pointer < PREFERRED_BASE + ORIGINAL_IMAGE_BYTES:
            raise ValueError('Pointer is not a normalized current-image relocation')
        relocations.append(rva)
    if len(relocations) != 16592 or image[RELOCATIONS_END:RELOCATIONS_END+8] != b'\xff'*8:
        raise ValueError('Missing original relocation sentinel')
    if any(start <= CHECKSUM_RVA < start + length for start, length in regions):
        raise ValueError('Checksum DATA unexpectedly belongs to its own protected input')
    return pe, image, regions, relocations


def calculate(raw):
    """Reproduce the actual guard's protected-region and normalized-pointer XOR."""
    pe, image, regions, relocations = _layout(raw)
    return _calculate_image(image, regions, relocations)


def _calculate_image(image, regions, relocations, loader_delta=0):
    result, overlaps = SEED, 0
    for start, length in regions:
        end, cursor = start + length, start
        index = bisect.bisect_left(relocations, max(0, start - 7))
        while index < len(relocations) and relocations[index] < end:
            rva = relocations[index]
            if rva < start or rva + 8 > end:
                raise ValueError('Normalized pointer straddles protected ranges')
            if rva > cursor:
                result ^= _fold(image[cursor:rva])
            cursor = rva + 8
            overlaps += 1
            index += 1
        if cursor < end:
            result ^= _fold(image[cursor:end])
    if overlaps != len(relocations):
        raise ValueError('Normalized-pointer coverage differs')
    # Disk pointers have already been normalized back to the preferred base by
    # the existing verified initialization preparer. At execution the original
    # guard subtracts the current loader delta before performing this same XOR.
    for rva in relocations:
        pointer = (struct.unpack_from('<Q', image, rva)[0] - loader_delta) & ((1 << 64) - 1)
        result ^= _fold(struct.pack('<Q', pointer))
    return result


def describe(original, prepared, expected_source_sha, updated):
    if hashlib.sha256(original).hexdigest() != expected_source_sha:
        raise ValueError('Initialized integrity source SHA-256 differs')
    source_pe, source_image, source_regions, source_relocations = _layout(original)
    target_pe, target_image, target_regions, target_relocations = _layout(prepared)
    if (source_regions != target_regions or source_relocations != target_relocations
            or source_image[RANGES_RVA:RANGES_END] != target_image[RANGES_RVA:RANGES_END]
            or source_image[RELOCATIONS_RVA:RELOCATIONS_END+8] != target_image[RELOCATIONS_RVA:RELOCATIONS_END+8]):
        raise ValueError('Original guard input inventories changed')
    if source_pe.FILE_HEADER.Characteristics != 0x22 or target_pe.FILE_HEADER.Characteristics != 0x2022:
        raise ValueError('Expected explicit EXE to DLL conversion required')
    if struct.unpack_from('<I', source_image, CHECKSUM_RVA)[0] != SOURCE_CHECKSUM or calculate(original) != SOURCE_CHECKSUM:
        raise ValueError('Canonical original integrity check does not pass')
    checksum = calculate(prepared)
    if checksum != 0xB9F4A301:
        raise ValueError('Converted integrity inputs differ from the measured native candidate')
    expected_word = checksum if updated else SOURCE_CHECKSUM
    if struct.unpack_from('<I', target_image, CHECKSUM_RVA)[0] != expected_word:
        raise ValueError('Prepared integrity DATA differs from calculated image checksum')
    return {'format': 'HollowwakePortedIntegrity1', 'initializedInputSha256': expected_source_sha,
            'checksumMetadataRva': CHECKSUM_RVA, 'bytes': 4,
            'originalChecksum': SOURCE_CHECKSUM, 'convertedChecksum': checksum,
            'protectedRanges': len(source_regions), 'normalizedPointers': len(source_relocations),
            'originalGuardInstructionsChanged': False, 'failureBranchesChanged': False,
            'imageDllFlagHidden': False, 'checksumMetadataRegenerated': bool(updated),
            'executionEstablished': False, 'xboxTested': False}


def regenerate(original, prepared_path, expected_source_sha):
    path = Path(prepared_path)
    raw = path.read_bytes()
    describe(original, raw, expected_source_sha, updated=False)
    pe = pefile.PE(data=raw, fast_load=True)
    offset = pe.get_offset_from_rva(CHECKSUM_RVA)
    changed = bytearray(raw)
    struct.pack_into('<I', changed, offset, calculate(raw))
    receipt = describe(original, changed, expected_source_sha, updated=True)
    path.write_bytes(changed)
    return receipt
