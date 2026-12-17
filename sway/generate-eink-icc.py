#!/usr/bin/env python3
import struct
import datetime

# ==========================================
# CONFIGURATION
# ==========================================
OUTPUT_FILE = "/var/home/jpm/.config/sway/eink.icc"

# Warm paper tint multipliers for (R, G, B)
# (1.0, 0.94, 0.82) gives a soft warm parchment look
WARM_TINT = (0.95, 0.86, 0.70)

# Set to 16 for 4-bit eInk (16 shades of gray), or 0 for smooth grayscale
QUANTIZE_LEVELS = 16

# Contrast / gamma tweak (1.0 = neutral, >1.0 = deeper blacks/higher contrast)
CONTRAST_GAMMA = 1.15

# 3D LUT grid size (33 matches wlroots' internal LUT resolution)
GRID_SIZE = 33
# ==========================================


def srgb_to_linear(c):
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def linear_to_srgb(c):
    c = max(0.0, min(1.0, c))
    if c <= 0.0031308:
        return 12.92 * c
    return 1.055 * (c ** (1.0 / 2.4)) - 0.055


def xyz_to_linear_srgb(X, Y, Z):
    # Standard D50-adapted PCS XYZ -> Linear sRGB matrix
    r =  3.1338561 * X - 1.6168667 * Y - 0.4906146 * Z
    g = -0.9787684 * X + 1.9161415 * Y + 0.0334540 * Z
    b =  0.0719453 * X - 0.2289914 * Y + 1.4052427 * Z
    return r, g, b


def transform_pcs_to_eink(X, Y, Z):
    # 1. Convert PCS XYZ back to sRGB
    lr, lg, lb = xyz_to_linear_srgb(X, Y, Z)
    r, g, b = linear_to_srgb(lr), linear_to_srgb(lg), linear_to_srgb(lb)

    # 2. Compute perceptual grayscale luminance
    luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
    luma = max(0.0, min(1.0, luma))

    # 3. Apply contrast curve
    luma = luma ** CONTRAST_GAMMA

    # 4. Optional quantization (e.g., 16 levels for classic eInk look)
    if QUANTIZE_LEVELS and QUANTIZE_LEVELS > 1:
        steps = QUANTIZE_LEVELS - 1
        luma = round(luma * steps) / steps

    # 5. Apply warm paper tint
    out_r = max(0.0, min(1.0, luma * WARM_TINT[0]))
    out_g = max(0.0, min(1.0, luma * WARM_TINT[1]))
    out_b = max(0.0, min(1.0, luma * WARM_TINT[2]))
    return out_r, out_g, out_b


def s15fixed16(val):
    return int(round(val * 65536.0))


def build_mft2_tag(grid_size, is_b2a):
    # ICC 'mft2' (16-bit LUT) tag structure
    in_channels = 3
    out_channels = 3
    in_entries = 2
    out_entries = 2

    # Identity 3x3 matrix (s15Fixed16)
    matrix = [
        s15fixed16(1.0), 0, 0,
        0, s15fixed16(1.0), 0,
        0, 0, s15fixed16(1.0)
    ]

    header = struct.pack(
        ">4s4xBBBB9iHH",
        b"mft2",
        in_channels,
        out_channels,
        grid_size,
        0,
        *matrix,
        in_entries,
        out_entries
    )

    # Linear 2-entry input and output 1D tables (uint16)
    in_table = struct.pack(">6H", 0, 65535, 0, 65535, 0, 65535)
    out_table = struct.pack(">6H", 0, 65535, 0, 65535, 0, 65535)

    # Build 3D CLUT entries
    clut_data = bytearray()
    max_xyz = 1.0 + (32767.0 / 32768.0)  # ICC PCS XYZ encoding scale (0..1.99997)

    for i0 in range(grid_size):
        u0 = i0 / (grid_size - 1)
        for i1 in range(grid_size):
            u1 = i1 / (grid_size - 1)
            for i2 in range(grid_size):
                u2 = i2 / (grid_size - 1)

                if is_b2a:
                    # B2A0: Input is PCS XYZ encoded in [0, 1 + 32767/32768]
                    X = u0 * max_xyz
                    Y = u1 * max_xyz
                    Z = u2 * max_xyz
                    r, g, b = transform_pcs_to_eink(X, Y, Z)
                else:
                    # A2B0: Identity fallback (Device RGB -> PCS XYZ)
                    r, g, b = u0 / max_xyz, u1 / max_xyz, u2 / max_xyz

                clut_data += struct.pack(
                    ">3H",
                    int(round(r * 65535)),
                    int(round(g * 65535)),
                    int(round(b * 65535)),
                )

    raw = header + in_table + clut_data + out_table
    # Pad to 4-byte boundary
    while len(raw) % 4 != 0:
        raw += b"\x00"
    return raw


