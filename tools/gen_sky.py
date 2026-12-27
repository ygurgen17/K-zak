"""Gökyüzü panoraması (eşdikdörtgen, dikişsiz): R = bulut yoğunluğu,
G = bulut aydınlık payı, B = dağ silueti (1 yakın sıra, 0.5 uzak sıra).
Gök rengi, güneş ve yıldızlar shader'da HDR olarak hesaplanır."""
import numpy as np
import cv2

W, H = 2048, 1024
rng = np.random.default_rng(7)
PERM = rng.permutation(256)
PERM = np.concatenate([PERM, PERM])


def _hash(ix, iy, iz):
    return PERM[(PERM[(PERM[ix & 255] + iy) & 255] + iz) & 255] / 255.0


def value_noise3(x, y, z):
    ix, iy, iz = np.floor(x).astype(int), np.floor(y).astype(int), np.floor(z).astype(int)
    fx, fy, fz = x - ix, y - iy, z - iz
    ux, uy, uz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    out = 0.0
    for dx in (0, 1):
        wx = ux if dx else 1 - ux
        for dy in (0, 1):
            wy = uy if dy else 1 - uy
            for dz in (0, 1):
                wz = uz if dz else 1 - uz
                out = out + _hash(ix + dx, iy + dy, iz + dz) * wx * wy * wz
    return out


def fbm3(x, y, z, octaves):
    s, a, f, norm = 0.0, 0.5, 1.0, 0.0
    for _ in range(octaves):
        s = s + value_noise3(x * f, y * f, z * f) * a
        norm += a
        a *= 0.5
        f *= 2.0
    return s / norm


# Küre üzerindeki yönler (dikişsiz örnekleme için 3B gürültü)
u = (np.arange(W) + 0.5) / W
v = (np.arange(H) + 0.5) / H
az = u * 2 * np.pi
el = (0.5 - v) * np.pi
AZ, EL = np.meshgrid(az, el)
dx, dy, dz = np.cos(EL) * np.sin(AZ), np.sin(EL), np.cos(EL) * np.cos(AZ)

# Bulutlar: yatay katman, ufka doğru sıkışır
k = 1.0 / np.maximum(dy, 0.04)
px, pz = dx * k, dz * k
dens = fbm3(px * 1.3, pz * 1.3, np.full_like(px, 3.7), 6)
dens = np.clip((dens - 0.42) * 3.0, 0, 1)
dens *= np.clip(dy * 6.0, 0, 1)  # ufkun altında bulut yok
lit = fbm3(px * 1.3 + 0.08, pz * 1.3 + 0.08, np.full_like(px, 3.7), 5)
lit = np.clip(0.5 + (lit - fbm3(px * 1.3, pz * 1.3, np.full_like(px, 3.7), 5)) * 6.0, 0, 1) * (dy > 0)

# Dağ siluetleri: azimuta göre sırt çizgisi (dikişsiz: 2B daire üzerinde gürültü)
cx, cz = np.cos(az), np.sin(az)
near = 0.01 + 0.2 * np.clip((fbm3(cx * 3.0, cz * 3.0, np.full_like(cx, 1.1), 6) - 0.5) * 3.0 + 0.5, 0, 1) ** 1.6
far = 0.04 + 0.26 * np.clip((fbm3(cx * 2.0 + 9.0, cz * 2.0, np.full_like(cx, 5.3), 5) - 0.5) * 3.0 + 0.5, 0, 1) ** 1.4
mount = np.where(el[:, None] < near[None, :], 1.0, np.where(el[:, None] < far[None, :], 0.5, 0.0))
mount[el < -0.02, :] = 1.0

img = np.dstack([mount, lit, dens])  # OpenCV BGR: B=mount, G=lit, R=dens
cv2.imwrite("../world/sky_layers.png", (img * 255).astype(np.uint8))
print("ok")
