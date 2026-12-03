"""Minimal Mach-O headers for release validation tests on any host."""

import struct

CPUS = {'arm64': (0x0100000C, 0), 'x86_64': (0x01000007, 3), 'x86_64h': (0x01000007, 8)}


def macho_slice(arch):
    return struct.pack('<8I', 0xFEEDFACF, *CPUS[arch], 2, 0, 0, 0, 0)


def universal_macho(architectures=('x86_64', 'arm64'), *, fat64=False):
    magic = 0xCAFEBABF if fat64 else 0xCAFEBABE
    binary = bytearray(struct.pack('>II', magic, len(architectures)))
    slices = [(0x100 * (index + 1), macho_slice(arch)) for index, arch in enumerate(architectures)]
    for arch, (offset, data) in zip(architectures, slices):
        fields = (*CPUS[arch], offset, len(data), 8)
        binary.extend(struct.pack('>2I2Q2I', *fields, 0) if fat64 else struct.pack('>5I', *fields))
    for offset, data in slices:
        binary.extend(b'\0' * (offset - len(binary)))
        binary.extend(data)
    return bytes(binary)
