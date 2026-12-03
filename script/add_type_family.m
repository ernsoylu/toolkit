function names = add_type_family(family, qty, unit, digits, signs)
%ADD_TYPE_FAMILY Add <family>0p<digits>_<u|s><8|16|32> fixed-point types to datatypes.sldd.
%   add_type_family('LenScal','Length','m',1:5)            % u+s, steps 0.1 .. 0.00001
%   add_type_family('TimeScal','Time','s',1:3,0)           % unsigned only
%   Types: fixdt(signed, wl, 1e-d, 0), alias, exported to datatype.h, Description with
%   unit/resolution/range. Existing entries are overwritten. Returns the type names.
arguments
    family  (1,:) char
    qty     (1,:) char
    unit    (1,:) char
    digits  (1,:) double {mustBeInteger, mustBePositive}
    signs   (1,:) double {mustBeMember(signs,[0 1])} = [0 1]
end
dd = Simulink.data.dictionary.open('datatypes.sldd'); s = getSection(dd,'Design Data');
fmt = @(v,d) num2str(v, ['%.' num2str(d) 'f']); lbl = ["unsigned","signed"]; pfx = 'us';
names = strings(0,1);
for d = digits
    for w = [8 16 32]
        for sg = signs
            name = sprintf('%s0p%s1_%s%d', family, repmat('0',1,d-1), pfx(sg+1), w);
            t = fixdt(sg, w, str2double(sprintf('1e-%d',d)), 0);   % decimal literal slope
            t.IsAlias = true; t.DataScope = 'Exported'; t.HeaderFile = 'datatype.h';
            f = fi(0, t);
            t.Description = sprintf('%s [%s], %d-bit %s, resolution %s %s, range %s..%s %s', qty, unit, ...
                w, lbl(sg+1), fmt(10^-d,d), unit, fmt(double(f.lowerbound),d), fmt(double(f.upperbound),d), unit);
            if exist(s,name), setValue(getEntry(s,name),t); else, addEntry(s,name,t); end
            names(end+1,1) = name; %#ok<AGROW>
        end
    end
end
saveChanges(dd); close(dd);
end