def build_xyz_tag(X, Y, Z):
    return struct.pack(">4s4x3i", b"XYZ ", s15fixed16(X), s15fixed16(Y), s15fixed16(Z))


def build_desc_tag(text):
    ascii_bytes = text.encode("ascii") + b"\x00"
    raw = struct.pack(">4s4xI", b"desc", len(ascii_bytes)) + ascii_bytes
    # Minimal v2 desc tail (unicode count=0, scriptcode=0, 67 zero bytes)
    raw += struct.pack(">IIH67s", 0, 0, 0, b"\x00" * 67)
    while len(raw) % 4 != 0:
        raw += b"\x00"
    return raw


def build_text_tag(text):
    ascii_bytes = text.encode("ascii") + b"\x00"
    raw = struct.pack(">4s4x", b"text") + ascii_bytes
    while len(raw) % 4 != 0:
        raw += b"\x00"
    return raw


def generate_icc(filename):
    tags = [
        (b"desc", build_desc_tag("Warm eInk Grayscale Reading Profile")),
        (b"cprt", build_text_tag("Public Domain")),
        (b"wtpt", build_xyz_tag(0.9642, 1.0000, 0.8249)),  # D50 white point
        (b"A2B0", build_mft2_tag(9, is_b2a=False)),
        (b"B2A0", build_mft2_tag(GRID_SIZE, is_b2a=True)),
    ]

    header_size = 128
    tag_table_size = 4 + len(tags) * 12
    offset = header_size + tag_table_size

    tag_records = bytearray()
    tag_blobs = bytearray()

    for sig, blob in tags:
        tag_records += struct.pack(">4sII", sig, offset, len(blob))
        tag_blobs += blob
        offset += len(blob)

    total_size = offset
    now = datetime.datetime.now(datetime.timezone.utc)

    header = struct.pack(
        ">I4sI4s4s4s6H4s4sI4s4sQI3i4s44x",
        total_size,
        b"lcms",          # Preferred CMM
        0x02400000,       # ICC v2.4
        b"mntr",          # Display device class
        b"RGB ",          # Data color space
        b"XYZ ",          # PCS
        now.year, now.month, now.day, now.hour, now.minute, now.second,
        b"acsp",          # Profile file signature
        b"APPL",          # Primary platform
        0,                # Flags
        b"none",          # Manufacturer
        b"none",          # Model
        0,                # Device attributes (8 bytes)
        0,                # Rendering intent (Perceptual)
        s15fixed16(0.9642), s15fixed16(1.0000), s15fixed16(0.8249),  # PCS illuminant
        b"none",          # Creator (followed by 44 zero bytes: 16B Profile ID + 28B reserved)
    )

    icc_bytes = header + struct.pack(">I", len(tags)) + tag_records + tag_blobs
    with open(filename, "wb") as f:
        f.write(icc_bytes)
    print(f"Generated {filename} ({len(icc_bytes)} bytes)")


if __name__ == "__main__":
    generate_icc(OUTPUT_FILE)
