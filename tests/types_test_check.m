function R = types_test_check(yout)
%TYPES_TEST_CHECK Exact pass/fail rules for toolkit_types_test outputs.
%   R = types_test_check(yout) returns one row per output signal.
%   Rules (all evaluated on stored integers, no floating point in the decision):
%     add/sub/mul/div/neg/abs/ext_*: bit-exact vs oracle (toolkit_types_test_oracle.mat)
%                                   (mul = Product block, Simplest -> trunc(x*y/10^n))
%     mulx (exact-product pattern) : |y - x*y_exact| <= 0.5 LSB (correctly rounded;
%                                   exact .5 ties may go either way - decimal slopes);
%                                   out of range: measured against the clamped exact value
%   Simulink Test custom criteria:  R = types_test_check(test.sltest_simout.get('yout'));
%                                   test.verifyTrue(all(R.pass), strjoin(R.signal(~R.pass),', '));
ds = load(which('toolkit_types_test_input.mat')).ds;
O  = load(which('toolkit_types_test_oracle.mat')); bl = O.bl;
si = @(d) int64(storedInteger(fi(d)));
n  = bl.numElements;
signal = strings(n,1); rule = strings(n,1); worstLSB = zeros(n,1); pass = false(n,1);
for k = 1:n
    nm = string(bl.getElement(k).Name);  signal(k) = nm;
    yv = yout.getElement(char(nm)).Values.Data(:);
    if startsWith(nm,"enum_")                     % enum_<Type>_<LIT>: value of the enums.sldd class
        parts = split(extractAfter(nm,"enum_"), "_"); T = parts(1); lit = strjoin(parts(2:end), "_");
        [mem, lits] = enumeration(char(T)); want = int32(mem(strcmp(lits, lit)));
        rule(k) = "enum value"; pass(k) = all(int32(yv) == want); worstLSB(k) = 0;
        continue
    end
    z  = si(bl.getElement(k).Values.Data(:));
    y  = si(yv);
    if startsWith(nm,"mix_")                      % cross-family: Z, or Zt on an exact .5 tie
        zt = O.mix([O.mix.name] == nm).Zt;
        rule(k) = "mixed exact (ties either way)"; pass(k) = all(y == z | y == zt);
        worstLSB(k) = double(max(min(abs(y - z), abs(y - zt))));
        continue
    end
    i  = find(char(nm)=='_',1,'last'); op = extractAfter(nm,i);
    if op ~= "mulx" || startsWith(nm,"ext_")
        rule(k) = "exact"; worstLSB(k) = double(max(abs(y - z))); pass(k) = all(y == z);
        continue
    end
    T  = extractBefore(nm,i);
    nt = numerictype(fi(ds.get(char(T+"_x")).Data(1)));
    D  = int64(round(1/nt.Slope));
    X  = si(ds.get(char(T+"_x")).Data(:)); Y = si(ds.get(char(T+"_y")).Data(:));
    lo = si(lowerbound(fi(0,nt))); hi = si(upperbound(fi(0,nt)));
    sat = abs(double(X).*double(Y)) > 2^62;                        % too big for int64: far out of range
    ok  = true(size(y)); dev = zeros(size(y));
    ok(sat) = (y(sat) == z(sat));
    r = ~sat;
    P = min(max(X(r).*Y(r), lo*D), hi*D);                          % exact value, clamped to range
    d = abs(y(r)*D - P);
    ok(r) = 2*d <= D; rule(k) = "mulx <=0.5 LSB"; dev(r) = double(d)/double(D);
    worstLSB(k) = max([dev; double(abs(y(sat)-z(sat)))]); pass(k) = all(ok);
end
% every dictionary type must be an exported alias of a scaling tested above
dd = Simulink.data.dictionary.open('datatypes.sldd'); e = find(getSection(dd,'Design Data'));
names = string({e.Name}'); v = arrayfun(@getValue, e, 'UniformOutput', false); close(dd);
keys = cellfun(@types_test_key, v, 'UniformOutput', false);
tested = unique(regexprep(signal(~startsWith(signal,["ext_","mix_","enum_"])), '_[a-z]+$', ''));
testedKeys = keys(ismember(names, tested));
for k = 1:numel(names)
    t = v{k};
    ok = ismember(keys{k}, testedKeys) && t.IsAlias && strcmp(t.DataScope,'Exported') ...
        && strcmp(t.HeaderFile,'datatype.h');
    signal(end+1,1) = "type:" + names(k); rule(end+1,1) = "alias of tested scaling"; %#ok<AGROW>
    worstLSB(end+1,1) = 0; pass(end+1,1) = ok; %#ok<AGROW>
end
R = table(signal, rule, worstLSB, pass);
end
