"""Bake the A500 shell finish from geo_ao --surface and the original FBX maps."""

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage


def save(path, pixels):
    Image.fromarray(np.clip(np.rint(pixels), 0, 255).astype(np.uint8)).save(path)


def shell_samples(path, size):
    """Rasterize the XYZ position at each covered UV1 texel center."""
    mesh = np.fromfile(path, dtype="<f4").reshape(-1, 3, 5)
    uv = mesh[:, :, 3:] * np.asarray(size, np.float32) - 0.5
    start = np.ceil(uv.min(axis=1)).astype(int)
    extent = np.floor(uv.max(axis=1)).astype(int) - start + 1
    # Enumerate each face's bounding box, then discard centers outside the triangle.
    count = extent.prod(axis=1)
    face = np.repeat(np.arange(len(count)), count)
    offset = np.arange(len(face)) - (count.cumsum() - count)[face]
    y, x = np.divmod(offset, extent[face, 0])
    x += start[face, 0]
    y += start[face, 1]
    a, b, c = uv.transpose(1, 0, 2)
    inverse = np.linalg.inv(np.stack((b - a, c - a), axis=1))
    delta = np.stack((x, y), axis=1) - a[face]
    u, v = np.einsum("ni,nij->jn", delta, inverse[face])
    inside = (u >= -1e-5) & (v >= -1e-5) & (u + v <= 1.00001)
    weights = np.stack((1 - u - v, u, v), axis=1)[inside]
    xyz = np.einsum("ni,nij->jn", weights, mesh[face[inside], :, :3])
    return (y[inside], x[inside]), xyz


def weathering(work, size):
    pixels, xyz = shell_samples(work / "shell.bin", size)
    rng = np.random.default_rng(500)
    xyz -= xyz.min(axis=1, keepdims=True)

    def noise(mm):
        shape = np.ceil(xyz.max(axis=1) / mm).astype(int) + 2
        field = rng.standard_normal(shape, dtype=np.float32)
        return ndimage.map_coordinates(field, xyz / mm, order=3, mode="reflect")

    # Evaluate in model space so the grain follows the plastic across UV islands.
    values = np.zeros(size[::-1], np.float32)
    values[pixels] = 0.55 * noise(32) + 0.35 * noise(10) + 0.24 * noise(2.5)
    covered = np.zeros_like(values, dtype=bool)
    covered[pixels] = True
    distance, nearest = ndimage.distance_transform_edt(~covered, return_indices=True)
    mask = distance <= 6  # Same gutter as geo_ao (padding + 2).
    return values[tuple(nearest)], mask


def bake(work):
    raw, out = work / "raw", work / "prop"
    surface = Image.open(work / "surface.png").convert("RGB")
    visibility, curvature, _ = np.asarray(surface, dtype=np.float32).transpose(2, 0, 1)
    if np.array_equal(visibility, curvature):
        raise ValueError("Expected signed curvature from geo_ao --surface")

    # The AO map also covers the keys and labels. Keep fully exposed faces white.
    ao = (visibility / 255) ** 2.4
    save(out / "a500_ao.png", 255 * ao)

    # geo_ao encodes plane, valley and ridge as 128, <128 and >128 respectively.
    bend = np.tanh((curvature - 128) / 40)
    ridge = np.maximum(bend, 0)
    valley = np.maximum(-bend, 0)
    cloud, mask = weathering(work, surface.size)

    spec = np.asarray(Image.open(raw / "a500_case_spec.png").convert("L"), dtype=np.float32)
    spec = np.tile(spec, (surface.height // spec.shape[0], surface.width // spec.shape[1]))

    # Local yellowing builds up in recesses. Handling lightens and polishes ridges.
    deposits = np.clip(0.35 * (1 - ao) + 0.6 * valley, 0, 1)
    age = np.clip(0.44 + 0.23 * cloud + deposits - 0.36 * ridge, 0, 1)
    base = Image.open(raw / "amiga_case_grey-light.png").convert("RGB")
    albedo = np.array(base.resize(surface.size), dtype=np.float32)
    albedo -= age[..., None] * np.array([42, 48, 60], dtype=np.float32)
    albedo += (9 * ridge - 34 * deposits + 0.21 * (spec - spec.mean()))[..., None]
    # Neutral fill protects the narrow vents at coarse mip levels.
    albedo[~mask] = albedo[mask].mean(axis=0)
    save(out / "amiga_case_grey-light.png", albedo)

    # Retain the original fine specular grain. AO is sampled separately on stage 6.
    rough = (180 - 0.25 * spec) / 255 + 0.10 * age + 0.06 * deposits - 0.18 * ridge
    orm = np.empty_like(albedo)
    orm[..., 0], orm[..., 1], orm[..., 2] = 255, 255 * np.clip(rough, 0.38, 0.78), 0
    orm[~mask, 1] = 150
    save(out / "case_orm.png", orm)


if __name__ == "__main__":
    bake(Path(sys.argv[1]))
