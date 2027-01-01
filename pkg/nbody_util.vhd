library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

package nbody_util is
    -- rounding functions. `s` is the least significant index (shift from the `nbody_pkg`) and the result will be cut
    -- to `bw` bits.
    function round_down(x : unsigned; s : positive; bw : positive) return unsigned;
    function round_down(x : signed; s : positive; bw : positive) return signed;
    function round_closest(x : unsigned; s : positive; bw : positive) return unsigned;
    function round_closest(x : signed; s : positive; bw : positive) return signed;
end package;

package body nbody_util is
    function round_down(x : unsigned; s : positive; bw : positive) return unsigned is
    begin
        return resize(shift_right(x, s), bw);
    end function;

    function round_down(x : signed; s : positive; bw : positive) return signed is
    begin
        return resize(shift_right(x, s), bw);
    end function;

    function round_closest(x : unsigned; s : positive; bw : positive) return unsigned is
        variable sum : unsigned(x'length - 1 downto 0);
    begin
        sum := x + shift_left(to_unsigned(1, x'length), s - 1);
        return resize(shift_right(sum, s), bw);
    end function;

    function round_closest(x : signed; s : positive; bw : positive) return signed is
        variable sum : signed(x'length - 1 downto 0);
    begin
        sum := x + shift_left(to_signed(1, x'length), s - 1);
        return resize(shift_right(sum, s), bw);
    end function;
end package body;
