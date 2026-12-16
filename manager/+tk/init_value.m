function v = init_value(type, dims)
%INIT_VALUE Initial value of a port as a block parameter text (docs/manager_design.md "Initial values"):
%   false / 0 of the port's own type, the enum's default member for 'Enum: X', repeated for a
%   vector port. Never a bare 0 for an enum (it may have no zero member).
n = str2double(dims);
if isnan(n) || n < 1, n = 1; end
if strcmp(type, 'boolean')
    v = 'false';
elseif startsWith(type, 'Enum:')
    e = strtrim(type(6:end));
    v = [e '.' char(Simulink.data.getEnumTypeInfo(e, 'DefaultValue'))];
else
    v = '0';
end
if n > 1, v = sprintf('repmat(%s, 1, %d)', v, n); end
end
