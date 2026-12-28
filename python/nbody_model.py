"""
Referentni model za projekat: hardverski akcelerator za simulaciju N tela.

Modul sadrži:
  * formate brojeva u fiksnom zarezu (zajedničko za hardver i softver),
  * bit-egzaktan model akceleratora (accel_hw) koji koristi isključivo cele brojeve,
  * referencu u pokretnom zarezu (accel_float),
  * referentne funkcije za delitelj i koren,
  * početne uslove (dve galaksije), leapfrog integraciju i energiju,
  * bit-egzaktan model integracije u hardveru (nadogradnja u drugoj fazi),
  * pomoćne funkcije za upis test fajlova za VHDL simulaciju.

Svaka međuvrednost u accel_hw mora se bit-egzaktno poklopiti sa odgovarajućim
signalom u hardveru.
"""
import math
import numpy as np

# ---------------------------------------------------------------------------
# Formati brojeva: broj razlomljenih bita F_* i ukupna širina *_BW.
# Iste konstante (sa prefiksom C_) nalaze se u VHDL paketu nbody_pkg.vhd;
# ako se format promeni, mora se promeniti na oba mesta.
# ---------------------------------------------------------------------------
F_POS, POS_BW = 16, 18   # X, Y        : Q2.16 sa znakom, opseg [-2, 2)
DX_BW         = 19       # DX, DY      : Q3.16 sa znakom (F = F_POS)
F_M,   M_BW   = 24, 24   # M (G uračunato): Q0.24 bez znaka, opseg [0, 1)
F_R2,  R2_BW  = 24, 30   # R2, EPS2    : Q6.24 bez znaka (F_R2 mora biti paran)
F_R,   R_BW   = 20, 23   # R           : Q3.20 bez znaka
F_R3,  R3_BW  = 24, 32   # R3          : Q8.24 bez znaka
F_INV, INV_BW = 16, 32   # INV         : Q16.16 bez znaka
F_K,   K_BW   = 20, 36   # K           : Q16.20 bez znaka
F_C,   C_BW   = 24, 48   # CX, ACCX    : Q24.24 sa znakom
F_A,   A_BW   = 20, 32   # AX, AY      : Q12.20 sa znakom
ACC_BW = C_BW            # (staro ime)

# Pomeraji (tabela "Pomeraji i zaokruživanje po fazama")
S_R2 = 2 * F_POS - F_R2          # 8:  odsecanje
S_R3 = F_R2 + F_R - F_R3         # 20: odsecanje
S_K  = F_M + F_INV - F_K         # 20: zaokruživanje na najbliži
S_C  = F_K + F_POS - F_C         # 12: zaokruživanje na najbliži
S_A  = F_C - F_A                 # 4:  zaokruživanje na najbliži i zasićenje

# Generici modula za koren i deljenje
SQRT_IN_BW, SQRT_OUT_BW, SQRT_OUT_FRAC = R2_BW, R_BW, F_R - F_R2 // 2       # 30, 23, 8
DIV_ONE_BIT = F_R3 + F_INV                                                  # 40
DIV_DIVIDEND_BW, DIV_DIVISOR_BW, DIV_QUOT_BW = DIV_ONE_BIT + 1, R3_BW, INV_BW  # 41, 32, 32

DIVIDEND = 1 << DIV_ONE_BIT             # 2^40, deljenik za 1/r^3
R3_SAT = DIVIDEND >> INV_BW             # 256: za R3 <= 256 količnik ne staje u INV_BW bita
INV_MAX = (1 << INV_BW) - 1
A_MAX, A_MIN = (1 << (A_BW - 1)) - 1, -(1 << (A_BW - 1))
POS_MAX, POS_MIN = (1 << (POS_BW - 1)) - 1, -(1 << (POS_BW - 1))
POS_LIMIT = 2.0        # telo koje izađe iz opsega (-2, 2) napušta simulaciju (masa 0)

# Integracija u hardveru (nadogradnja u drugoj fazi)
F_V,   V_BW   = 24, 32   # vx, vy      : Q8.24 sa znakom
DT_EXP = 9               # vremenski korak dt = 2^-9 (oko 0,00195)
DT_HW = 2.0 ** -DT_EXP
V_MAX, V_MIN = (1 << (V_BW - 1)) - 1, -(1 << (V_BW - 1))
SH_KICK = F_A + DT_EXP + 1 - F_V        # 6:  a * dt/2, iz Q.20 u Q.24
SH_DRIFT = F_V + DT_EXP - F_POS         # 17: v * dt,   iz Q.24 u Q.16


