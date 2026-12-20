package util is
    function clog2(n : positive) return natural;
end package;

package body util is
    function clog2(n : positive) return natural is
        variable r : natural := 0;
        variable v : positive := 1;
    begin
        while v < n loop
            v := v * 2;
            r := r + 1;
        end loop;
        return r;
    end function;
end package body;
