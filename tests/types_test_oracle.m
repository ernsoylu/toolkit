function Z = types_test_oracle(op, X, Y, nt)
%TYPES_TEST_ORACLE Mathematically exact expected stored integers for op(x,y) in type nt.
%   x = X*q, y = Y*q, result stored in the same type (slope q, bias 0).
%   Result = exact value, rounded to nearest (ties toward +inf, i.e. Simulink
%   'Nearest'), then saturated to the type range. Exception: "mul" models the Product
%   block with RndMeth 'Simplest' -> truncation toward zero. Pure int64 arithmetic: no doubles
%   in the result path, so 32-bit products are exact.
%   Divide by zero: saturates to max (x >= 0) or min (x < 0).
arguments
    op (1,1) string {mustBeMember(op,["add","sub","mul","mulx","div","neg","abs"])}
    X int64
    Y int64
    nt
end
D  = int64(round(1/nt.Slope));             % q = 1/D (D = 1 for IntScal)
lo = int64(double(lowerbound(fi(0,nt))) / nt.Slope);
hi = int64(double(upperbound(fi(0,nt))) / nt.Slope);
Z  = zeros(size(X),'int64');
for k = 1:numel(X)
    x = X(k); y = Y(k);
    switch op
        case "add", z = x + y;
        case "sub", z = x - y;
        case "neg", z = -x;
        case "abs", z = abs(x);
        case {"mul","mulx"}
            % beyond 2x range -> saturates anyway; avoids int64 overflow for u32*u32
            if abs(double(x)*double(y)/double(D)) > 2*double(hi) + 2
                z = sign(double(x)*double(y)) * (hi + 1);
            elseif op == "mul"                     % Product block, RndMeth Simplest:
                z = idivide(x*y, D, 'fix');        % C '/' -> truncate toward zero
            else                                   % mulx: exact product + Nearest conversion
                z = roundNearest(x*y, D);
            end
        case "div"
            if y == 0
                if x >= 0, z = hi; else, z = lo; end
            else
                z = roundNearest(x*D, y);
            end
    end
    Z(k) = min(max(int64(z), lo), hi);
end
end

function z = roundNearest(num, den)
% round(num/den) with ties toward +inf, exact in int64
if den < 0, num = -num; den = -den; end
q = idivide(num, den, 'floor');
r = num - q*den;                 % 0 <= r < den
z = q + int64(2*r >= den);
end