# ---------------------------------------------------------------------------
# Referentne aritmetičke funkcije (skalarne, za generisanje testova)
# ---------------------------------------------------------------------------
def divide(n, d, q_bw):
    """Restoring deljenje: vraća količnik sa q_bw bita (pretpostavka n < d * 2^q_bw)."""
    if d == 0:
        return (1 << q_bw) - 1
    r, q = n, 0
    for k in range(q_bw - 1, -1, -1):
        t = r - (d << k)
        if t >= 0:
            r, q = t, (q << 1) | 1
        else:
            q = q << 1
    return q


def sqrt_fixed(x, out_frac):
    """floor(sqrt(x) * 2^out_frac), isto kao modul sqrt (odeljak 2 uputstva)."""
    return math.isqrt(x << (2 * out_frac))


# ---------------------------------------------------------------------------
# Konverzije između realnih brojeva i formata akceleratora
# ---------------------------------------------------------------------------
def to_fixed(pos, m, eps):
    """Realni položaji, mase (sa uračunatim G) i eps -> celi brojevi za memorije."""
    x = np.clip(np.round(pos[:, 0] * 2**F_POS), POS_MIN, POS_MAX).astype(np.int64)
    y = np.clip(np.round(pos[:, 1] * 2**F_POS), POS_MIN, POS_MAX).astype(np.int64)
    mi = np.clip(np.round(m * 2**F_M), 0, 2**M_BW - 1).astype(np.int64)
    eps2 = int(round(eps * eps * 2**F_R2))
    return x, y, mi, eps2


def _isqrt_vec(v):
    """Vektorski tačan celobrojni koren za vrednosti manje od 2^52."""
    s = np.floor(np.sqrt(v.astype(np.float64))).astype(np.int64)
    s -= (s * s > v)
    s += ((s + 1) * (s + 1) <= v)
    return s


