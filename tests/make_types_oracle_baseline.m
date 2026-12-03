function make_types_oracle_baseline(blFile, inFile)
%MAKE_TYPES_ORACLE_BASELINE Replace every signal of a captured baseline with oracle values.
%   Keeps the captured signal metadata (names, paths, time) so Simulink Test can map it,
%   but the data comes from types_test_oracle (exact math), not from the simulation.
%   T_<op> signals -> types_test_oracle; ext_<NAME> -> extern value rounded to its type;
%   mix_<case> -> S.mix (mixed_test_oracle, computed by build_types_test);
%   enum_<Type>_<LIT> -> left as captured (types_test_check compares with enums.sldd).
S  = load(blFile); bl = S.bl;
ds = load(inFile).ds;
dd = Simulink.data.dictionary.open('externs.sldd'); sec = getSection(dd,'Design Data');
for k = 1:bl.numElements
    el = bl.getElement(k); v = el.Values; nm = string(el.Name);
    if startsWith(nm,"enum_"), continue; end
    isFi = isfi(v.Data);                                 % IntScal types are logged as native ints
    if isFi, nt = numerictype(v.Data); else, nt = numerictype(fi(v.Data(1))); end
    if startsWith(nm,"mix_")
        Z = S.mix([S.mix.name] == nm).Z;
    elseif startsWith(nm,"ext_")
        p  = getValue(getEntry(sec, char(extractAfter(nm,"ext_"))));
        Z  = repmat(int64(storedInteger(fi(p.Value, nt, 'RoundingMethod','Nearest'))), numel(v.Time), 1);
    else
        i  = find(char(nm) == '_', 1, 'last');          % <type>_<op>
        T  = extractBefore(nm, i); op = extractAfter(nm, i);
        X  = int64(storedInteger(ds.get(char(T + "_x")).Data(:)));
        Y  = int64(storedInteger(ds.get(char(T + "_y")).Data(:)));
        assert(numel(X) == numel(v.Time), '%s: %d input samples vs %d baseline samples', nm, numel(X), numel(v.Time));
        Z  = types_test_oracle(op, X, Y, nt);
    end
    if isFi, v.Data = reinterpretcast(fi(double(Z), nt.Signed, nt.WordLength, 0), nt);
    else,    v.Data = cast(Z, class(v.Data)); end
    el.Values = v; bl = bl.setElement(k, el);
end
close(dd);
S.bl = bl; save(blFile, '-struct', 'S');
end
