----------------------------------------------------------------------------------
-- nbody_pkg: formati brojeva u akceleratoru (tekst zadatka, odeljak 4.3).
--
-- Za svaku velicinu zadat je broj razlomljenih bita C_F_* i ukupna sirina C_*_BW
-- (broj celobrojnih bita je razlika ta dva broja). Sve ostalo (pomeraji, generici
-- modula za koren i deljenje) izvodi se iz ovih konstanti. U kodu akceleratora ne
-- sme biti brojeva koji zavise od formata, vec se koriste samo konstante iz paketa.
--
-- Iste konstante, sa istim imenima bez prefiksa C_, nalaze se na pocetku modula
-- nbody_model.py. Ako se format promeni, mora se promeniti na oba mesta.
----------------------------------------------------------------------------------
package nbody_pkg is

    -- formati (f = razlomljeni biti, BW = ukupna sirina)
    constant C_F_POS  : natural := 16;   -- X, Y      Q2.16  sa znakom
    constant C_POS_BW : natural := 18;
    constant C_DX_BW  : natural := 19;   -- DX, DY    Q3.16  sa znakom (f = C_F_POS)
    constant C_F_M    : natural := 24;   -- M         Q0.24  bez znaka
    constant C_M_BW   : natural := 24;
    constant C_F_R2   : natural := 24;   -- R2, EPS2  Q6.24  bez znaka (C_F_R2 mora biti paran)
    constant C_R2_BW  : natural := 30;
    constant C_F_R    : natural := 20;   -- R         Q3.20  bez znaka
    constant C_R_BW   : natural := 23;
    constant C_F_R3   : natural := 24;   -- R3        Q8.24  bez znaka
    constant C_R3_BW  : natural := 32;
    constant C_F_INV  : natural := 16;   -- INV       Q16.16 bez znaka
    constant C_INV_BW : natural := 32;
    constant C_F_K    : natural := 20;   -- K         Q16.20 bez znaka
    constant C_K_BW   : natural := 36;
    constant C_F_C    : natural := 24;   -- CX, ACCX  Q24.24 sa znakom
    constant C_C_BW   : natural := 48;
    constant C_F_A    : natural := 20;   -- AX, AY    Q12.20 sa znakom
    constant C_A_BW   : natural := 32;

    -- pomeraji (tabela "Pomeraji i zaokruzivanje po fazama")
    constant C_S_R2 : natural := 2 * C_F_POS - C_F_R2;          -- odsecanje
    constant C_S_R3 : natural := C_F_R2 + C_F_R - C_F_R3;       -- odsecanje
    constant C_S_K  : natural := C_F_M + C_F_INV - C_F_K;       -- zaokruzivanje na najblizi
    constant C_S_C  : natural := C_F_K + C_F_POS - C_F_C;       -- zaokruzivanje na najblizi
    constant C_S_A  : natural := C_F_C - C_F_A;                 -- zaokruzivanje i zasicenje

    -- generici modula za koren
    constant C_SQRT_IN_BW   : natural := C_R2_BW;
    constant C_SQRT_OUT_BW  : natural := C_R_BW;
    constant C_SQRT_OUT_FRAC: natural := C_F_R - C_F_R2 / 2;

    -- generici modula za deljenje; delitelj deli konstantu 2^(C_F_R3 + C_F_INV) sa R3
    constant C_DIV_ONE_BIT     : natural := C_F_R3 + C_F_INV;  -- pozicija jedinice u deljeniku
    constant C_DIV_DIVIDEND_BW : natural := C_DIV_ONE_BIT + 1;
    constant C_DIV_DIVISOR_BW  : natural := C_R3_BW;
    constant C_DIV_QUOT_BW     : natural := C_INV_BW;

end nbody_pkg;