# ---------------------------------------------------------------------------
# Bit-egzaktan model akceleratora
# ---------------------------------------------------------------------------
def accel_hw(x, y, m, eps2, intermediates=False):
    """
    Ulaz: celobrojni x, y, m i eps2 u formatima iz zaglavlja modula.
    Izlaz: celobrojni ax, ay. Sa medjuvrednosti=True vraća i rečnik
    sa svim međuvrednostima za svaki par (i, j), redosledom [i, j].
    """
    x, y, m = (np.asarray(v, dtype=np.int64) for v in (x, y, m))
    dx = x[None, :] - x[:, None]                          # DX[i, j] = X_j - X_i
    dy = y[None, :] - y[:, None]
    sq = dx * dx + dy * dy                                # 2*F_POS razlomljenih bita
    r2 = (sq >> S_R2) + eps2                              # odsecanje
    r = _isqrt_vec(r2 << (2 * SQRT_OUT_FRAC))             # koren: floor(sqrt(R2) * 2^SQRT_OUT_FRAC)
    r3 = (r2 * r) >> S_R3                                 # odsecanje
    inv = np.where(r3 > R3_SAT, DIVIDEND // np.maximum(r3, 1), INV_MAX)   # deljenje, zasićenje
    k = (m[None, :] * inv + (1 << (S_K - 1))) >> S_K      # zaokruživanje na najbliži
    cx = (k * dx + (1 << (S_C - 1))) >> S_C               # zaokruživanje na najbliži
    cy = (k * dy + (1 << (S_C - 1))) >> S_C
    accx, accy = cx.sum(axis=1), cy.sum(axis=1)           # akumulatori
    ax = np.clip((accx + (1 << (S_A - 1))) >> S_A, A_MIN, A_MAX)   # zaokruživanje i zasićenje
    ay = np.clip((accy + (1 << (S_A - 1))) >> S_A, A_MIN, A_MAX)
    if intermediates:
        return ax, ay, dict(dx=dx, dy=dy, r2=r2, r=r, r3=r3, inv=inv, k=k,
                            cx=cx, cy=cy, accx=accx, accy=accy)
    return ax, ay


def accel_fpga_model(pos, m, eps):
    """Ista funkcija kao accel_hw, ali sa realnim ulazom i izlazom (za simulaciju)."""
    x, y, mi, eps2 = to_fixed(pos, m, eps)
    ax, ay = accel_hw(x, y, mi, eps2)
    return np.stack([ax, ay], axis=1) / 2.0**F_A


def accel_float(pos, m, eps):
    """Referenca u pokretnom zarezu (m sadrži G)."""
    dx = pos[None, :, 0] - pos[:, None, 0]
    dy = pos[None, :, 1] - pos[:, None, 1]
    r2 = dx * dx + dy * dy + eps * eps
    k = m[None, :] / (r2 * np.sqrt(r2))
    return np.stack([(k * dx).sum(axis=1), (k * dy).sum(axis=1)], axis=1)


# ---------------------------------------------------------------------------
# Početni uslovi, integracija i energija
# ---------------------------------------------------------------------------
def galaxy(center, velocity, n, m_centar, m_disk, r_min, r_max, direction, eps, rng):
    r = np.sqrt(rng.uniform(r_min**2, r_max**2, n))
    phi = rng.uniform(0, 2 * np.pi, n)
    pos = np.stack([r * np.cos(phi), r * np.sin(phi)], axis=1)
    m_inside = m_centar + m_disk * (r**2 - r_min**2) / (r_max**2 - r_min**2)
    v = np.sqrt(m_inside * r**2 / (r**2 + eps**2) ** 1.5)
    vel = direction * np.stack([-v * np.sin(phi), v * np.cos(phi)], axis=1)
    pos = np.vstack([[0.0, 0.0], pos]) + center
    vel = np.vstack([[0.0, 0.0], vel]) + velocity
    m = np.concatenate([[m_centar], np.full(n, m_disk / n)])
    return pos, vel, m


def two_galaxies(n_disk=255, eps=0.03, seed=3):
    """Dve galaksije koje prolaze jedna pored druge; ukupno 2*(n_disk+1) tela."""
    rng = np.random.default_rng(seed)
    p1, v1, m1 = galaxy(np.array([-1.0, -0.4]), np.array([0.45, 0.0]), n_disk,
                           0.5, 0.05, 0.05, 0.30, +1, eps, rng)
    p2, v2, m2 = galaxy(np.array([1.0, 0.4]), np.array([-0.45, 0.0]), n_disk,
                           0.5, 0.05, 0.05, 0.30, +1, eps, rng)
    label = np.array([0] * len(m1) + [1] * len(m2))
    return np.vstack([p1, p2]), np.vstack([v1, v2]), np.concatenate([m1, m2]), label


def energy(pos, vel, m, eps):
    kin = 0.5 * np.sum(m * np.sum(vel * vel, axis=1))
    dx = pos[None, :, 0] - pos[:, None, 0]
    dy = pos[None, :, 1] - pos[:, None, 1]
    inv_r = 1.0 / np.sqrt(dx * dx + dy * dy + eps * eps)
    np.fill_diagonal(inv_r, 0.0)
    return kin - 0.5 * np.sum(m[:, None] * m[None, :] * inv_r)


def frame(pos, m):
    """Položaji za crtanje: tela koja su napustila simulaciju (masa 0) dobijaju NaN i ne crtaju se."""
    k = pos.copy()
    k[np.asarray(m) == 0] = np.nan
    return k


def simulate(accel_fn, pos0, vel0, m, eps, dt=0.002, steps=1400, every=8):
    """
    Leapfrog (kick-drift-kick). accel_fn(pos, m, eps) vraća niz oblika (N, 2).
    Telo čiji položaj izađe iz opsega (-2, 2) napušta simulaciju: dobija masu 0, pa više
    ne utiče na ostala tela, a u kadrovima ima položaj NaN. Vraća kadrove i energiju.
    """
    pos, vel = pos0.copy(), vel0.copy()
    m = np.array(m, dtype=float)
    a = accel_fn(pos, m, eps)
    frames, E = [frame(pos, m)], [energy(pos, vel, m, eps)]
    for step in range(1, steps + 1):
        vel += 0.5 * dt * a
        pos += dt * vel
        m[(np.abs(pos) >= POS_LIMIT).any(axis=1)] = 0.0
        a = accel_fn(pos, m, eps)
        vel += 0.5 * dt * a
        if step % every == 0:
            frames.append(frame(pos, m))
            E.append(energy(pos, vel, m, eps))
    return np.array(frames), np.array(E)


# ---------------------------------------------------------------------------
# Bit-egzaktan model integracije u hardveru (nadogradnja u drugoj fazi)
# ---------------------------------------------------------------------------
def to_velocity(vel):
    """Realne brzine -> celi brojevi u formatu Q8.24."""
    v = np.clip(np.round(vel * 2**F_V), V_MIN, V_MAX).astype(np.int64)
    return v[:, 0], v[:, 1]


def half_kick_hw(v, a):
    """v + a * dt/2: a (Q12.20) * 2^-10 -> Q.24, zaokruživanje na najbliži, zasićenje na 32 bita."""
    return np.clip(v + ((a + (1 << (SH_KICK - 1))) >> SH_KICK), V_MIN, V_MAX)


def drift_hw(x, v):
    """x + v * dt: v (Q8.24) * 2^-9 -> Q.16, zaokruživanje na najbliži, zasićenje na 18 bita."""
    return np.clip(x + ((v + (1 << (SH_DRIFT - 1))) >> SH_DRIFT), POS_MIN, POS_MAX)


def integrate_hw(x, y, m, vx, vy, eps2, steps):
    """
    Jedan poziv akceleratora u režimu integracije: najpre se izračunaju ubrzanja za
    zatečene položaje, a zatim se obavi zadati broj koraka leapfrog (kick-drift-kick):
        v += a*dt/2;  x += v*dt;  a = ubrzanja(x);  v += a*dt/2.
    Telo čiji položaj posle pomeranja dostigne granicu opsega (zasićenje) napušta
    simulaciju: masa mu se postavlja na 0, pre računa novih ubrzanja.
    Sve veličine su celi brojevi. Vraća x, y, vx, vy, ax, ay, m posle poslednjeg koraka.
    """
    x, y, m, vx, vy = (np.asarray(v, dtype=np.int64).copy() for v in (x, y, m, vx, vy))
    ax, ay = accel_hw(x, y, m, eps2)
    for _ in range(steps):
        vx, vy = half_kick_hw(vx, ax), half_kick_hw(vy, ay)
        x, y = drift_hw(x, vx), drift_hw(y, vy)
        m[(x == POS_MIN) | (x == POS_MAX) | (y == POS_MIN) | (y == POS_MAX)] = 0
        ax, ay = accel_hw(x, y, m, eps2)
        vx, vy = half_kick_hw(vx, ax), half_kick_hw(vy, ay)
    return x, y, vx, vy, ax, ay, m


def simulate_hw(pos0, vel0, m, eps, steps, every=8):
    """Simulacija sa integracijom u hardveru: jedan poziv na svakih `every` koraka.
    Vraća realne kadrove i energiju, kao funkcija simulate."""
    x, y, mi, eps2 = to_fixed(pos0, m, eps)
    vx, vy = to_velocity(vel0)
    def to_real():
        pos = np.stack([x, y], axis=1) / 2.0**F_POS
        vel = np.stack([vx, vy], axis=1) / 2.0**F_V
        return pos, vel
    m = np.array(m, dtype=float)
    pos, vel = to_real()
    frames, E = [frame(pos, mi)], [energy(pos, vel, m, eps)]
    for _ in range(steps // every):
        x, y, vx, vy, _, _, mi = integrate_hw(x, y, mi, vx, vy, eps2, every)
        m[mi == 0] = 0.0
        pos, vel = to_real()
        frames.append(frame(pos, mi))
        E.append(energy(pos, vel, m, eps))
    return np.array(frames), np.array(E)


# ---------------------------------------------------------------------------
# Upis fajlova za VHDL simulaciju (jedan binarni broj po liniji)
# ---------------------------------------------------------------------------
def to_binary(v, bw):
    """Ceo broj (može biti negativan) -> binarni string od bw bita (dvojni komplement)."""
    return format(int(v) & ((1 << bw) - 1), f'0{bw}b')


def write_file(name, values, bw, depth=None):
    """Upisuje vrednosti u fajl; ako je zadata dubina, ostatak se dopunjava nulama."""
    values = list(values)
    if depth is not None:
        values += [0] * (depth - len(values))
    with open(name, 'w') as f:
        for v in values:
            f.write(to_binary(v, bw) + '\n')
