function [Z, Zt] = mixed_test_oracle(op, X, Y, ex, ey, ez, lo, hi)
%MIXED_TEST_ORACLE Exact z = x op y for operands/result in different decimal scalings.
%   x = X*10^-ex, y = Y*10^-ey, result stored as Z*10^-ez, saturated to [lo, hi].
%   mul  : Product, RndMeth Simplest -> truncation toward zero (Z == Zt)
%   mulx/div/add/sub : round to nearest. Z = ties toward +inf (Simulink 'Nearest'),
%          Zt = ties toward -inf. Decimal slopes can resolve an exact .5 tie either way,
%          so a result equal to Z or Zt is correct; they differ only on exact ties.
%   Divide by zero saturates to hi (x >= 0) or lo (x < 0). Pure int64, no doubles.
arguments
    op (1,1) string {mustBeMember(op,["mul","mulx","div","add","sub"])}
    X int64
    Y int64
    ex (1,1) double
    ey (1,1) double
    ez (1,1) double
    lo (1,1) int64
    hi (1,1) int64
end
p10 = @(k) int64(10)^k;
switch op
    case {"add","sub"}
        m = max([ex ey ez]); s = int64(1 - 2*(op == "sub"));
        num = X*p10(m-ex) + s*Y*p10(m-ey); den = repmat(p10(m-ez), size(X));
    case {"mul","mulx"}
        k = ez - ex - ey;
        num = X.*Y*p10(max(k,0)); den = repmat(p10(max(-k,0)), size(X));
    case "div"
        k = ez - ex + ey;
        num = X*p10(max(k,0)); den = Y*p10(max(-k,0));
end
dz = den == 0; den(dz) = 1;
num(den < 0) = -num(den < 0); den = abs(den);
if op == "mul"
    Z = idivide(num, den, 'fix'); Zt = Z;
else
    q = idivide(num, den, 'floor'); r = num - q.*den;      % 0 <= r < den
    Z = q + int64(2*r >= den); Zt = q + int64(2*r > den);
end
Z(dz)  = hi*int64(num(dz) >= 0) + lo*int64(num(dz) < 0);
Zt(dz) = Z(dz);
Z = min(max(Z, lo), hi); Zt = min(max(Zt, lo), hi);
end
